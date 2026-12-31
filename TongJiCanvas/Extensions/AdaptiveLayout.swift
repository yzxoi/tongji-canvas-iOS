import SwiftUI

// MARK: - Hinge & Adaptive Layout Model

enum HingeStatus: String, Equatable, Sendable {
    case unavailable
    case closed
    case partiallyOpen
    case fullyOpen
}

enum HingeAxis: Equatable, Sendable {
    case none
    case vertical   // Splits left / right (e.g. iPhone Duo unfolded landscape 951×669)
    case horizontal // Splits top / bottom (e.g. iPhone Duo unfolded portrait 669×951)
}

enum AdaptiveLayoutTier: String, Equatable, Sendable {
    /// Standard iPhone portrait (e.g. 402×874) or narrow Split View column
    case compactTall
    /// Short compact display — iPhone Duo Cover Display (466×678), iPhone SE, or small landscape
    case compactShort
    /// Unfolded portrait (669×951) or iPad portrait — 3-col Groups + centered 600pt single-col Identities (2A)
    case expandedPortrait
    /// Unfolded landscape (951×669), iPad landscape, or wide landscape — 2-pane split + corner FAB (1A)
    case expandedLandscape
}

struct AdaptiveLayout: Equatable, Sendable {
    let size: CGSize
    let tier: AdaptiveLayoutTier
    let hingeStatus: HingeStatus
    let hingeAxis: HingeAxis
    let divisionRect: CGRect?

    static let defaultCompact = AdaptiveLayout(
        size: .zero,
        tier: .compactTall,
        hingeStatus: .unavailable,
        hingeAxis: .none,
        divisionRect: nil
    )

    static func resolve(
        size: CGSize,
        hingeStatus: HingeStatus = .unavailable,
        divisionRect: CGRect? = nil
    ) -> AdaptiveLayout {
        guard size.width > 0, size.height > 0 else {
            return AdaptiveLayout(
                size: size,
                tier: .compactTall,
                hingeStatus: hingeStatus,
                hingeAxis: .none,
                divisionRect: divisionRect
            )
        }

        let tier: AdaptiveLayoutTier
        if size.width >= 700, size.width > size.height {
            tier = .expandedLandscape
        } else if size.width >= 580, size.height >= size.width {
            tier = .expandedPortrait
        } else if size.height < 720 {
            tier = .compactShort
        } else {
            tier = .compactTall
        }

        let axis = resolveHingeAxis(size: size, hingeStatus: hingeStatus, divisionRect: divisionRect)

        return AdaptiveLayout(
            size: size,
            tier: tier,
            hingeStatus: hingeStatus,
            hingeAxis: axis,
            divisionRect: divisionRect
        )
    }

    private static func resolveHingeAxis(
        size: CGSize,
        hingeStatus: HingeStatus,
        divisionRect: CGRect?
    ) -> HingeAxis {
        if let rect = divisionRect, rect.width > 0 || rect.height > 0 {
            return rect.height >= rect.width ? .vertical : .horizontal
        }
        if hingeStatus == .partiallyOpen {
            return size.width > size.height ? .vertical : .horizontal
        }
        return .none
    }

    // MARK: - Derived layout metrics

    var isExpanded: Bool {
        tier == .expandedLandscape || tier == .expandedPortrait
    }

    /// True on short landscape phones (e.g. 874×402) where vertical chrome should stay tight.
    var isCompactHeight: Bool {
        size.height > 0 && size.height < 520
    }

    /// True when the device is half-folded horizontally (tabletop posture, Decision 3A).
    var isTabletop: Bool {
        hingeStatus == .partiallyOpen && hingeAxis == .horizontal && size.height >= 500
    }

    /// Total gutter separating left & right panes across the vertical hinge in `.expandedLandscape`.
    var verticalSplitGutter: CGFloat {
        if hingeAxis == .vertical, let rect = divisionRect, rect.width > 0 {
            return max(24, rect.width + 20)
        }
        return 24
    }

    /// Width of the left pane in `.expandedLandscape`, aligned to the physical hinge when present.
    func leftPaneWidth(for availableWidth: CGFloat) -> CGFloat {
        guard availableWidth > 0 else { return 0 }
        let gutter = verticalSplitGutter
        if hingeAxis == .vertical, let rect = divisionRect,
           rect.midX > availableWidth * 0.35, rect.midX < availableWidth * 0.65 {
            return max(260, rect.midX - gutter / 2)
        }
        return max(260, (availableWidth - gutter) / 2)
    }

    /// Center Y coordinate of the horizontal crease in Tabletop mode (Decision 3A).
    func tabletopSplitY(for availableHeight: CGFloat) -> CGFloat {
        guard availableHeight > 0 else { return 0 }
        if hingeAxis == .horizontal, let rect = divisionRect,
           rect.midY > availableHeight * 0.30, rect.midY < availableHeight * 0.70 {
            return rect.midY
        }
        return availableHeight * 0.50
    }

    /// Height reserved for the horizontal hinge band in Tabletop mode.
    var tabletopCreaseHeight: CGFloat {
        if hingeAxis == .horizontal, let rect = divisionRect, rect.height > 0 {
            return max(16, rect.height + 12)
        }
        return 16
    }

    /// Comfortable reading width for single-column sections on `.expandedPortrait` (Decision 2A).
    var readableColumnMaxWidth: CGFloat {
        tier == .expandedPortrait ? 600 : .infinity
    }

    /// Horizontal screen padding tailored to display width.
    var horizontalPadding: CGFloat {
        isExpanded ? 24 : 18
    }
}

// MARK: - Environment

private struct AdaptiveLayoutKey: EnvironmentKey {
    static let defaultValue: AdaptiveLayout = .defaultCompact
}

extension EnvironmentValues {
    var adaptiveLayout: AdaptiveLayout {
        get { self[AdaptiveLayoutKey.self] }
        set { self[AdaptiveLayoutKey.self] = newValue }
    }
}

// MARK: - Live Observer Modifier

private struct LayoutProbe: Equatable {
    let size: CGSize
    let divisionRect: CGRect?
}

private struct AdaptiveLayoutObserverModifier: ViewModifier {
    @State private var measuredSize: CGSize = .zero
    @State private var divisionRect: CGRect? = nil
    @State private var hingeStatus: HingeStatus = .unavailable

    private var resolvedLayout: AdaptiveLayout {
        AdaptiveLayout.resolve(
            size: measuredSize,
            hingeStatus: hingeStatus,
            divisionRect: divisionRect
        )
    }

    func body(content: Content) -> some View {
        content
            .environment(\.adaptiveLayout, resolvedLayout)
            .background {
                GeometryReader { proxy in
                    let rect = Self.extractDivisionRect(from: proxy)
                    let probe = LayoutProbe(size: proxy.size, divisionRect: rect)
                    Color.clear
                        .task(id: probe) {
                            measuredSize = probe.size
                            divisionRect = probe.divisionRect
                        }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
            .modifier(HingeObserverModifier(hingeStatus: $hingeStatus))
    }

    private static func extractDivisionRect(from proxy: GeometryProxy) -> CGRect? {
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            let regions = proxy.reservedRegions(kind: .division, options: [.includeInactive])
            if let active = regions.first(where: \.isActive) {
                return active.frame
            }
            return regions.first?.frame
        }
        #endif
        return nil
    }
}

private struct HingeObserverModifier: ViewModifier {
    @Binding var hingeStatus: HingeStatus

    func body(content: Content) -> some View {
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, newContext in
                guard let hinge = newContext.hinge else {
                    hingeStatus = .unavailable
                    return
                }
                switch hinge.status {
                case .closed:
                    hingeStatus = .closed
                case .partiallyOpen:
                    hingeStatus = .partiallyOpen
                case .fullyOpen:
                    hingeStatus = .fullyOpen
                default:
                    hingeStatus = .unavailable
                }
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// MARK: - View Extensions

extension View {
    /// Measures window/full-screen geometry, physical fold division regions, and live hinge status (iOS 27.1+).
    func observeAdaptiveLayout() -> some View {
        modifier(AdaptiveLayoutObserverModifier())
    }

    /// Presents spacious page-sized sheets on expanded displays (iPhone Duo unfolded / iPad) on iOS 18+.
    @ViewBuilder
    func adaptivePageSheet() -> some View {
        if #available(iOS 18.0, *) {
            self.presentationSizing(.page)
        } else {
            self
        }
    }

    /// Presents comfortable form-sized sheets on expanded displays (iPhone Duo unfolded / iPad) on iOS 18+.
    @ViewBuilder
    func adaptiveFormSheet() -> some View {
        if #available(iOS 18.0, *) {
            self.presentationSizing(.form)
        } else {
            self
        }
    }

    /// Disables the iPhone Duo Cover Display vertical toolbar rail so custom Material 3 layouts
    /// use the full 466pt cover display width with a standard horizontal status bar (iOS 27.1+).
    @ViewBuilder
    func preferHorizontalBarsOnCoverDisplay() -> some View {
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            self.toolbarVerticalBehavior(.disabled)
        } else {
            self
        }
        #else
        self
        #endif
    }
}
