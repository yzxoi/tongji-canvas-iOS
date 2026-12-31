import Testing
import Foundation
@testable import TongJiCanvas

@MainActor
struct BatchSignViewModelTests {

    private func makeVM() -> BatchSignViewModel {
        BatchSignViewModel(attendanceURL: URL(string: "https://canvas.tongji.edu.cn/sign")!)
    }

    // MARK: - progress

    @Test func progressIsZeroWhenEmpty() {
        let vm = makeVM()
        #expect(vm.progress == 0.0)
    }

    @Test func progressIsHalfWhenOneOfTwoDone() {
        let vm = makeVM()
        vm.statuses = [UUID(): .success, UUID(): .signing]
        #expect(vm.progress == 0.5)
    }

    @Test func progressIsOneWhenAllDone() {
        let vm = makeVM()
        vm.statuses = [UUID(): .success, UUID(): .failure, UUID(): .expired]
        #expect(vm.progress == 1.0)
    }

    // MARK: - successCount / failureCount

    @Test func successCountCounts() {
        let vm = makeVM()
        vm.statuses = [UUID(): .success, UUID(): .success, UUID(): .failure]
        #expect(vm.successCount == 2)
    }

    @Test func failureCountIncludesExpired() {
        let vm = makeVM()
        vm.statuses = [UUID(): .success, UUID(): .failure, UUID(): .expired]
        #expect(vm.failureCount == 2)
    }

    // MARK: - hasActiveSigning

    @Test func hasActiveSigningFalseWhenEmpty() {
        let vm = makeVM()
        #expect(!vm.hasActiveSigning)
    }

    @Test func hasActiveSigningTrueWhenAnySigningStatus() {
        let vm = makeVM()
        vm.statuses = [UUID(): .success, UUID(): .signing]
        #expect(vm.hasActiveSigning)
    }

    @Test func hasActiveSigningFalseWhenAllComplete() {
        let vm = makeVM()
        vm.statuses = [UUID(): .success, UUID(): .failure]
        #expect(!vm.hasActiveSigning)
    }

    // MARK: - toggleExpanded

    @Test func toggleExpandedAddsId() {
        let vm = makeVM()
        let id = UUID()
        vm.toggleExpanded(id)
        #expect(vm.expandedIds.contains(id))
    }

    @Test func toggleExpandedRemovesIfAlreadyPresent() {
        let vm = makeVM()
        let id = UUID()
        vm.toggleExpanded(id)
        vm.toggleExpanded(id)
        #expect(!vm.expandedIds.contains(id))
    }

    // MARK: - SignStatus labels & icons

    @Test func signStatusLabels() {
        #expect(SignStatus.signing.label == "Pending")
        #expect(SignStatus.success.label == "OK")
        #expect(SignStatus.failure.label == "Failed")
        #expect(SignStatus.expired.label == "Expired")
    }

    @Test func signStatusIcons() {
        #expect(SignStatus.signing.icon == "arrow.clockwise")
        #expect(SignStatus.success.icon == "checkmark.circle.fill")
        #expect(SignStatus.failure.icon == "xmark.circle.fill")
        #expect(SignStatus.expired.icon == "exclamationmark.triangle.fill")
    }
}

@MainActor
struct CanvasResponseTests {
    private func result(_ code: Int, _ html: String, location: String? = nil) -> SignStatus {
        let response = HTTPURLResponse(url: LoginViewModel().loginURL, statusCode: code,
            httpVersion: nil, headerFields: location.map { ["Location": $0] })!
        return BatchSignViewModel.classify(response, html: html)
    }

    @Test func errorPageIsNotExpiry() {
        #expect(result(404, "{}") == .failure)
        #expect(result(500, "签到成功") == .failure)
        #expect(result(302, "", location: "https://iam.tongji.edu.cn/idp/oauth2/authorize") == .expired)
        #expect(result(302, "", location: "/login") == .expired)
        #expect(result(302, "", location: "https://example.org/login") == .failure)
    }

    @Test func useVisibleResult() {
        #expect(result(200, #"<a href="/login">帮助</a><div>签到成功</div>"#) == .success)
        #expect(result(200, "<script>已签过</script><div>签到失败</div>") == .failure)
        #expect(result(200, "<script>已签过</script>") == .failure)
        #expect(result(200, "<script>已签到过</script>") == .failure)
        for phrase in ["已签过", "已签到过", "已经签到", "重复签到", "签到已完成"] {
            #expect(result(200, "<div>\(phrase)</div>") == .success)
        }
        #expect(result(200, "<div>签到失败：请勿重复签到</div>") == .success)
        #expect(result(200, "<div>签到失败：二维码过期</div>") == .failure)
    }

    @Test func requireBothIdentityFields() {
        let partial = #"<div class="content nomsg"><div>学号/工号：123</div>"#
        #expect(LoginViewModel.identity(in: "{}") == nil)
        #expect(LoginViewModel.identity(in: partial) == nil)
        #expect(LoginViewModel.identity(in: partial + "<div>签到人员： 测试 </div></div>") == "测试_123")
    }

    @Test func identityDecodesReferencesOnceAndPreservesLiteralPunctuation() {
        let page = #"<div class="content nomsg"><div>学号/工号：&#x31;23</div><div>签到人员：&nbsp;O&#39;**L&eacute;a** &amp; &amp;lt;&nbsp;</div></div>"#
        #expect(LoginViewModel.identity(in: page) == "O'**Léa** & &lt;_123")
        let blank = #"<div class="content nomsg"><div>学号/工号：123</div><div>签到人员：&nbsp;</div></div>"#
        #expect(LoginViewModel.identity(in: blank) == nil)
    }

    @Test func loginUsesThreePartProbe() {
        let url = LoginViewModel().loginURL
        #expect(url.absoluteString == "https://canvas.tongji.edu.cn/lms/mobile/forscan?courseCode=2233&rollCallToken=2233_NORMAL_2233")
        #expect(CookieHelper.isLoginLandingURL(url))
    }

    @Test func freeAttendanceDoesNotTriggerLoginVerification() {
        let url = URL(string: "https://canvas.tongji.edu.cn/lms/mobile/drop_session2/")!
        #expect(CookieHelper.isAttendanceURL(url))
        #expect(!CookieHelper.isLoginLandingURL(url))
    }

    @Test func restrictCredentials() {
        let url = LoginViewModel().loginURL
        #expect(CookieHelper.isAttendanceURL(url))
        #expect(CookieHelper.isAttendanceURL(URL(string: "https://canvas.tongji.edu.cn:443/lms/mobile/forscan")!))
        for host in ["http://canvas.tongji.edu.cn", "https://canvas.tongji.edu.cn.example.org",
                     "https://canvas.tongji.edu.cn:8888", "https://iam.tongji.edu.cn",
                     "https://user:pass@canvas.tongji.edu.cn"] {
            for path in [url.path, "/lms/mobile/drop_session2/", "/rollcall/custom"] {
                let candidate = URL(string: host + path)!
                #expect(!CookieHelper.isAttendanceURL(candidate))
                #expect(!CookieHelper.isLoginLandingURL(candidate))
            }
        }
        for path in ["/lms/mobile/forscan", "/lms/mobile/forscan/"] {
            let candidate = URL(string: "https://canvas.tongji.edu.cn" + path)!
            #expect(CookieHelper.isLoginLandingURL(candidate))
            #expect(CookieHelper.isAttendanceURL(candidate))
        }
        for path in ["/login", "/lms/mobile/other", "/lms/mobile/drop_session2",
                     "/lms/mobile/drop_session2/extra", "/lms/mobile/forscan%2F",
                     "/lms/mobile/forscan/extra", "/rollcall/custom"] {
            let candidate = URL(string: "https://canvas.tongji.edu.cn" + path)!
            #expect(CookieHelper.isAttendanceURL(candidate))
            #expect(!CookieHelper.isLoginLandingURL(candidate))
        }
        let raw = "_canvas_middle_session=test; other=x"
        #expect(CookieHelper.mobileSession(in: CookieHelper.parseCookies(from: raw)) == "_canvas_middle_session=test")
        #expect(CookieHelper.mobileSession(in: CookieHelper.parseCookies(from: raw, domain: "iam.tongji.edu.cn")) == nil)
    }
}

/// No network or real credentials. Each call takes the next step even while earlier calls sleep.
private actor CanvasStub {
    struct Step: Sendable {
        let code: Int
        let body: String
        let headers: [String: String]
        let delay: Duration

        init(_ code: Int, _ body: String = "", headers: [String: String] = [:], delay: Duration = .zero) {
            self.code = code
            self.body = body
            self.headers = headers
            self.delay = delay
        }

        static let empty = Step(404, "{}", headers: ["Content-Type": "application/json; charset=utf-8",
                                                     "Set-Cookie": "_canvas_middle_session=error"])
    }

    let steps: [Step]
    private(set) var requests: [URLRequest] = []
    private(set) var cancelled = 0
    private(set) var peak = 0
    private var active = 0

    init(_ steps: [Step]) { self.steps = steps }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let index = requests.count
        requests.append(request)
        guard steps.indices.contains(index) else { throw URLError(.badServerResponse) }
        let step = steps[index]
        active += 1
        peak = max(peak, active)
        defer { active -= 1 }
        if step.delay > .zero {
            do { try await Task.sleep(for: step.delay) }
            catch { cancelled += 1; throw error }
        }
        if step.code == 0 { throw URLError(.timedOut) }
        return (Data(step.body.utf8), HTTPURLResponse(url: request.url!, statusCode: step.code,
            httpVersion: nil, headerFields: step.headers)!)
    }
}

extension CanvasResponseTests {
    private var scan: URLRequest {
        let url = URL(string: "https://canvas.tongji.edu.cn/lms/mobile/forscan?courseCode=demo&rollCallToken=demo")!
        var request = URLRequest(url: url)
        request.setValue("_canvas_middle_session=original", forHTTPHeaderField: "Cookie")
        return request
    }

    @Test func landingWithoutCookieReplacementKeepsCallback() {
        #expect(LoginViewModel.verificationToken(status: 404, callback: "valid", current: "valid") == "valid")
        #expect(LoginViewModel.verificationToken(status: 404, callback: nil, current: "error-page") == nil)
        #expect(LoginViewModel.verificationToken(status: 200, callback: "valid", current: "rotated") == "rotated")
    }

    @Test func callbackSurvivesErrorPageAndFourTransient404s() async throws {
        let html = #"<div class="content nomsg"><div>学号/工号：123</div><div>签到人员：测试</div></div>"#
        let vm = LoginViewModel()
        let token = try #require(LoginViewModel.verificationToken(
            status: 404, callback: "callback", current: "error-page"))
        let stub = CanvasStub([.empty, .empty, .empty, .empty, .init(200, html)])
        let result = await vm.verifiedIdentity(token: token, send: stub.send)
        #expect(result?.token == "callback")
        #expect(result?.name == "测试_123")
        let requests = await stub.requests
        #expect(requests.count == 5)
        #expect(requests.allSatisfy { $0.url == vm.loginURL && $0.value(forHTTPHeaderField: "Cookie") == "callback" })
    }

    @Test func repeatedErrorsStopWithoutSaving() async {
        let stub = CanvasStub(Array(repeating: .empty, count: 5))
        let result = await LoginViewModel().verifiedIdentity(token: "callback", send: stub.send)
        #expect(await stub.requests.count == 5)
        #expect(result == nil)
    }

    @Test func loginRedirectAndMissingIdentityAreNotSaved() async {
        for code in [302, 200] {
            let stub = CanvasStub([.init(code, "<form>统一身份认证</form>")])
            let result = await LoginViewModel().verifiedIdentity(token: "callback", send: stub.send)
            #expect(result == nil)
            #expect(await stub.requests.count == 1)
        }
    }

    @Test(arguments: [
        "/lms/mobile/forscan?courseCode=demo&rollCallToken=demo_NORMAL_token",
        "/lms/mobile/forscan/?rollCallToken=a%2Bb%3D",
        "/lms/mobile/drop_session2",
        "/lms/mobile/drop_session2/?label=a%2Fb%2Bc%3D&courseCode=demo",
        "/rollcall/checkin?code=a%2Bb%3D"
    ])
    func scanSurvivesFour404sWithOneCredential(_ target: String) async throws {
        let raw = "https://canvas.tongji.edu.cn" + target
        var request = scan
        request.url = URL(string: raw)
        let stub = CanvasStub([.empty, .empty, .empty, .empty, .init(200, "已签过")])
        let result = try await BatchSignViewModel.sendMobileRequest(request, send: stub.send)
        #expect(result.html == "已签过")
        let requests = await stub.requests
        #expect(requests.count == 5)
        #expect(requests.allSatisfy {
            $0.url?.absoluteString == raw && $0.value(forHTTPHeaderField: "Cookie") == "_canvas_middle_session=original"
        })
    }

    @Test func mobile404StopsAtFiveRequests() async throws {
        let stub = CanvasStub(Array(repeating: .empty, count: 5))
        let reply = try await BatchSignViewModel.sendMobileRequest(scan, send: stub.send)
        #expect(await stub.requests.count == 5)
        #expect(reply.isEmpty404)
        #expect(BatchSignViewModel.classify(reply.http, html: reply.html) == .failure)
    }

    @Test func fiveCanOverlapAndWinnerCancelsOtherFour() async throws {
        let slow = CanvasStub.Step(404, "{}", delay: .seconds(5))
        let stub = CanvasStub([slow, slow, slow, slow, .init(200, "签到成功")])
        let reply = try await BatchSignViewModel.sendMobileRequest(scan, send: stub.send)
        #expect(reply.html == "签到成功")
        #expect(await stub.peak == 5)
        #expect(await stub.cancelled == 4)
    }

    @Test func fastFailureCannotHideInFlightSuccess() async throws {
        let stub = CanvasStub([.init(200, "已签过", delay: .milliseconds(200)), .init(200, "签到失败")])
        let reply = try await BatchSignViewModel.sendMobileRequest(scan, send: stub.send)
        #expect(reply.html == "已签过")
        #expect(await stub.requests.count == 2)
    }

    @Test func definitiveResponsesStopScheduledAttempts() async throws {
        let json = ["Content-Type": "application/json"]
        let cases: [CanvasStub.Step] = [
            .init(200, "已签过"), .init(302), .init(401), .init(403), .init(404, "{}"),
            .init(404, "Not found", headers: json), .init(429), .init(503),
            .init(404, "{}", headers: ["Content-Type": "application/json", "Retry-After": "30"])
        ]
        for step in cases {
            let stub = CanvasStub([step])
            let reply = try await BatchSignViewModel.sendMobileRequest(scan, send: stub.send)
            #expect(reply.http.statusCode == step.code)
            #expect(await stub.requests.count == 1)
        }
    }

    @Test func timeoutStopsScheduling() async throws {
        let stub = CanvasStub([.init(0)])
        do {
            _ = try await BatchSignViewModel.sendMobileRequest(scan, send: stub.send)
            Issue.record("Expected a timeout")
        } catch { #expect((error as? URLError)?.code == .timedOut) }
        #expect(await stub.requests.count == 1)
    }

    @Test func cancellationStopsInFlightAndDelayedRequests() async throws {
        let stub = CanvasStub(Array(repeating: .init(200, "已签过", delay: .seconds(5)), count: 5))
        let task = Task { try await BatchSignViewModel.sendMobileRequest(scan, send: stub.send) }
        for _ in 0..<100 {
            if await !stub.requests.isEmpty { break }
            try await Task.sleep(for: .milliseconds(2))
        }
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("Expected cancellation")
        } catch { #expect(error is CancellationError) }
        let count = await stub.requests.count
        #expect((1..<5).contains(count))
        #expect(await stub.cancelled == count)
    }
}
