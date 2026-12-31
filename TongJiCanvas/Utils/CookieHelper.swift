import Foundation
import WebKit

enum CookieHelper {
    static let canvasDomain = "canvas.tongji.edu.cn"

    /// Parse a "name=value; name2=value2" string into HTTPCookie objects for the Canvas domain.
    static func parseCookies(from string: String, domain: String = canvasDomain) -> [HTTPCookie] {
        string.components(separatedBy: "; ")
            .compactMap { part -> HTTPCookie? in
                let pair = part.trimmingCharacters(in: .whitespaces)
                guard let eqRange = pair.range(of: "=") else { return nil }
                let name  = String(pair[pair.startIndex..<eqRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                let value = String(pair[eqRange.upperBound...])
                guard !name.isEmpty else { return nil }
                return HTTPCookie(properties: [
                    .name:   name,
                    .value:  value,
                    .domain: domain,
                    .path:   "/",
                    .secure: "TRUE"
                ])
            }
    }

    /// Inject cookies into a WKWebsiteDataStore asynchronously.
    @MainActor
    static func inject(cookies: [HTTPCookie], into store: WKWebsiteDataStore) async {
        for cookie in cookies {
            await store.httpCookieStore.setCookie(cookie)
        }
    }

    private static func isCanvasOrigin(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host?.lowercased() == canvasDomain
            && (url.port == nil || url.port == 443) && url.user == nil && url.password == nil
    }

    static func isLoginLandingURL(_ url: URL) -> Bool {
        let encodedPath = url.path(percentEncoded: true)
        return isCanvasOrigin(url)
            && (encodedPath == "/lms/mobile/forscan" || encodedPath == "/lms/mobile/forscan/")
    }

    static func isAttendanceURL(_ url: URL) -> Bool {
        isCanvasOrigin(url)
    }

    static func mobileSession(in cookies: [HTTPCookie]) -> String? {
        guard let cookie = cookies.first(where: {
            $0.domain == canvasDomain && $0.name == "_canvas_middle_session"
                && $0.path == "/" && !$0.value.isEmpty && ($0.expiresDate ?? .distantFuture) > Date()
        }) else { return nil }
        return "\(cookie.name)=\(cookie.value)"
    }
}
