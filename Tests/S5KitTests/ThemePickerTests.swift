import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import S5Kit

@Suite struct ThemePickerTests {
    @Test func aTapStepsTheThemeOnRelease() {
        let b = Bridge(midi: Recorder())
        b.handle(.button("left_settings", pressed: true))
        #expect(b.state.themeSteps == 0 && b.state.themeHeld && !b.state.themePicker)
        b.handle(.button("left_settings", pressed: false))
        #expect(b.state.themeSteps == 1 && !b.state.themeHeld)
    }

    @Test func holdingAndTurningPicksWithoutTellingDjay() {
        let midi = Recorder()
        let b = Bridge(midi: midi)
        b.handle(.touch("left_browse_touch", touched: true))
        b.handle(.button("left_settings", pressed: true))
        b.handle(.encoder("left_browse", delta: 1))
        #expect(b.state.themePicker && Page(b.state, .left).themePicker && !Page(b.state, .right).themePicker)
        b.handle(.encoder("left_browse", delta: 1))
        b.handle(.encoder("right_browse", delta: -1))
        // A push would load a track; its release after letting go is swallowed too.
        b.handle(.button("left_browse_push", pressed: true))
        b.handle(.button("left_settings", pressed: false))
        b.handle(.button("left_browse_push", pressed: false))
        #expect(b.state.themeSteps == 1, "letting go keeps the theme picked, without another step")
        #expect(!b.state.themePicker && midi.sent.isEmpty && b.state.browseTurns == [0, 0])
        #expect(b.state.browseLoads == [1, 0], "the finger on BROWSE doesn't bring up the library")
        b.handle(.encoder("left_browse", delta: 1))
        b.handle(.button("left_browse_push", pressed: true))
        #expect(midi.sent.count == 2 && b.state.themeSteps == 1, "BROWSE is djay's again")
    }

    @Test func aPushFromBeforeIsStillReleased() {
        let midi = Recorder()
        let b = Bridge(midi: midi)
        b.handle(.button("left_browse_push", pressed: true))
        b.handle(.button("left_settings", pressed: true))
        b.handle(.button("left_browse_push", pressed: false))
        #expect(midi.sent.map(\.value) == [127, 0])
    }

    @Test func aLongHoldOpensThePickerAndKeepsTheTheme() {
        let b = Bridge(midi: Recorder())
        b.openThemePicker()
        #expect(!b.state.themePicker, "only while the button is down")
        b.handle(.button("left_settings", pressed: true))
        b.openThemePicker()
        #expect(b.state.themePicker)
        b.handle(.button("left_settings", pressed: false))
        #expect(b.state.themeSteps == 0 && !b.state.themePicker)
    }

    @Test func thePickerFramesTheThemeInUse() throws {
        let b = Bridge(midi: Recorder())
        b.handle(.button("left_settings", pressed: true))
        b.openThemePicker()
        let page = Page(b.state, .left)
        let started = Date()
        PageRenderer.prepareThemePicker()
        print("theme picker previews: \(Int(Date().timeIntervalSince(started) * 1000)) ms")
        let first = PageRenderer.render(page, theme: Theme.all[0]), last = PageRenderer.render(page, theme: Theme.all.last!)
        #expect(first != last)
        guard let dir = ProcessInfo.processInfo.environment["S5_THEME_PREVIEW"] else { return }
        for (name, px) in [("first", first), ("last", last), ("bulldozer", PageRenderer.render(page, theme: .bulldozer))] {
            let url = URL(fileURLWithPath: dir).appendingPathComponent("picker-\(name).png")
            let out = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(out, try #require(px.cgImage), nil)
            #expect(CGImageDestinationFinalize(out))
        }
    }
}
