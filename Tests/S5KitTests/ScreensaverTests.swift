import Foundation
import Testing
@testable import S5Kit

@Suite struct ScreensaverTests {
    @Test func bothModesDrawLinesOnBlack() {
        for mode in Screensaver.modes.indices {
            let saver = Screensaver(seed: 7, mode: mode)
            var frames: [Pixels] = []
            for f in 0..<60 { frames = saver.frame(time: Double(f) / 30) }
            #expect(frames.count == 2)
            let all = frames.flatMap { px in stride(from: 0, to: px.rgba.count, by: 4).map { max(px.rgba[$0], px.rgba[$0 + 1], px.rgba[$0 + 2]) } }
            let lit = all.filter { $0 > 60 }.count
            #expect(lit > 500, "\(saver.modeName) draws lines")
            #expect(Double(lit) / Double(all.count) < 0.25, "\(saver.modeName) is mostly black")
        }
    }

    @Test func playingDeckOrInputWakes() {
        var idle = Idle(after: 10)
        let steps: [(Double, Bool, Bool, Bool)] = [  // now, touched, playing, expected
            (0, false, false, false), (9.9, false, false, false), (10.1, false, false, true),
            (11, true, false, false), (30, false, true, false), (39, false, false, false), (41, false, false, true),
        ]
        for (now, touched, playing, expected) in steps {
            if touched { idle.touched(now: now) }
            let asleep = idle.update(now: now, playing: playing)
            #expect(asleep == expected, "at \(now)")
        }
    }

    /// `S5_VIS_PREVIEW=<dir>` writes a few frames of each mode.
    @Test func writesPreviews() throws {
        guard let dir = ProcessInfo.processInfo.environment["S5_VIS_PREVIEW"] else { return }
        for mode in Screensaver.modes.indices {
            let saver = Screensaver(seed: 3, mode: mode)
            for f in 0..<300 {
                let frames = saver.frame(time: Double(f) / 30)
                guard f % 60 == 59 else { continue }
                for (s, px) in frames.enumerated() {
                    try ThemeTests.writePNG(px, to: URL(fileURLWithPath: dir)
                        .appendingPathComponent("saver-\(saver.modeName.lowercased())-\(f / 60)-\(s).png"))
                }
            }
        }
    }
}
