import SwiftUI
import WebKit

@MainActor
final class LoginViewModel: ObservableObject {
    @Published var currentURL = ""
    @Published var loginDetected = false
    @Published var isMobileUA = true
    @Published var statusMessage = "Complete IAM authentication below. Cookies will be captured automatically."

    // Always verify credentials against this fixed probe, never the scanned QR.
    let loginURL = URL(string: "https://canvas.tongji.edu.cn/lms/mobile/forscan?courseCode=2233&rollCallToken=2233_NORMAL_2233")!
    weak var webView: WKWebView?
    var onSaved: () -> Void = {}
    var repo: SessionRepository?

    private var verification: Task<Void, Never>?
    private var callbackToken: String?
    private var loadingEntry = false
    private var entryAttempts = 0
    private var generation = 0

    let desktopUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
    var currentUA: String { isMobileUA ? CanvasMobileRequest.mobileUA : desktopUA }

    func configureWebView(_ wv: WKWebView) {
        stop()
        webView = wv
        wv.customUserAgent = currentUA
        entryAttempts = 0
        loginDetected = false
        loadProbe()
    }

    func stop() {
        generation += 1
        verification?.cancel()
        webView?.stopLoading()
        webView = nil
        callbackToken = nil
    }

    func switchUA(toMobile: Bool) {
        guard isMobileUA != toMobile else { return }
        stop()
        isMobileUA = toMobile
    }

    private func loadProbe() {
        loadingEntry = true
        entryAttempts += 1
        statusMessage = "Complete IAM authentication below. Cookies will be captured automatically."
        webView?.load(URLRequest(url: loginURL, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    // WebKit may hide Set-Cookie in the final response. Read the store before allowing
    // the landing request, after the preceding redirect has applied its cookies.
    func willNavigate(_ view: WKWebView, to url: URL?) async {
        guard view === webView else { return }
        verification?.cancel()
        generation += 1
        callbackToken = nil
        // An explicit entry reload may still carry a previous anonymous 404 cookie.
        if loadingEntry {
            loadingEntry = false
            return
        }
        guard let url, CookieHelper.isLoginLandingURL(url) else { return }
        let version = generation
        let cookies = await view.configuration.websiteDataStore.httpCookieStore.allCookies()
        guard version == generation, view === webView else { return }
        callbackToken = CookieHelper.mobileSession(in: cookies)
    }

    func finished(_ view: WKWebView, response: HTTPURLResponse?) {
        guard view === webView, !loginDetected, let url = view.url else { return }
        currentURL = url.host ?? ""
        guard CookieHelper.isLoginLandingURL(url) else { return }
        verification?.cancel()
        guard let response, response.url == url, [200, 404].contains(response.statusCode),
              response.value(forHTTPHeaderField: "Retry-After") == nil else {
            statusMessage = "Canvas could not verify this login. No changes saved."
            return
        }
        statusMessage = "Verifying Canvas account…"
        verification = Task { [weak self, weak view] in
            guard let self, let view else { return }
            let cookies = await view.configuration.websiteDataStore.httpCookieStore.allCookies()
            guard !Task.isCancelled, view === webView, view.url == url else { return }
            guard let token = Self.verificationToken(status: response.statusCode,
                                                     callback: callbackToken,
                                                     current: CookieHelper.mobileSession(in: cookies)) else {
                // Keep a single interactive IAM navigation. Only reload the fixed anonymous
                // entry page if there is no callback credential to verify.
                if response.statusCode == 404, response.mimeType == "application/json",
                   entryAttempts < CanvasMobileRequest.offsets.count,
                   let body = try? await view.evaluateJavaScript("document.body.innerText") as? String,
                   body.trimmingCharacters(in: .whitespacesAndNewlines) == "{}" {
                    let offsets = CanvasMobileRequest.offsets
                    guard !Task.isCancelled, entryAttempts > 0, entryAttempts < offsets.count else { return }
                    try? await Task.sleep(for: offsets[entryAttempts] - offsets[entryAttempts - 1])
                    guard !Task.isCancelled, view === webView, view.url == url else { return }
                    loadProbe()
                } else if !Task.isCancelled {
                    statusMessage = "Canvas could not verify this login. No changes saved. Please try again."
                }
                return
            }
            let result = await verifiedIdentity(token: token)
            guard !Task.isCancelled, view === webView, view.url == url else { return }
            if let result, let repo {
                do {
                    try repo.addOrUpdate(displayName: result.name, accessToken: result.token)
                } catch {
                    statusMessage = "Login verified, but Keychain could not save the credential."
                    return
                }
                loginDetected = true
                callbackToken = nil
                onSaved()
                return
            }
            statusMessage = "Canvas could not verify this login. No changes saved. Please try again."
        }
    }

    static func verificationToken(status: Int, callback: String?, current: String?) -> String? {
        switch status {
        case 404: return callback
        case 200: return current ?? callback
        default: return nil
        }
    }

    func verifiedIdentity(
        token: String, send: @escaping CanvasMobileRequest.Transport = CanvasMobileRequest.send
    ) async -> (name: String, token: String)? {
        var request = URLRequest(url: loginURL, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
                                 timeoutInterval: 5)
        request.setValue(currentUA, forHTTPHeaderField: "User-Agent")
        request.setValue(token, forHTTPHeaderField: "Cookie")
        guard let reply = try? await CanvasMobileRequest.firstOK(request, send: send, accepts: {
            Self.identity(in: $0.html) != nil
        }), let name = Self.identity(in: reply.html) else { return nil }
        return (name, token)
    }

    nonisolated static func identity(in html: String) -> String? {
        guard html.contains("content nomsg") else { return nil }
        func field(_ label: String) -> String? {
            let pattern = #"<div\b[^>]*>\s*"# + label + #"\s*[:：]\s*([^<]+)</div>"#
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
                  let range = Range(match.range(at: 1), in: html) else { return nil }
            let value = decodeReferences(in: String(html[range])).trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : value
        }
        guard let name = field("签到人员"), let id = field("学号/工号") else { return nil }
        return "\(name)_\(id)"
    }

    // Foundation's inline parser decodes HTML character references. Feed it only the
    // references so punctuation in a display name is never interpreted as Markdown.
    private nonisolated static func decodeReferences(in text: String) -> String {
        guard text.contains("&") else { return text }
        return text.replacing(/&(?:#[xX][0-9a-fA-F]+|#[0-9]+|[a-zA-Z][a-zA-Z0-9]+);/) { match in
            let reference = String(match.output)
            guard let decoded = try? AttributedString(markdown: reference,
                options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) else { return reference }
            return String(decoded.characters)
        }
    }
}
