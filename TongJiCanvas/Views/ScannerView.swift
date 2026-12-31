import SwiftUI
@preconcurrency import AVFoundation

// MARK: - ScannerView

struct ScannerView: View {
    var armedSessions: [UserSession] = []
    var onDetected: (URL) -> Void
    @StateObject private var vm = ScannerViewModel()

    var body: some View {
        ScannerContentView(
            vm: vm,
            armedSessions: armedSessions,
            onDetected: onDetected
        )
        .observeAdaptiveLayout()
        .preferHorizontalBarsOnCoverDisplay()
    }
}

private struct ScannerContentView: View {
    @ObservedObject var vm: ScannerViewModel
    let armedSessions: [UserSession]
    let onDetected: (URL) -> Void

    @Environment(\.dismiss) var dismiss
    @Environment(\.adaptiveLayout) private var layout
    @AppStorage("appColorTheme") private var themeRaw: String = AppColorTheme.indigo.rawValue

    private var darkM3: M3Palette {
        (AppColorTheme(rawValue: themeRaw) ?? .indigo).palette(for: .dark)
    }

    var body: some View {
        GeometryReader { geo in
            let isTabletop = layout.isTabletop
            let splitY = layout.tabletopSplitY(for: geo.size.height)
            let creaseHeight = layout.tabletopCreaseHeight
            let topPaneHeight = max(220, splitY - creaseHeight / 2)

            ZStack {
                // 1. Single persistent camera preview (never torn down across fold/unfold transitions)
                CameraPreview(session: vm.captureSession, device: vm.activeDevice)
                    .ignoresSafeArea()

                // 2. Dimmed overlay with cut-out viewfinder + animated scanning line
                ScannerOverlay(
                    isPaused: vm.isPaused,
                    state: overlayState,
                    activeRegionHeight: isTabletop ? topPaneHeight : nil
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)

                // 3. State-driven hero (centred over the active viewfinder when paused)
                heroOverlay(in: geo.size, topPaneHeight: isTabletop ? topPaneHeight : nil)
                    .allowsHitTesting(false)

                // 4. Foreground chrome
                if isTabletop {
                    tabletopChrome(topPaneHeight: topPaneHeight, creaseHeight: creaseHeight)
                } else {
                    standardChrome
                }
            }
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
        .onTapGesture(count: 2) { vm.toggleZoom() }
        .onAppear { vm.start() }
        .onDisappear { vm.stop() }
        .onChange(of: vm.detectedURL) { _, url in
            if let url { onDetected(url) }
        }
    }

    private var overlayState: ScannerOverlay.State {
        if vm.detectedURL != nil { return .success }
        if vm.isPaused           { return .invalid }
        return .scanning
    }

    // MARK: - Standard Full-Screen Chrome (Portrait / Cover / Unfolded Flat / Compact Landscape)

    private var standardChrome: some View {
        ZStack {
            VStack {
                topBar(isTabletop: false)
                Spacer()
                if !layout.isCompactHeight || vm.isPaused {
                    bottomControls
                        .frame(maxWidth: 440)
                }
            }
            .padding(.horizontal, 20)

            // On short compact landscape phones (e.g. 874×402), move Torch/Zoom pill to trailing edge
            if layout.isCompactHeight && !vm.isPaused {
                HStack {
                    Spacer()
                    compactLandscapeRail
                        .padding(.trailing, 20)
                }
            }
        }
    }

    private var compactLandscapeRail: some View {
        VStack(spacing: 8) {
            torchButton
            zoomButton
        }
        .padding(7)
        .background(.ultraThinMaterial, in: Capsule())
    }

    // MARK: - Decision 3A: Half-Folded Tabletop Scanner Chrome

    private func tabletopChrome(topPaneHeight: CGFloat, creaseHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            // Upper half: top bar over viewfinder
            VStack {
                topBar(isTabletop: true)
                Spacer()
            }
            .padding(.horizontal, 20)
            .frame(height: topPaneHeight)

            // Hinge divider band
            Rectangle()
                .fill(Color(hex: 0x0B0D12))
                .frame(height: creaseHeight)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Color.white.opacity(0.08))
                        .frame(height: 0.5)
                }

            // Lower half: solid dark tabletop control deck
            tabletopControlDeck
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(hex: 0x0F1219).ignoresSafeArea(edges: .bottom))
        }
        .ignoresSafeArea(edges: .bottom)
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: vm.isPaused)
    }

    private var tabletopControlDeck: some View {
        VStack(spacing: 20) {
            if vm.isPaused {
                if vm.detectedURL != nil {
                    successBanner
                        .frame(maxWidth: 440)
                } else {
                    invalidBanner
                        .frame(maxWidth: 440)
                }
            } else {
                VStack(spacing: 6) {
                    Text("Tabletop Scanner Ready")
                        .font(.system(size: 21, weight: .semibold, design: .rounded))
                        .foregroundStyle(darkM3.onSurface)

                    Text(tabletopSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(darkM3.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                }

                if !armedSessions.isEmpty {
                    tabletopArmedChips
                }

                HStack(spacing: 14) {
                    tabletopTile(
                        active: vm.torchOn,
                        title: vm.torchOn ? "Torch On" : "Torch",
                        action: vm.toggleTorch
                    ) {
                        Image(systemName: vm.torchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                            .font(.system(size: 20, weight: .semibold))
                    }
                    .accessibilityLabel(vm.torchOn ? "Turn torch off" : "Turn torch on")

                    tabletopTile(
                        active: vm.isZoomed,
                        title: vm.isZoomed ? "Zoom Active" : "Zoom",
                        action: vm.toggleZoom
                    ) {
                        Text(vm.isZoomed ? String(format: "%.0f×", vm.zoomFactor) : "1×")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    .accessibilityLabel(vm.isZoomed ? "Zoom 2×" : "Zoom 1×")
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }

    private var tabletopSubtitle: String {
        let n = armedSessions.count
        if n == 0 { return "Place Duo half-folded facing the QR code" }
        let unit = n == 1 ? "identity" : "identities"
        return "\(n) \(unit) armed · Place Duo half-folded facing the QR code"
    }

    private var tabletopArmedChips: some View {
        let visible = Array(armedSessions.prefix(3))
        let overflow = max(0, armedSessions.count - visible.count)

        return HStack(spacing: 8) {
            ForEach(visible) { session in
                HStack(spacing: 7) {
                    Text(String(session.displayName.prefix(1)).uppercased())
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(darkM3.primaryContainer)
                        .frame(width: 22, height: 22)
                        .background(darkM3.onPrimaryContainer, in: Circle())

                    Text(session.displayName)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(darkM3.onPrimaryContainer)
                        .lineLimit(1)
                }
                .padding(.leading, 5)
                .padding(.trailing, 11)
                .padding(.vertical, 5)
                .background(darkM3.primaryContainer.opacity(0.85), in: Capsule())
            }

            if overflow > 0 {
                Text("+\(overflow)")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(darkM3.onSurfaceVariant)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(darkM3.surfaceContainerHigh, in: Capsule())
            }
        }
    }

    private func tabletopTile<Icon: View>(
        active: Bool,
        title: String,
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                icon()
                    .foregroundStyle(active ? darkM3.onPrimaryContainer : darkM3.onSurface)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(active ? darkM3.onPrimaryContainer : darkM3.onSurfaceVariant)
            }
            .frame(width: 136, height: 78)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(active ? darkM3.primaryContainer : darkM3.surfaceContainerHigh)
            )
        }
        .buttonStyle(PressableButtonStyle())
        .animation(.spring(response: 0.25, dampingFraction: 0.82), value: active)
    }

    // MARK: - Top bar (close + status)

    private func topBar(isTabletop: Bool) -> some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.15), lineWidth: 0.5))
            }
            .buttonStyle(PressableButtonStyle())

            Spacer()

            statusChip(isTabletop: isTabletop)
                .id("\(overlayState)-\(isTabletop)")
                .transition(.scale.combined(with: .opacity))
        }
        .padding(.top, 12)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: overlayState)
    }

    @ViewBuilder
    private func statusChip(isTabletop: Bool) -> some View {
        switch overlayState {
        case .scanning:
            chip(
                icon: "qrcode.viewfinder",
                label: isTabletop ? "Scanning · Tabletop" : "Scanning",
                tint: .white
            )
        case .success:
            chip(icon: "checkmark", label: "Acquired", tint: .green)
        case .invalid:
            chip(icon: "exclamationmark.triangle.fill", label: "Invalid QR", tint: .orange)
        }
    }

    private func chip(icon: String, label: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
            Text(label)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
    }

    // MARK: - Centre hero (success checkmark / warning glyph)

    @ViewBuilder
    private func heroOverlay(in size: CGSize, topPaneHeight: CGFloat?) -> some View {
        let frame = ScannerOverlay.scanFrame(in: size, activeRegionHeight: topPaneHeight)

        ZStack {
            if vm.isPaused {
                if vm.detectedURL != nil {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 64))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .green)
                        .transition(.scale(scale: 0.7).combined(with: .opacity))
                } else {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 64))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .orange)
                        .transition(.scale(scale: 0.7).combined(with: .opacity))
                }
            }
        }
        .position(x: frame.midX, y: frame.midY)
        .ignoresSafeArea()
        .animation(.snappy(duration: 0.3), value: overlayState)
    }

    // MARK: - Bottom controls (Standard mode)

    @ViewBuilder
    private var bottomControls: some View {
        Group {
            if vm.isPaused {
                if vm.detectedURL != nil {
                    successBanner
                } else {
                    invalidBanner
                }
            } else {
                scanningControls
            }
        }
        .padding(.bottom, layout.isCompactHeight ? 14 : 28)
        .animation(.snappy(duration: 0.3), value: vm.isPaused)
        .animation(.snappy(duration: 0.3), value: vm.detectedURL != nil)
    }

    private var scanningControls: some View {
        VStack(spacing: 14) {
            Text("Align QR code within frame")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.92))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())

            HStack(spacing: 8) {
                torchButton
                zoomButton
            }
            .padding(7)
            .background(.ultraThinMaterial, in: Capsule())
        }
    }

    private var torchButton: some View {
        Button(action: vm.toggleTorch) {
            Image(systemName: vm.torchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(vm.torchOn ? darkM3.onPrimaryContainer : .white)
                .frame(width: 48, height: 48)
                .background(
                    vm.torchOn ? AnyShapeStyle(darkM3.primaryContainer) : AnyShapeStyle(Color.white.opacity(0.14)),
                    in: Circle()
                )
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(vm.torchOn ? "Turn torch off" : "Turn torch on")
    }

    private var zoomButton: some View {
        Button(action: vm.toggleZoom) {
            Text(vm.isZoomed ? String(format: "%.0f×", vm.zoomFactor) : "1×")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(vm.isZoomed ? darkM3.onPrimaryContainer : .white)
                .frame(width: 48, height: 48)
                .background(
                    vm.isZoomed ? AnyShapeStyle(darkM3.primaryContainer) : AnyShapeStyle(Color.white.opacity(0.14)),
                    in: Circle()
                )
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(vm.isZoomed ? "Zoom 2×" : "Zoom 1×")
    }

    private var successBanner: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                ProgressView()
                    .tint(.white)
                Text("Proceeding to fan-out…")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
            }
            if let url = vm.detectedURL {
                Text(url.absoluteString)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var invalidBanner: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Not a Canvas attendance link", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)

            if let raw = vm.lastResult {
                Text(raw)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(2)
                    .truncationMode(.middle)
            }

            Button {
                vm.resume()
            } label: {
                Text("Scan again")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(darkM3.onFabContainer)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(darkM3.fabContainer, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PressableButtonStyle())
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

// MARK: - ViewModel

@MainActor
final class ScannerViewModel: NSObject, ObservableObject, AVCaptureMetadataOutputObjectsDelegate {
    nonisolated(unsafe) let captureSession = AVCaptureSession()
    nonisolated(unsafe) var captureDevice: AVCaptureDevice?

    @Published var activeDevice: AVCaptureDevice? = nil
    @Published var isPaused    = false
    @Published var torchOn     = false
    @Published var lastResult: String? = nil
    @Published var detectedURL: URL?   = nil
    @Published var zoomFactor: CGFloat = 1.0

    /// True when zoom is meaningfully above 1.0.
    var isZoomed: Bool { zoomFactor > 1.15 }

    private let queue = DispatchQueue(label: "scanner.queue")
    private nonisolated(unsafe) var isConfigured = false

    // MARK: Session lifecycle

    func start() {
        queue.async { [captureSession, weak self] in
            guard let self else { return }

            if !self.isConfigured {
                captureSession.beginConfiguration()

                let preferredType: AVCaptureDevice.DeviceType =
                    AVCaptureDevice.default(.builtInDualCamera, for: .video, position: .back) != nil
                    ? .builtInDualCamera
                    : .builtInWideAngleCamera

                guard let device = AVCaptureDevice.default(preferredType, for: .video, position: .back),
                      let input  = try? AVCaptureDeviceInput(device: device),
                      captureSession.canAddInput(input)
                else { captureSession.commitConfiguration(); return }

                captureSession.addInput(input)

                let output = AVCaptureMetadataOutput()
                if captureSession.canAddOutput(output) {
                    captureSession.addOutput(output)
                    output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
                    output.metadataObjectTypes = [.qr, .dataMatrix, .aztec]
                }

                captureSession.commitConfiguration()

                self.captureDevice = device
                self.isConfigured = true
            }

            if !captureSession.isRunning {
                captureSession.startRunning()
            }

            if let device = self.captureDevice {
                let zoom = device.videoZoomFactor
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.activeDevice = device
                    self.zoomFactor = zoom
                }
            }
        }
    }

    func stop() {
        captureDevice?.setZoomImmediate(1.0)
        zoomFactor = 1.0
        queue.async { [captureSession] in
            if captureSession.isRunning { captureSession.stopRunning() }
        }
        setTorch(false)
    }

    // MARK: Controls

    func toggleTorch() {
        torchOn.toggle()
        setTorch(torchOn)
    }

    /// Toggle between 1× and 2× zoom. On dual-camera devices this may switch
    /// from the wide lens to the telephoto lens around the device's switch-over factor.
    func toggleZoom() {
        guard let device = captureDevice else { return }
        let target: CGFloat = zoomFactor > 1.15 ? 1.0 : 2.0
        device.rampZoom(toFactor: target, rate: 8)
        withAnimation(.easeOut(duration: 0.25)) { zoomFactor = target }
    }

    func resume() {
        isPaused    = false
        lastResult  = nil
        detectedURL = nil
        captureDevice?.rampZoom(toFactor: 1.0, rate: 8)
        withAnimation(.easeOut(duration: 0.25)) { zoomFactor = 1.0 }
    }

    private func setTorch(_ on: Bool) {
        let device = captureDevice ?? AVCaptureDevice.default(for: .video)
        guard let device, device.hasTorch else { return }
        try? device.lockForConfiguration()
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
    }

    // MARK: AVCaptureMetadataOutputObjectsDelegate

    nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput,
                                     didOutput objects: [AVMetadataObject],
                                     from connection: AVCaptureConnection) {
        guard let obj = objects.first as? AVMetadataMachineReadableCodeObject,
              let raw = obj.stringValue, !raw.isEmpty
        else { return }

        Task { @MainActor [weak self] in
            guard let self, !self.isPaused else { return }

            self.lastResult = raw
            self.isPaused   = true

            let isValidURL = URL(string: raw)?.scheme?.hasPrefix("http") == true
            UINotificationFeedbackGenerator().notificationOccurred(isValidURL ? .success : .warning)
            if isValidURL { self.detectedURL = URL(string: raw) }
        }
    }
}

// MARK: - Camera Preview (with iOS 17+ AVCaptureDevice.RotationCoordinator)

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let device: AVCaptureDevice?

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.videoPreviewLayer.session = session
        v.videoPreviewLayer.videoGravity = .resizeAspectFill
        v.configureRotation(device: device)
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        if uiView.videoPreviewLayer.session !== session {
            uiView.videoPreviewLayer.session = session
        }
        uiView.configureRotation(device: device)
    }

    @MainActor
    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var videoPreviewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

        private weak var observedDevice: AVCaptureDevice?
        private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
        private var previewAngleObservation: NSKeyValueObservation?

        override func layoutSubviews() {
            super.layoutSubviews()
            videoPreviewLayer.frame = bounds
            applyCurrentRotation()
        }

        func configureRotation(device: AVCaptureDevice?) {
            guard device !== observedDevice else {
                applyCurrentRotation()
                return
            }
            previewAngleObservation?.invalidate()
            previewAngleObservation = nil
            rotationCoordinator = nil
            observedDevice = device

            guard let device else { return }
            let coordinator = AVCaptureDevice.RotationCoordinator(
                device: device,
                previewLayer: videoPreviewLayer
            )
            rotationCoordinator = coordinator
            applyRotation(coordinator.videoRotationAngleForHorizonLevelPreview)

            previewAngleObservation = coordinator.observe(
                \.videoRotationAngleForHorizonLevelPreview,
                options: [.new]
            ) { [weak self] _, change in
                guard let angle = change.newValue else { return }
                Task { @MainActor [weak self] in
                    self?.applyRotation(angle)
                }
            }
        }

        private func applyCurrentRotation() {
            if let coordinator = rotationCoordinator {
                applyRotation(coordinator.videoRotationAngleForHorizonLevelPreview)
            }
        }

        private func applyRotation(_ angle: CGFloat) {
            guard let connection = videoPreviewLayer.connection,
                  connection.isVideoRotationAngleSupported(angle) else { return }
            connection.videoRotationAngle = angle
        }
    }
}

// MARK: - Scanner Overlay

struct ScannerOverlay: View {
    enum State { case scanning, success, invalid }

    let isPaused: Bool
    let state: State
    var activeRegionHeight: CGFloat? = nil

    /// Reference time for the scanning animation cycle.
    @SwiftUI.State private var startTime = Date()

    var body: some View {
        TimelineView(.animation(paused: isPaused)) { timeline in
            Canvas { ctx, size in
                let frame = Self.scanFrame(in: size, activeRegionHeight: activeRegionHeight)

                // Dim outside the viewfinder cutout
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(0.55)))
                ctx.blendMode = .destinationOut
                ctx.fill(Path(roundedRect: frame, cornerRadius: 28), with: .color(.white))
                ctx.blendMode = .normal

                // Corner accents — colour reflects state
                let accent = stateColor
                drawCorners(&ctx, frame: frame, color: accent, length: 32, width: 5)

                // Subtle scan line — only while actively scanning
                if !isPaused {
                    let elapsed = timeline.date.timeIntervalSince(startTime)
                    let cycle = elapsed.truncatingRemainder(dividingBy: 2.4) / 2.4
                    let progress = cycle < 0.5 ? cycle * 2 : 2 - cycle * 2
                    let inset: CGFloat = 24
                    let lineY = frame.minY + inset + (frame.height - 2 * inset) * CGFloat(progress)

                    var line = Path()
                    line.move(to: CGPoint(x: frame.minX + 18, y: lineY))
                    line.addLine(to: CGPoint(x: frame.maxX - 18, y: lineY))
                    ctx.stroke(line, with: .color(accent.opacity(0.85)), lineWidth: 1.75)
                }
            }
            .compositingGroup()
        }
        .onAppear { startTime = Date() }
        .onChange(of: isPaused) { _, paused in if !paused { startTime = Date() } }
    }

    private var stateColor: Color {
        switch state {
        case .scanning: return .white
        case .success:  return .green
        case .invalid:  return .orange
        }
    }

    nonisolated static func scanFrame(in size: CGSize, activeRegionHeight: CGFloat? = nil) -> CGRect {
        if let topH = activeRegionHeight {
            let side = min(min(size.width * 0.56, topH * 0.58), 240)
            let y = max(72, (topH - side) / 2 + 16)
            return CGRect(
                x: (size.width - side) / 2,
                y: y,
                width: side,
                height: side
            )
        }
        let isLandscape = size.width > size.height
        let ratio: CGFloat = isLandscape ? 0.58 : 0.68
        let side = min(min(size.width, size.height) * ratio, 320)
        let y = isLandscape ? (size.height - side) / 2 : (size.height - side) / 2.2
        return CGRect(
            x: (size.width - side) / 2,
            y: y,
            width: side,
            height: side
        )
    }

    private func drawCorners(_ ctx: inout GraphicsContext, frame: CGRect,
                             color: Color, length: CGFloat, width: CGFloat) {
        let radius: CGFloat = 28
        let shading = GraphicsContext.Shading.color(color)

        // Top-left
        var p = Path()
        p.move(to: CGPoint(x: frame.minX, y: frame.minY + length))
        p.addLine(to: CGPoint(x: frame.minX, y: frame.minY + radius))
        p.addQuadCurve(to: CGPoint(x: frame.minX + radius, y: frame.minY),
                       control: CGPoint(x: frame.minX, y: frame.minY))
        p.addLine(to: CGPoint(x: frame.minX + length, y: frame.minY))
        ctx.stroke(p, with: shading, style: StrokeStyle(lineWidth: width, lineCap: .round))

        // Top-right
        p = Path()
        p.move(to: CGPoint(x: frame.maxX - length, y: frame.minY))
        p.addLine(to: CGPoint(x: frame.maxX - radius, y: frame.minY))
        p.addQuadCurve(to: CGPoint(x: frame.maxX, y: frame.minY + radius),
                       control: CGPoint(x: frame.maxX, y: frame.minY))
        p.addLine(to: CGPoint(x: frame.maxX, y: frame.minY + length))
        ctx.stroke(p, with: shading, style: StrokeStyle(lineWidth: width, lineCap: .round))

        // Bottom-left
        p = Path()
        p.move(to: CGPoint(x: frame.minX, y: frame.maxY - length))
        p.addLine(to: CGPoint(x: frame.minX, y: frame.maxY - radius))
        p.addQuadCurve(to: CGPoint(x: frame.minX + radius, y: frame.maxY),
                       control: CGPoint(x: frame.minX, y: frame.maxY))
        p.addLine(to: CGPoint(x: frame.minX + length, y: frame.maxY))
        ctx.stroke(p, with: shading, style: StrokeStyle(lineWidth: width, lineCap: .round))

        // Bottom-right
        p = Path()
        p.move(to: CGPoint(x: frame.maxX - length, y: frame.maxY))
        p.addLine(to: CGPoint(x: frame.maxX - radius, y: frame.maxY))
        p.addQuadCurve(to: CGPoint(x: frame.maxX, y: frame.maxY - radius),
                       control: CGPoint(x: frame.maxX, y: frame.maxY))
        p.addLine(to: CGPoint(x: frame.maxX, y: frame.maxY - length))
        ctx.stroke(p, with: shading, style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}
