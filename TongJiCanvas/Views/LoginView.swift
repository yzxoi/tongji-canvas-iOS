import SwiftUI
import WebKit

// MARK: - View (Material 3 Custom-Tab-inspired IAM Login)

struct LoginView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.m3) private var m3
    @Environment(\.adaptiveLayout) private var layout
    @EnvironmentObject var repo: SessionRepository
    @StateObject private var vm = LoginViewModel()

    var onSaved: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                statusBar

                LoginWebViewWrapper(vm: vm)
                    .id(vm.isMobileUA)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(m3.surface.ignoresSafeArea())
            .preferHorizontalBarsOnCoverDisplay()
            .navigationTitle("IAM Sign-In")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("User Agent", selection: Binding(
                            get: { vm.isMobileUA },
                            set: { vm.switchUA(toMobile: $0) }
                        )) {
                            Label("Mobile", systemImage: "iphone").tag(true)
                            Label("Desktop", systemImage: "desktopcomputer").tag(false)
                        }
                    } label: {
                        Image(systemName: vm.isMobileUA ? "iphone" : "desktopcomputer")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .accessibilityLabel("User Agent: \(vm.isMobileUA ? "Mobile" : "Desktop")")
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear {
            vm.repo = repo
            vm.onSaved = {
                onSaved()
                dismiss()
            }
        }
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            if vm.loginDetected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(m3.success)
            } else if vm.currentURL.isEmpty {
                ProgressView()
                    .controlSize(.mini)
                    .tint(m3.primary)
            } else {
                Image(systemName: "lock.fill")
                    .font(.caption2)
                    .foregroundStyle(m3.onSurfaceVariant)
            }

            Text(vm.statusMessage)
                .font(.caption)
                .foregroundStyle(vm.loginDetected ? m3.success : m3.onSurfaceVariant)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, layout.isExpanded ? 20 : 16)
        .padding(.vertical, 9)
        .background(vm.loginDetected ? m3.successContainer : m3.surfaceContainer)
        .animation(.easeInOut(duration: 0.2), value: vm.loginDetected)
    }
}

// MARK: - WebView wrapper for login

struct LoginWebViewWrapper: UIViewRepresentable {
    let vm: LoginViewModel

    func makeCoordinator() -> Coordinator { Coordinator(vm: vm) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let wv = WKWebView(frame: .zero, configuration: config)
        wv.navigationDelegate = context.coordinator
        wv.allowsBackForwardNavigationGestures = true
        vm.configureWebView(wv)
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    class Coordinator: NSObject, WKNavigationDelegate {
        let vm: LoginViewModel
        init(vm: LoginViewModel) { self.vm = vm }

        private var mainResponse: HTTPURLResponse?

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            if action.targetFrame?.isMainFrame == true {
                mainResponse = nil
                await vm.willNavigate(webView, to: action.request.url)
            }
            return .allow
        }

        func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                     decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void) {
            if response.isForMainFrame { mainResponse = response.response as? HTTPURLResponse }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFinish _: WKNavigation!) {
            vm.finished(webView, response: mainResponse)
        }
    }

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        if view === coordinator.vm.webView { coordinator.vm.stop() }
    }
}
