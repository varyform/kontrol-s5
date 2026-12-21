import Foundation
import Testing
@testable import S5Kit

struct ReadmeAnimationTests {
    static let frames = 80, beat = 10  // 4 s at 20 fps, 120 BPM: 8 beats, loops cleanly.

    /// Deck A's level at frame `f`: a kick on each beat, a hi-hat between,
    /// the bar's downbeat into the red.
    static func level(_ f: Int) -> UInt8 {
        let phase = Double(f % beat) / Double(beat)
        let kick = exp(-phase * 4.5) * (f % (beat * 4) == 0 ? 66 : 52)
        let hat = f % beat == beat / 2 ? 10.0 : 0
        let wobble = Double((f * 37) % 11) - 5
        return UInt8(max(0, min(127, 62 + kick + hat + wobble)))
    }

    /// `S5_README_FRAMES=<dir> swift test --filter writesReadmeFrames` writes
    /// both screens in Orbit with their tracks (deck A playing, B paused) as PNG frames, side by
    /// side as on the S5; `bin/make-readme-animation` turns them into WebP.
    @Test func writesReadmeFrames() throws {
        guard let dir = ProcessInfo.processInfo.environment["S5_README_FRAMES"] else { return }
        let states = ThemeTests.sampleStates(), tracks = SampleDecks.tracks()
        var paused = Page(states[1].1, states[1].2)
        paused.show(tracks[1])
        let right = shown(paused)
        for f in 0..<Self.frames {
            var st = states[0].1
            st.feedback[Address(6, .cc, Catalog.Info.meter)] = Self.level(f)
            // The track creeps on; small enough that the jump back on looping is barely seen.
            st.feedback[Address(0, .cc, Catalog.Info.progress)] = UInt8(47 + 2 * f / Self.frames)
            var playing = Page(st, states[0].2)
            playing.show(tracks[0])
            let left = shown(playing)
            try write(left, right, frame: f, to: dir)
        }
    }

    /// `S5_README_FEED_FRAMES=<dir> swift test --filter writesFeedFrames`
    /// writes the screens with djay's feed: deck A in the Waveform theme, its
    /// waveform scrolling at djay's pace, and deck B browsing the library.
    @Test func writesFeedFrames() throws {
        guard let dir = ProcessInfo.processInfo.environment["S5_README_FEED_FRAMES"] else { return }
        let states = ThemeTests.sampleStates(), tracks = SampleDecks.tracks()
        var browsing = Page(states[1].1, states[1].2)
        browsing.show(tracks[1])
        browsing.browser = SampleDecks.browser()
        let right = shown(browsing, theme: .waveform)
        for f in 0..<Self.frames {
            var st = states[0].1
            st.feedback[Address(6, .cc, Catalog.Info.meter)] = Self.level(f)
            var page = Page(st, states[0].2)
            var track = tracks[0]
            track.wavePoint = (track.wavePoint ?? 0) + Int(Wave.pointsPerSecond * Double(f) / 20)
            page.show(track)
            try write(shown(page, theme: .waveform), right, frame: f, to: dir)
        }
    }

    /// `S5_README_PICKER_FRAMES=<dir> swift test --filter writesPickerFrames`
    /// writes the theme picker going through every theme: the previews on the
    /// left screen, deck B in the picked one on the right.
    @Test func writesPickerFrames() throws {
        guard let dir = ProcessInfo.processInfo.environment["S5_README_PICKER_FRAMES"] else { return }
        let states = ThemeTests.sampleStates()
        var picker = Page(states[0].1, states[0].2), deck = Page(states[1].1, states[1].2)
        picker.themePicker = true
        deck.show(SampleDecks.tracks()[1])
        for (f, theme) in Theme.all.enumerated() {
            try write(shown(picker, theme: theme), shown(deck, theme: theme), frame: f, to: dir)
        }
    }

    /// Both screens side by side as on the S5, as frame `frame`.
    private func write(_ left: Pixels, _ right: Pixels, frame f: Int, to dir: String) throws {
        let (w, h, gap) = (Pixels.width, Pixels.height, 16)
        var rgba = [UInt8](repeating: 255, count: (w * 2 + gap) * h * 4)
        for y in 0..<h {
            for x in 0..<gap { rgba.replaceSubrange(((y * (w * 2 + gap) + w + x) * 4)..<((y * (w * 2 + gap) + w + x) * 4 + 3), with: [16, 16, 20]) }
            rgba.replaceSubrange((y * (w * 2 + gap) * 4)..<((y * (w * 2 + gap) + w) * 4), with: left.rgba[(y * w * 4)..<((y + 1) * w * 4)])
            rgba.replaceSubrange(((y * (w * 2 + gap) + w + gap) * 4)..<(((y + 1) * (w * 2 + gap)) * 4), with: right.rgba[(y * w * 4)..<((y + 1) * w * 4)])
        }
        try ThemeTests.writePNG(rgba, width: w * 2 + gap, height: h,
                                to: URL(fileURLWithPath: dir).appendingPathComponent(String(format: "%03d.png", f)))
    }

    /// What the S5 shows: 16-bit, dithered where the theme is.
    private func shown(_ page: Page, theme: Theme = .orbit) -> Pixels {
        ScreenFrame.preview(ScreenFrame.rgb565(PageRenderer.render(page, theme: theme), dither: theme.dither))
    }
}
