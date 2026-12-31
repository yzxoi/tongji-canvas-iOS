import SwiftUI
import WebKit
import UIKit

// MARK: - Request status

enum SignStatus {
    case signing, success, failure, expired
    var label: String {
        switch self {
        case .signing: "Pending"
        case .success: "OK"
        case .failure: "Failed"
        case .expired: "Expired"
        }
    }
    var color: Color {
        switch self {
        case .signing: .accentColor
        case .success: .green
        case .failure: .red
        case .expired: .orange
        }
    }
    var icon: String {
        switch self {
        case .signing: "arrow.clockwise"
        case .success: "checkmark.circle.fill"
        case .failure: "xmark.circle.fill"
        case .expired: "exclamationmark.triangle.fill"
        }
    }
}

// MARK: - Sign result

private struct SignResult {
    let html: String
    let status: SignStatus
}

// MARK: - ViewModel

@MainActor
final class BatchSignViewModel: ObservableObject {
    @Published var statuses: [UUID: SignStatus] = [:]
    @Published var expandedIds: Set<UUID> = []
    @Published private(set) var resultHTML: [UUID: String] = [:]
    @Published private(set) var allComplete = false
    @Published private(set) var errorSummary: String?

    private var sessions: [UserSession] = []
    let attendanceURL: URL

    var hasActiveSigning: Bool { statuses.values.contains(.signing) }

    init(attendanceURL: URL) { self.attendanceURL = attendanceURL }

    func start(sessions: [UserSession]) {
        guard statuses.isEmpty else { return }
        self.sessions = sessions
        allComplete = false
        errorSummary = nil
        sessions.forEach { statuses[$0.id] = .signing }
        Task { await signAll() }
    }

    func retry(session: UserSession) {
        guard statuses[session.id] != .signing else { return }
        statuses[session.id] = .signing
        resultHTML.removeValue(forKey: session.id)
        allComplete = false
        errorSummary = nil
        Task {
            await sign(session: session)
            finishIfReady()
        }
    }

    func toggleExpanded(_ id: UUID) {
        if expandedIds.contains(id) { expandedIds.remove(id) } else { expandedIds.insert(id) }
    }

    // MARK: - Sign all

    private func signAll() async {
        await withTaskGroup(of: Void.self) { group in
            for session in sessions {
                group.addTask { [weak self] in await self?.sign(session: session) }
            }
        }
        finishIfReady()
    }

    private func finishIfReady() {
        guard !hasActiveSigning else { return }
        let failures = statuses.filter { $0.value == .failure || $0.value == .expired }
        if !failures.isEmpty {
            let expiredCount = failures.filter { $0.value == .expired }.count
            let failedCount = failures.count - expiredCount
            var parts: [String] = []
            if failedCount > 0 { parts.append("\(failedCount) failed") }
            if expiredCount > 0 { parts.append("\(expiredCount) expired, re-authentication required") }
            errorSummary = parts.joined(separator: ", ")
        }
        allComplete = true
    }

    // MARK: - Sign single user

    private func sign(session: UserSession) async {
        let cookieValue = session.accessToken ?? ""

        let result = await Self.performSign(
            url: attendanceURL,
            cookieValue: cookieValue
        )

        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(result.status == .success ? .success : .error)

        resultHTML[session.id] = result.html
        statuses[session.id] = result.status
    }

    private nonisolated static func performSign(
        url: URL,
        cookieValue: String
    ) async -> SignResult {
        guard CookieHelper.isAttendanceURL(url) else {
            return SignResult(html: "Invalid Canvas link.", status: .failure)
        }
        guard !cookieValue.isEmpty else {
            return SignResult(html: "No credential. Please sign in.", status: .expired)
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
                                 timeoutInterval: 5)
        request.setValue(cookieValue, forHTTPHeaderField: "Cookie")
        do {
            let reply = try await sendMobileRequest(request)
            let http = reply.http
            let html = reply.html
            let status = classify(http, html: html)
            let detail = status == .expired ? "Canvas requires sign-in."
                : "Canvas returned HTTP \(http.statusCode). Attendance not confirmed."
            return SignResult(html: http.statusCode == 200 ? html : detail, status: status)
        } catch {
            return SignResult(html: errorPlaceholder(error: error), status: .failure)
        }
    }

    nonisolated static func sendMobileRequest(
        _ request: URLRequest, send: @escaping CanvasMobileRequest.Transport = CanvasMobileRequest.send
    ) async throws -> CanvasMobileRequest.Reply {
        try await CanvasMobileRequest.firstOK(request, send: send) {
            classify($0.http, html: $0.html) == .success
        }
    }

    nonisolated static func classify(_ response: HTTPURLResponse, html: String) -> SignStatus {
        if response.statusCode == 401 { return .expired }
        if (300...399).contains(response.statusCode),
           let location = response.value(forHTTPHeaderField: "Location"),
           let target = URL(string: location, relativeTo: response.url),
           target.scheme == "https",
           target.host == "iam.tongji.edu.cn" ||
            (target.host == CookieHelper.canvasDomain && target.path.hasPrefix("/login")) {
            return .expired
        }
        guard response.statusCode == 200 else { return .failure }
        let text = html.replacingOccurrences(
            of: #"(?is)<!--.*?-->|<(script|style|template|head)\b[^>]*>.*?</\1\s*>|<[^>]+>"#,
            with: " ", options: .regularExpression
        )
        if ["已签过", "已签到过", "已经签到", "重复签到"].contains(where: text.contains) {
            return .success
        }
        if text.contains("签到失败") { return .failure }
        if ["签到成功", "签到已完成"].contains(where: text.contains) { return .success }
        if text.contains("统一身份认证") && html.lowercased().contains("<form") { return .expired }
        return .failure
    }

    private nonisolated static func errorPlaceholder(error: Error) -> String {
        """
        <!doctype html>
        <html><head><meta name="viewport" content="width=device-width, initial-scale=1">
        <style>body{font-family:-apple-system;color:#dc2626;padding:24px;background:#fff;line-height:1.5}h3{margin-top:0}</style>
        </head><body>
        <h3>Request Failed</h3>
        <p>\(error.localizedDescription)</p>
        </body></html>
        """
    }

    var successCount: Int { statuses.values.filter { $0 == .success }.count }
    var failureCount: Int { statuses.values.filter { $0 == .failure || $0 == .expired }.count }
    var progress: Double {
        guard !statuses.isEmpty else { return 0 }
        let done = statuses.values.filter { $0 != .signing }.count
        return Double(done) / Double(statuses.count)
    }
}

// MARK: - View

struct BatchSignView: View {
    let attendanceURL: URL
    let selectedIds: Set<UUID>

    @EnvironmentObject var repo: SessionRepository
    @Environment(\.dismiss) var dismiss
    @Environment(\.m3) private var m3
    @Environment(\.adaptiveLayout) private var layout
    @StateObject private var vm: BatchSignViewModel
    @State private var showBackConfirm = false
    @State private var inspectedSessionId: UUID? = nil

    init(attendanceURL: URL, selectedIds: Set<UUID>) {
        self.attendanceURL = attendanceURL
        self.selectedIds   = selectedIds
        _vm = StateObject(wrappedValue: BatchSignViewModel(attendanceURL: attendanceURL))
    }

    private var selectedSessions: [UserSession] {
        repo.sessions.filter { selectedIds.contains($0.id) }
    }

    private var failedSessions: [UserSession] {
        selectedSessions.filter {
            let s = vm.statuses[$0.id]
            return s == .failure || s == .expired
        }
    }

    private var activeInspectedSession: UserSession? {
        if let id = inspectedSessionId,
           let match = selectedSessions.first(where: { $0.id == id }) {
            return match
        }
        return failedSessions.first
            ?? selectedSessions.first(where: { vm.resultHTML[$0.id] != nil })
            ?? selectedSessions.first
    }

    var body: some View {
        Group {
            if layout.tier == .expandedLandscape {
                masterDetailBody
            } else {
                singleColumnBody
            }
        }
        .background(m3.surface.ignoresSafeArea())
        .toolbar(.visible, for: .navigationBar)
        .preferHorizontalBarsOnCoverDisplay()
        .navigationTitle("Multiplexer")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(vm.hasActiveSigning)
        .interactiveDismissDisabled(vm.hasActiveSigning)
        .toolbar {
            if vm.hasActiveSigning {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Back") { showBackConfirm = true }
                }
            }
            if vm.allComplete && !failedSessions.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Retry failed") {
                        for session in failedSessions {
                            vm.retry(session: session)
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .alert("Requests in Flight", isPresented: $showBackConfirm) {
            Button("Wait", role: .cancel) {}
            Button("Abort", role: .destructive) { dismiss() }
        } message: {
            Text("\(vm.statuses.values.filter { $0 == .signing }.count) request(s) still pending. Leaving will discard in-flight state.")
        }
        .onAppear { vm.start(sessions: selectedSessions) }
    }

    // MARK: - Single-column layout (Compact & Expanded Portrait)

    private var singleColumnBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                summaryCard(showURLStrip: true)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Results")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(m3.onSurfaceVariant)
                        .padding(.leading, 4)

                    VStack(spacing: 3) {
                        ForEach(Array(selectedSessions.enumerated()), id: \.element.id) { index, session in
                            sessionRow(session, index: index, total: selectedSessions.count)
                        }
                    }
                }
            }
            .frame(maxWidth: layout.tier == .expandedPortrait ? 640 : .infinity)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, layout.horizontalPadding)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
    }

    // MARK: - Master-Detail layout (Unfolded Landscape / iPad Landscape)

    private var masterDetailBody: some View {
        GeometryReader { geo in
            let leftWidth = layout.leftPaneWidth(for: geo.size.width)
            let gutter = layout.verticalSplitGutter

            HStack(alignment: .top, spacing: gutter) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        summaryCard(showURLStrip: false)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("Results")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(m3.onSurfaceVariant)
                                .padding(.leading, 4)

                            VStack(spacing: 3) {
                                ForEach(Array(selectedSessions.enumerated()), id: \.element.id) { index, session in
                                    masterSessionRow(session, index: index, total: selectedSessions.count)
                                }
                            }
                        }
                    }
                    .padding(.leading, layout.horizontalPadding)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)
                .frame(width: leftWidth)

                inspectorPane
                    .padding(.trailing, layout.horizontalPadding)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func masterSessionRow(_ session: UserSession, index: Int, total: Int) -> some View {
        let status = vm.statuses[session.id] ?? .signing
        let isFocused = activeInspectedSession?.id == session.id
        let shape = M3SegmentedShape.shape(index: index, total: total)

        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                inspectedSessionId = session.id
            }
        } label: {
            HStack(spacing: 14) {
                statusBadge(status)

                VStack(alignment: .leading, spacing: 2) {
                    Text(session.displayName)
                        .font(.body.weight(.medium))
                        .foregroundStyle(isFocused ? m3.onPrimaryContainer : m3.onSurface)
                        .lineLimit(1)
                    Text(statusDetail(status))
                        .font(.caption)
                        .foregroundStyle(statusTextColor(status))
                }

                Spacer(minLength: 8)

                if isFocused {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(m3.primary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isFocused ? m3.primaryContainer : m3.surfaceContainer, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.25, dampingFraction: 0.82), value: isFocused)
    }

    private var inspectorPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let session = activeInspectedSession {
                let status = vm.statuses[session.id] ?? .signing

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.displayName)
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                            .foregroundStyle(m3.onSurface)
                            .lineLimit(1)
                        Text(statusDetail(status))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(statusTextColor(status))
                    }

                    Spacer(minLength: 8)

                    if status == .failure || status == .expired {
                        Button {
                            vm.retry(session: session)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.caption.weight(.bold))
                                Text("Retry")
                                    .font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(status == .expired ? m3.onWarningContainer : m3.onErrorContainer)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                status == .expired ? m3.warningContainer : m3.errorContainer,
                                in: Capsule()
                            )
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }

                if let html = vm.resultHTML[session.id] {
                    ResultWebView(html: html, baseURL: attendanceURL)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else {
                    VStack(spacing: 12) {
                        if status == .signing {
                            ProgressView()
                                .tint(m3.primary)
                            Text("Waiting for Canvas response…")
                                .font(.subheadline)
                                .foregroundStyle(m3.onSurfaceVariant)
                        } else {
                            Image(systemName: "doc.text")
                                .font(.title2)
                                .foregroundStyle(m3.onSurfaceVariant)
                            Text("No response preview available")
                                .font(.subheadline)
                                .foregroundStyle(m3.onSurfaceVariant)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(m3.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }

                HStack(spacing: 8) {
                    Image(systemName: "link")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(m3.onSurfaceVariant)
                    Text(attendanceURL.absoluteString)
                        .font(.caption)
                        .foregroundStyle(m3.onSurfaceVariant)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(m3.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Text("Select an identity to inspect its response.")
                    .font(.subheadline)
                    .foregroundStyle(m3.onSurfaceVariant)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(m3.surfaceContainer, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    // MARK: - Summary tonal card

    private func summaryCard(showURLStrip: Bool) -> some View {
        let isComplete = vm.progress >= 1.0
        let total      = selectedSessions.count
        let pending    = max(0, total - vm.successCount - vm.failureCount)

        let accentFill: Color = {
            if !isComplete { return m3.primary }
            if vm.failureCount == 0 { return m3.success }
            return vm.successCount > 0 ? m3.warning : m3.error
        }()

        let badgeBg: Color = {
            if !isComplete { return m3.primaryContainer }
            if vm.failureCount == 0 { return m3.successContainer }
            return vm.successCount > 0 ? m3.warningContainer : m3.errorContainer
        }()

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(badgeBg)
                        .frame(width: 44, height: 44)
                    if !isComplete {
                        ProgressView()
                            .tint(m3.primary)
                    } else {
                        Image(systemName: vm.failureCount == 0 ? "checkmark" : "exclamationmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(accentFill)
                            .contentTransition(.symbolEffect(.replace))
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(summaryTitle(isComplete: isComplete))
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(m3.onSurface)
                    Text(summarySubtitle(isComplete: isComplete, pending: pending))
                        .font(.caption)
                        .foregroundStyle(m3.onSurfaceVariant)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }

                Spacer()

                Text("\(Int(vm.progress * 100))%")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(accentFill)
                    .contentTransition(.numericText(value: vm.progress))
            }

            // Clean M3 linear progress track
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(m3.surfaceContainerHigh)
                    Capsule()
                        .fill(accentFill)
                        .frame(width: max(6, geo.size.width * vm.progress))
                        .animation(.easeOut(duration: 0.28), value: vm.progress)
                }
            }
            .frame(height: 6)

            // Compact tonal URL strip
            if showURLStrip {
                HStack(spacing: 8) {
                    Image(systemName: "link")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(m3.onSurfaceVariant)
                    Text(attendanceURL.absoluteString)
                        .font(.caption)
                        .foregroundStyle(m3.onSurfaceVariant)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(m3.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if let summary = vm.errorSummary, vm.allComplete {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                    Text(summary)
                        .font(.caption.weight(.medium))
                }
                .foregroundStyle(m3.onWarningContainer)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(m3.warningContainer, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(18)
        .background(m3.surfaceContainer, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func summaryTitle(isComplete: Bool) -> String {
        if !isComplete { return "Fan-out in progress" }
        if vm.failureCount == 0 { return "All succeeded" }
        return vm.successCount > 0 ? "Completed with issues" : "Fan-out failed"
    }

    private func summarySubtitle(isComplete: Bool, pending: Int) -> String {
        if !isComplete {
            return "\(vm.successCount) OK · \(vm.failureCount) failed · \(pending) pending"
        }
        return "\(vm.successCount) of \(selectedSessions.count) succeeded"
    }

    // MARK: - Per-identity M3 segmented row

    private func sessionRow(_ session: UserSession, index: Int, total: Int) -> some View {
        let status = vm.statuses[session.id] ?? .signing
        let expanded = vm.expandedIds.contains(session.id)
        let hasResult = vm.resultHTML[session.id] != nil
        let shape = M3SegmentedShape.shape(index: index, total: total)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                statusBadge(status)

                VStack(alignment: .leading, spacing: 2) {
                    Text(session.displayName)
                        .font(.body.weight(.medium))
                        .foregroundStyle(m3.onSurface)
                        .lineLimit(1)
                    Text(statusDetail(status))
                        .font(.caption)
                        .foregroundStyle(statusTextColor(status))
                }

                Spacer(minLength: 8)

                if status == .failure || status == .expired {
                    Button {
                        vm.retry(session: session)
                    } label: {
                        Text("Retry")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(status == .expired ? m3.onWarningContainer : m3.onErrorContainer)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                status == .expired ? m3.warningContainer : m3.errorContainer,
                                in: Capsule()
                            )
                    }
                    .buttonStyle(PressableButtonStyle())
                }

                if hasResult {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(m3.onSurfaceVariant)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                guard hasResult else { return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                    vm.toggleExpanded(session.id)
                }
            }

            if expanded, let html = vm.resultHTML[session.id] {
                ResultWebView(html: html, baseURL: attendanceURL)
                    .frame(height: 300)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(m3.surfaceContainer, in: shape)
    }

    private func statusBadge(_ status: SignStatus) -> some View {
        let bg: Color = {
            switch status {
            case .signing: m3.primaryContainer
            case .success: m3.successContainer
            case .failure: m3.errorContainer
            case .expired: m3.warningContainer
            }
        }()
        let fg: Color = {
            switch status {
            case .signing: m3.primary
            case .success: m3.success
            case .failure: m3.error
            case .expired: m3.warning
            }
        }()

        return ZStack {
            Circle()
                .fill(bg)
                .frame(width: 38, height: 38)
            if status == .signing {
                ProgressView()
                    .controlSize(.small)
                    .tint(fg)
            } else {
                Image(systemName: statusGlyph(status))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(fg)
                    .contentTransition(.symbolEffect(.replace))
            }
        }
    }

    private func statusGlyph(_ status: SignStatus) -> String {
        switch status {
        case .signing: "arrow.clockwise"
        case .success: "checkmark"
        case .failure: "xmark"
        case .expired: "exclamationmark"
        }
    }

    private func statusTextColor(_ status: SignStatus) -> Color {
        switch status {
        case .signing: m3.onSurfaceVariant
        case .success: m3.success
        case .failure: m3.error
        case .expired: m3.warning
        }
    }

    private func statusDetail(_ status: SignStatus) -> String {
        switch status {
        case .signing: "Request in flight…"
        case .success: "Signed in"
        case .failure: "Request failed"
        case .expired: "Session expired"
        }
    }
}

// MARK: - Result WebView

private struct ResultWebView: UIViewRepresentable {
    let html: String
    let baseURL: URL

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        cfg.defaultWebpagePreferences.allowsContentJavaScript = false
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.isOpaque = false
        wv.backgroundColor = .clear
        wv.scrollView.backgroundColor = .clear
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if context.coordinator.lastHTML != html {
            context.coordinator.lastHTML = html
            uiView.loadHTMLString(html, baseURL: baseURL)
        }
    }

    final class Coordinator {
        var lastHTML: String?
    }
}
