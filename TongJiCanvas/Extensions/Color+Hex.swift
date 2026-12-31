import SwiftUI

// MARK: - Color hex initialiser

extension Color {
    init(hex: UInt32) {
        self.init(
            red:   Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >>  8) & 0xFF) / 255,
            blue:  Double( hex        & 0xFF) / 255
        )
    }
}

// MARK: - Material 3 Dynamic Color Themes

enum AppColorTheme: String, CaseIterable, Identifiable {
    case indigo     = "indigo"
    case ocean      = "ocean"
    case sage       = "sage"
    case glacier    = "glacier"
    case clay       = "clay"
    case monochrome = "monochrome"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .indigo:     "Indigo"
        case .ocean:      "Sky Blue"
        case .sage:       "Sage"
        case .glacier:    "Glacier"
        case .clay:       "Warm Clay"
        case .monochrome: "Monochrome"
        }
    }

    var icon: String {
        switch self {
        case .indigo:     "sparkles"
        case .ocean:      "drop.fill"
        case .sage:       "leaf.fill"
        case .glacier:    "snowflake"
        case .clay:       "sun.horizon.fill"
        case .monochrome: "circle.lefthalf.filled"
        }
    }

    func palette(for scheme: ColorScheme) -> M3Palette {
        M3Palette.make(theme: self, isDark: scheme == .dark)
    }
}

struct M3Palette: Equatable {
    let surface: Color
    let surfaceContainer: Color
    let surfaceContainerHigh: Color
    let primary: Color
    let onPrimary: Color
    let primaryContainer: Color
    let onPrimaryContainer: Color
    let fabContainer: Color
    let onFabContainer: Color
    let onSurface: Color
    let onSurfaceVariant: Color
    let outlineVariant: Color

    let success: Color
    let successContainer: Color
    let onSuccessContainer: Color

    let warning: Color
    let warningContainer: Color
    let onWarningContainer: Color

    let error: Color
    let errorContainer: Color
    let onErrorContainer: Color

    let isDark: Bool

    static func make(theme: AppColorTheme, isDark: Bool) -> M3Palette {
        let success            = isDark ? Color(hex: 0x81D89C) : Color(hex: 0x146C2E)
        let successContainer   = isDark ? Color(hex: 0x173B23) : Color(hex: 0xD2F0DA)
        let onSuccessContainer = isDark ? Color(hex: 0xC4EED0) : Color(hex: 0x072711)

        let warning            = isDark ? Color(hex: 0xFBBF24) : Color(hex: 0xB45309)
        let warningContainer   = isDark ? Color(hex: 0x3D2A10) : Color(hex: 0xFEF0C7)
        let onWarningContainer = isDark ? Color(hex: 0xFDE68A) : Color(hex: 0x451A03)

        let error              = isDark ? Color(hex: 0xF2B8B5) : Color(hex: 0xB3261E)
        let errorContainer     = isDark ? Color(hex: 0x521C19) : Color(hex: 0xF9DEDC)
        let onErrorContainer   = isDark ? Color(hex: 0xF9DEDC) : Color(hex: 0x410E0B)

        switch theme {
        case .indigo:
            return isDark
                ? M3Palette(
                    surface:              Color(hex: 0x121318),
                    surfaceContainer:     Color(hex: 0x1C1E26),
                    surfaceContainerHigh: Color(hex: 0x262934),
                    primary:              Color(hex: 0xB4C5FF),
                    onPrimary:            Color(hex: 0x0F2161),
                    primaryContainer:     Color(hex: 0x253264),
                    onPrimaryContainer:   Color(hex: 0xDDE3FF),
                    fabContainer:         Color(hex: 0x2E3E7A),
                    onFabContainer:       Color(hex: 0xE2E7FF),
                    onSurface:            Color(hex: 0xE4E5ED),
                    onSurfaceVariant:     Color(hex: 0x9FA3B2),
                    outlineVariant:       Color(hex: 0x363946),
                    success: success, successContainer: successContainer, onSuccessContainer: onSuccessContainer,
                    warning: warning, warningContainer: warningContainer, onWarningContainer: onWarningContainer,
                    error: error, errorContainer: errorContainer, onErrorContainer: onErrorContainer,
                    isDark: true
                )
                : M3Palette(
                    surface:              Color(hex: 0xFDFDFF),
                    surfaceContainer:     Color(hex: 0xF1F3F9),
                    surfaceContainerHigh: Color(hex: 0xE6E9F4),
                    primary:              Color(hex: 0x3B52B8),
                    onPrimary:            .white,
                    primaryContainer:     Color(hex: 0xDDE3FF),
                    onPrimaryContainer:   Color(hex: 0x0E1B54),
                    fabContainer:         Color(hex: 0xCFDAFF),
                    onFabContainer:       Color(hex: 0x091547),
                    onSurface:            Color(hex: 0x1A1C22),
                    onSurfaceVariant:     Color(hex: 0x5B5F6D),
                    outlineVariant:       Color(hex: 0xDCDFE9),
                    success: success, successContainer: successContainer, onSuccessContainer: onSuccessContainer,
                    warning: warning, warningContainer: warningContainer, onWarningContainer: onWarningContainer,
                    error: error, errorContainer: errorContainer, onErrorContainer: onErrorContainer,
                    isDark: false
                )

        case .ocean:
            return isDark
                ? M3Palette(
                    surface:              Color(hex: 0x111317),
                    surfaceContainer:     Color(hex: 0x1B1F26),
                    surfaceContainerHigh: Color(hex: 0x252A33),
                    primary:              Color(hex: 0xA8C7FA),
                    onPrimary:            Color(hex: 0x062E6F),
                    primaryContainer:     Color(hex: 0x183766),
                    onPrimaryContainer:   Color(hex: 0xD3E3FD),
                    fabContainer:         Color(hex: 0x10476D),
                    onFabContainer:       Color(hex: 0xC2E7FF),
                    onSurface:            Color(hex: 0xE3E5E9),
                    onSurfaceVariant:     Color(hex: 0x9EA5B0),
                    outlineVariant:       Color(hex: 0x333944),
                    success: success, successContainer: successContainer, onSuccessContainer: onSuccessContainer,
                    warning: warning, warningContainer: warningContainer, onWarningContainer: onWarningContainer,
                    error: error, errorContainer: errorContainer, onErrorContainer: onErrorContainer,
                    isDark: true
                )
                : M3Palette(
                    surface:              Color(hex: 0xFFFFFF),
                    surfaceContainer:     Color(hex: 0xF0F4F9),
                    surfaceContainerHigh: Color(hex: 0xE4ECF6),
                    primary:              Color(hex: 0x0B57D0),
                    onPrimary:            .white,
                    primaryContainer:     Color(hex: 0xD3E3FD),
                    onPrimaryContainer:   Color(hex: 0x041E49),
                    fabContainer:         Color(hex: 0xC2E7FF),
                    onFabContainer:       Color(hex: 0x001D35),
                    onSurface:            Color(hex: 0x1F1F1F),
                    onSurfaceVariant:     Color(hex: 0x5E6368),
                    outlineVariant:       Color(hex: 0xDBE2EC),
                    success: success, successContainer: successContainer, onSuccessContainer: onSuccessContainer,
                    warning: warning, warningContainer: warningContainer, onWarningContainer: onWarningContainer,
                    error: error, errorContainer: errorContainer, onErrorContainer: onErrorContainer,
                    isDark: false
                )

        case .sage:
            return isDark
                ? M3Palette(
                    surface:              Color(hex: 0x111412),
                    surfaceContainer:     Color(hex: 0x1B201D),
                    surfaceContainerHigh: Color(hex: 0x242B27),
                    primary:              Color(hex: 0x82D99E),
                    onPrimary:            Color(hex: 0x05381A),
                    primaryContainer:     Color(hex: 0x193B26),
                    onPrimaryContainer:   Color(hex: 0xCBEAD5),
                    fabContainer:         Color(hex: 0x204D32),
                    onFabContainer:       Color(hex: 0xCBEAD5),
                    onSurface:            Color(hex: 0xE3E7E4),
                    onSurfaceVariant:     Color(hex: 0x9AA59D),
                    outlineVariant:       Color(hex: 0x313B35),
                    success: success, successContainer: successContainer, onSuccessContainer: onSuccessContainer,
                    warning: warning, warningContainer: warningContainer, onWarningContainer: onWarningContainer,
                    error: error, errorContainer: errorContainer, onErrorContainer: onErrorContainer,
                    isDark: true
                )
                : M3Palette(
                    surface:              Color(hex: 0xFAFDFB),
                    surfaceContainer:     Color(hex: 0xEEF4F0),
                    surfaceContainerHigh: Color(hex: 0xE2ECE6),
                    primary:              Color(hex: 0x1B6D3F),
                    onPrimary:            .white,
                    primaryContainer:     Color(hex: 0xCFEBD7),
                    onPrimaryContainer:   Color(hex: 0x0A2E1A),
                    fabContainer:         Color(hex: 0xBEE6CC),
                    onFabContainer:       Color(hex: 0x072614),
                    onSurface:            Color(hex: 0x191D1A),
                    onSurfaceVariant:     Color(hex: 0x5B665F),
                    outlineVariant:       Color(hex: 0xD7E3DB),
                    success: success, successContainer: successContainer, onSuccessContainer: onSuccessContainer,
                    warning: warning, warningContainer: warningContainer, onWarningContainer: onWarningContainer,
                    error: error, errorContainer: errorContainer, onErrorContainer: onErrorContainer,
                    isDark: false
                )

        case .glacier:
            return isDark
                ? M3Palette(
                    surface:              Color(hex: 0x111415),
                    surfaceContainer:     Color(hex: 0x1B2022),
                    surfaceContainerHigh: Color(hex: 0x242B2E),
                    primary:              Color(hex: 0x7CD3DF),
                    onPrimary:            Color(hex: 0x00363D),
                    primaryContainer:     Color(hex: 0x143B40),
                    onPrimaryContainer:   Color(hex: 0xD2EEF2),
                    fabContainer:         Color(hex: 0x194D54),
                    onFabContainer:       Color(hex: 0xD2EEF2),
                    onSurface:            Color(hex: 0xE2E6E7),
                    onSurfaceVariant:     Color(hex: 0x99A5A8),
                    outlineVariant:       Color(hex: 0x313B3E),
                    success: success, successContainer: successContainer, onSuccessContainer: onSuccessContainer,
                    warning: warning, warningContainer: warningContainer, onWarningContainer: onWarningContainer,
                    error: error, errorContainer: errorContainer, onErrorContainer: onErrorContainer,
                    isDark: true
                )
                : M3Palette(
                    surface:              Color(hex: 0xFFFFFF),
                    surfaceContainer:     Color(hex: 0xF1F4F5),
                    surfaceContainerHigh: Color(hex: 0xE5ECEE),
                    primary:              Color(hex: 0x0E6973),
                    onPrimary:            .white,
                    primaryContainer:     Color(hex: 0xD2EDF0),
                    onPrimaryContainer:   Color(hex: 0x052B30),
                    fabContainer:         Color(hex: 0xBFE6EB),
                    onFabContainer:       Color(hex: 0x042327),
                    onSurface:            Color(hex: 0x191C1D),
                    onSurfaceVariant:     Color(hex: 0x5A6466),
                    outlineVariant:       Color(hex: 0xD8E3E5),
                    success: success, successContainer: successContainer, onSuccessContainer: onSuccessContainer,
                    warning: warning, warningContainer: warningContainer, onWarningContainer: onWarningContainer,
                    error: error, errorContainer: errorContainer, onErrorContainer: onErrorContainer,
                    isDark: false
                )

        case .clay:
            return isDark
                ? M3Palette(
                    surface:              Color(hex: 0x151312),
                    surfaceContainer:     Color(hex: 0x211E1C),
                    surfaceContainerHigh: Color(hex: 0x2C2724),
                    primary:              Color(hex: 0xF4AD8E),
                    onPrimary:            Color(hex: 0x451B0B),
                    primaryContainer:     Color(hex: 0x44261B),
                    onPrimaryContainer:   Color(hex: 0xFCE0D2),
                    fabContainer:         Color(hex: 0x593122),
                    onFabContainer:       Color(hex: 0xFCE0D2),
                    onSurface:            Color(hex: 0xEBE4E0),
                    onSurfaceVariant:     Color(hex: 0xABA09A),
                    outlineVariant:       Color(hex: 0x3C3531),
                    success: success, successContainer: successContainer, onSuccessContainer: onSuccessContainer,
                    warning: warning, warningContainer: warningContainer, onWarningContainer: onWarningContainer,
                    error: error, errorContainer: errorContainer, onErrorContainer: onErrorContainer,
                    isDark: true
                )
                : M3Palette(
                    surface:              Color(hex: 0xFDFBF9),
                    surfaceContainer:     Color(hex: 0xF4EFEA),
                    surfaceContainerHigh: Color(hex: 0xEAE2DA),
                    primary:              Color(hex: 0xA64B2A),
                    onPrimary:            .white,
                    primaryContainer:     Color(hex: 0xFBE0D2),
                    onPrimaryContainer:   Color(hex: 0x3B1608),
                    fabContainer:         Color(hex: 0xF7D2BF),
                    onFabContainer:       Color(hex: 0x331206),
                    onSurface:            Color(hex: 0x1F1B18),
                    onSurfaceVariant:     Color(hex: 0x6B615B),
                    outlineVariant:       Color(hex: 0xE5DBD2),
                    success: success, successContainer: successContainer, onSuccessContainer: onSuccessContainer,
                    warning: warning, warningContainer: warningContainer, onWarningContainer: onWarningContainer,
                    error: error, errorContainer: errorContainer, onErrorContainer: onErrorContainer,
                    isDark: false
                )

        case .monochrome:
            return isDark
                ? M3Palette(
                    surface:              Color(hex: 0x121315),
                    surfaceContainer:     Color(hex: 0x1D1F22),
                    surfaceContainerHigh: Color(hex: 0x282B30),
                    primary:              Color(hex: 0xEAECEF),
                    onPrimary:            Color(hex: 0x121315),
                    primaryContainer:     Color(hex: 0x2E3138),
                    onPrimaryContainer:   Color(hex: 0xF4F5F7),
                    fabContainer:         Color(hex: 0xEAECEF),
                    onFabContainer:       Color(hex: 0x121315),
                    onSurface:            Color(hex: 0xE8EAED),
                    onSurfaceVariant:     Color(hex: 0x9AA0A6),
                    outlineVariant:       Color(hex: 0x363A40),
                    success: success, successContainer: successContainer, onSuccessContainer: onSuccessContainer,
                    warning: warning, warningContainer: warningContainer, onWarningContainer: onWarningContainer,
                    error: error, errorContainer: errorContainer, onErrorContainer: onErrorContainer,
                    isDark: true
                )
                : M3Palette(
                    surface:              Color(hex: 0xFFFFFF),
                    surfaceContainer:     Color(hex: 0xF3F4F6),
                    surfaceContainerHigh: Color(hex: 0xE7E9ED),
                    primary:              Color(hex: 0x1F2024),
                    onPrimary:            .white,
                    primaryContainer:     Color(hex: 0xE4E6EB),
                    onPrimaryContainer:   Color(hex: 0x141518),
                    fabContainer:         Color(hex: 0x1F2024),
                    onFabContainer:       .white,
                    onSurface:            Color(hex: 0x1B1C1F),
                    onSurfaceVariant:     Color(hex: 0x5F6368),
                    outlineVariant:       Color(hex: 0xDFE2E7),
                    success: success, successContainer: successContainer, onSuccessContainer: onSuccessContainer,
                    warning: warning, warningContainer: warningContainer, onWarningContainer: onWarningContainer,
                    error: error, errorContainer: errorContainer, onErrorContainer: onErrorContainer,
                    isDark: false
                )
        }
    }
}

// MARK: - Environment integration

private struct M3PaletteKey: EnvironmentKey {
    static let defaultValue: M3Palette = AppColorTheme.indigo.palette(for: .light)
}

extension EnvironmentValues {
    var m3: M3Palette {
        get { self[M3PaletteKey.self] }
        set { self[M3PaletteKey.self] = newValue }
    }
}

// MARK: - Segmented list corner helper (consistent geometry regardless of selection)

enum M3SegmentedShape {
    static func shape(index: Int, total: Int, outer: CGFloat = 22, inner: CGFloat = 6) -> UnevenRoundedRectangle {
        let isFirst = index == 0
        let isLast  = index == max(total - 1, 0)
        return UnevenRoundedRectangle(
            topLeadingRadius:     isFirst ? outer : inner,
            bottomLeadingRadius:  isLast  ? outer : inner,
            bottomTrailingRadius: isLast  ? outer : inner,
            topTrailingRadius:    isFirst ? outer : inner,
            style: .continuous
        )
    }
}

// MARK: - Pressable button style

/// Subtle spring scale feedback for Material 3 tactile surfaces.
struct PressableButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.97
    var pressedOpacity: Double = 0.92

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .opacity(configuration.isPressed ? pressedOpacity : 1)
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: configuration.isPressed)
    }
}
