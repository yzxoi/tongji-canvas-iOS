import SwiftUI

// MARK: - About view (Material 3 Expressive tonal cards + segmented links)

struct AboutView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.openURL) var openURL
    @Environment(\.m3) private var m3

    private var appVersion: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    heroHeader
                    overviewCard
                    repositoriesSection
                    acknowledgementsCard
                }
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .background(m3.surface.ignoresSafeArea())
            .preferHorizontalBarsOnCoverDisplay()
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var heroHeader: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(m3.primaryContainer)
                    .frame(width: 72, height: 72)
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(m3.primary)
            }

            VStack(spacing: 4) {
                Text("Canvas Session Multiplexer")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(m3.onSurface)
                Text("Concurrent Per-User HTTP Proxy")
                    .font(.subheadline)
                    .foregroundStyle(m3.onSurfaceVariant)
            }

            HStack(spacing: 8) {
                if let version = appVersion {
                    metaChip("v\(version)")
                }
                metaChip("Swift 6")
                metaChip("iOS 17+")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func metaChip(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(m3.onPrimaryContainer)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(m3.primaryContainer, in: Capsule())
    }

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Overview")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(m3.onSurfaceVariant)
                .padding(.leading, 4)

            Text("""
            An experimental iOS client exploring per-user HTTP session isolation for concurrent multi-account attendance submission on Tongji University's Canvas LMS.

            Instead of serialising requests through a shared Cookie store, credentials are injected as explicit per-request Cookie headers over ephemeral URLSession instances — achieving true task-level parallelism under Swift 6 structured concurrency.
            """)
            .font(.subheadline)
            .foregroundStyle(m3.onSurfaceVariant)
            .lineSpacing(3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(m3.surfaceContainer, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }

    private var repositoriesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Repositories")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(m3.onSurfaceVariant)
                .padding(.leading, 4)

            VStack(spacing: 3) {
                linkRow(
                    title: "Session Multiplexer (iOS)",
                    subtitle: "github.com/yzxoi/tongji-canvas-iOS",
                    url: "https://github.com/yzxoi/tongji-canvas-iOS",
                    icon: "apple.logo",
                    index: 0, total: 3
                )
                linkRow(
                    title: "TongJi Canvas (Android)",
                    subtitle: "github.com/mmmlllnnn/TongJi_Canvas",
                    url: "https://github.com/mmmlllnnn/TongJi_Canvas",
                    icon: "candybarphone",
                    index: 1, total: 3
                )
                linkRow(
                    title: "TongJi Canvas (Web)",
                    subtitle: "github.com/mmmlllnnn/TongJi_Canvas_Web",
                    url: "https://github.com/mmmlllnnn/TongJi_Canvas_Web",
                    icon: "globe",
                    index: 2, total: 3
                )
            }
        }
    }

    private func linkRow(
        title: String,
        subtitle: String,
        url: String,
        icon: String,
        index: Int,
        total: Int
    ) -> some View {
        Button {
            if let u = URL(string: url) { openURL(u) }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(m3.surfaceContainerHigh)
                        .frame(width: 38, height: 38)
                    Image(systemName: icon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(m3.primary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(m3.onSurface)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(m3.onSurfaceVariant)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Image(systemName: "arrow.up.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(m3.onSurfaceVariant)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(m3.surfaceContainer, in: M3SegmentedShape.shape(index: index, total: total))
        }
        .buttonStyle(PressableButtonStyle())
    }

    private var acknowledgementsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Acknowledgements")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(m3.onSurfaceVariant)
                .padding(.leading, 4)

            Text("""
            The Android and Web reference implementations by mmmlllnnn provided the initial API analysis and problem framing. This iOS port investigates the same problem space under a different concurrency model — replacing sequential CookieManager mutation with per-request header injection.

            All trademarks and service marks are property of their respective owners.
            """)
            .font(.subheadline)
            .foregroundStyle(m3.onSurfaceVariant)
            .lineSpacing(3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(m3.surfaceContainer, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }
}
