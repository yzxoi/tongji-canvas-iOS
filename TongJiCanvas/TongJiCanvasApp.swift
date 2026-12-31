import SwiftUI

@main
struct TongJiCanvasApp: App {
    @StateObject private var repo = SessionRepository()
    @AppStorage("colorSchemeMode") private var schemeMode: Int = ColorSchemeMode.system.rawValue

    private var colorScheme: ColorScheme? {
        switch ColorSchemeMode(rawValue: schemeMode) ?? .system {
        case .system: nil
        case .light:  .light
        case .dark:   .dark
        }
    }

    var body: some Scene {
        WindowGroup {
            M3ThemeHost {
                MainView()
            }
            .environmentObject(repo)
            .preferredColorScheme(colorScheme)
        }
    }
}

private struct M3ThemeHost<Content: View>: View {
    @AppStorage("appColorTheme") private var themeRaw: String = AppColorTheme.indigo.rawValue
    @Environment(\.colorScheme) private var colorScheme
    let content: () -> Content

    var body: some View {
        let theme = AppColorTheme(rawValue: themeRaw) ?? .indigo
        let palette = theme.palette(for: colorScheme)
        content()
            .observeAdaptiveLayout()
            .environment(\.m3, palette)
            .tint(palette.primary)
            .animation(.easeInOut(duration: 0.25), value: palette)
    }
}
