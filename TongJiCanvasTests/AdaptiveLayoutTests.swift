import Testing
import CoreGraphics
@testable import TongJiCanvas

struct AdaptiveLayoutTests {

    @Test func standardIPhonePortraitResolvesCompactTall() {
        let layout = AdaptiveLayout.resolve(size: CGSize(width: 402, height: 874))
        #expect(layout.tier == .compactTall)
        #expect(!layout.isExpanded)
        #expect(!layout.isCompactHeight)
        #expect(!layout.isTabletop)
    }

    @Test func duoCoverDisplayResolvesCompactShort() {
        let layout = AdaptiveLayout.resolve(size: CGSize(width: 466, height: 678), hingeStatus: .closed)
        #expect(layout.tier == .compactShort)
        #expect(!layout.isExpanded)
        #expect(!layout.isTabletop)
    }

    @Test func duoUnfoldedLandscapeAlignsSplitToVerticalHinge() {
        let crease = CGRect(x: 472, y: 0, width: 8, height: 669)
        let layout = AdaptiveLayout.resolve(
            size: CGSize(width: 951, height: 669),
            hingeStatus: .fullyOpen,
            divisionRect: crease
        )
        #expect(layout.tier == .expandedLandscape)
        #expect(layout.isExpanded)
        #expect(layout.hingeAxis == .vertical)
        #expect(!layout.isTabletop)
        #expect(layout.verticalSplitGutter == 28) // max(24, 8 + 20)
        // midX = 476, gutter/2 = 14 => leftPaneWidth = 462
        #expect(layout.leftPaneWidth(for: 951) == 462)
    }

    @Test func duoUnfoldedPortraitUses600ptReadableColumn() {
        let crease = CGRect(x: 0, y: 472, width: 669, height: 8)
        let layout = AdaptiveLayout.resolve(
            size: CGSize(width: 669, height: 951),
            hingeStatus: .fullyOpen,
            divisionRect: crease
        )
        #expect(layout.tier == .expandedPortrait)
        #expect(layout.hingeAxis == .horizontal)
        #expect(!layout.isTabletop)
        #expect(layout.readableColumnMaxWidth == 600)
    }

    @Test func duoPartiallyOpenPortraitActivatesTabletop() {
        let crease = CGRect(x: 0, y: 470, width: 669, height: 10)
        let layout = AdaptiveLayout.resolve(
            size: CGSize(width: 669, height: 951),
            hingeStatus: .partiallyOpen,
            divisionRect: crease
        )
        #expect(layout.tier == .expandedPortrait)
        #expect(layout.hingeAxis == .horizontal)
        #expect(layout.isTabletop)
        #expect(layout.tabletopSplitY(for: 951) == 475)
        #expect(layout.tabletopCreaseHeight == 22) // max(16, 10 + 12)
    }

    @Test func duoPartiallyOpenLandscapeIsBookModeNotTabletop() {
        let crease = CGRect(x: 472, y: 0, width: 8, height: 669)
        let layout = AdaptiveLayout.resolve(
            size: CGSize(width: 951, height: 669),
            hingeStatus: .partiallyOpen,
            divisionRect: crease
        )
        #expect(layout.tier == .expandedLandscape)
        #expect(layout.hingeAxis == .vertical)
        #expect(!layout.isTabletop)
    }

    @Test func standardIPhoneLandscapeResolvesCompactHeightExpandedLandscape() {
        let layout = AdaptiveLayout.resolve(size: CGSize(width: 874, height: 402))
        #expect(layout.tier == .expandedLandscape)
        #expect(layout.isCompactHeight)
        #expect(!layout.isTabletop)
    }

    @Test func smallIPhoneLandscapeResolvesCompactShort() {
        let layout = AdaptiveLayout.resolve(size: CGSize(width: 667, height: 375))
        #expect(layout.tier == .compactShort)
        #expect(layout.isCompactHeight)
    }

    @Test func zeroSizeFallsBackToCompactTall() {
        let layout = AdaptiveLayout.resolve(size: .zero)
        #expect(layout.tier == .compactTall)
        #expect(!layout.isTabletop)
    }

    @Test func scannerOverlayTabletopFrameStaysInsideTopPane() {
        let frame = ScannerOverlay.scanFrame(
            in: CGSize(width: 669, height: 951),
            activeRegionHeight: 465
        )
        #expect(frame.minY >= 72)
        #expect(frame.maxY < 465)
        #expect(frame.width == frame.height)
    }
}
