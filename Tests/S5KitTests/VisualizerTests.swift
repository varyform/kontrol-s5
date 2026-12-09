import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import S5Kit

@Suite struct VisualizerTests {
    /// A kick on every beat at 124 BPM, louder on the left.
    static func levels(_ t: Double) -> [Double] {
        let beat = t * 124 / 60
        let kick = pow(1 - beat.truncatingRemainder(dividingBy: 1), 3)
        return [0.45 + 0.5 * kick, 0.3 + 0.45 * kick, 0, 0]
    }

    /// Only ticked effects take turns, and without a duration only Shift+AUX changes it.
    @Test func rotationAndDuration() {
        let v = Visualizer(effect: 0)
        v.rotation = [0, 2]
        v.duration = 1
        var seen: Set<String> = []
        for f in 0..<120 { _ = v.frame(time: Double(f) / 10, audio: SampleDecks.audio(time: Double(f) / 10), skips: 0); seen.insert(v.effectName) }
        #expect(seen == ["Comets", "Waves"])

        let held = Visualizer(effect: 3)
        held.duration = nil
        for f in 0..<100 { _ = held.frame(time: Double(f), audio: SampleDecks.audio(time: Double(f)), skips: 0) }
        #expect(held.effectName == "Warp")
        _ = held.frame(time: 101, audio: SampleDecks.audio(time: 101), skips: 1)
        #expect(held.effectName != "Warp")
    }

    @Test func everyEffectFillsBothScreens() {
        for e in Visualizer.effects.indices {
            let v = Visualizer(effect: e)
            let analyzer = AudioAnalyzer()
            var track = SyntheticTrack()
            var frames: [Pixels] = []
            for f in 0..<40 {
                AudioAnalyzerTests.feed(analyzer, track.next(1600), channels: 2)
                frames = v.frame(time: Double(f) / 30, audio: analyzer.features(time: Double(f) / 30), skips: 0)
            }
            #expect(v.effectName == Visualizer.effects[e])
            #expect(frames.count == 2)
            for px in frames {
                #expect(px.rgba.count == Pixels.width * Pixels.height * 4)
                #expect(px.rgba.enumerated().contains { $0.offset % 4 != 3 && $0.element > 40 }, "\(v.effectName) draws something")
            }
        }
    }

    @Test func levelsAloneSkipEffectsThatNeedAudio() {
        let v = Visualizer(effect: 4)
        _ = v.frame(time: 0, levels: [0.5, 0.5, 0, 0], skips: 0)
        #expect(v.effectName != "Spectrum")
    }

    @Test func skipChangesEffect() {
        let v = Visualizer(effect: 0)
        _ = v.frame(time: 0, levels: [], skips: 0)
        _ = v.frame(time: 0.1, levels: [], skips: 1)
        #expect(v.effectName != Visualizer.effects[0])
    }

    /// `S5_VIS_PREVIEW=<dir> swift test -c release --filter writesVisualizerPreviews`
    /// writes PNG frames of each effect across both screens, as the S5 shows
    /// them, and prints frame times.
    @Test func writesVisualizerPreviews() throws {
        guard let dir = ProcessInfo.processInfo.environment["S5_VIS_PREVIEW"] else { return }
        let fps = 30.0, seconds = 8.0
        for e in Visualizer.effects.indices {
            let v = Visualizer(effect: e)
            let analyzer = AudioAnalyzer()
            var track = SyntheticTrack()
            let folder = URL(fileURLWithPath: dir).appendingPathComponent(Visualizer.effects[e].lowercased())
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let n = Int(fps * seconds)
            var spent = 0.0
            for f in 0..<n {
                let t = 2 + Double(f) / fps
                let start = Date()
                track.next(Int(48_000 / fps)).withUnsafeBufferPointer {
                    analyzer.feed($0.baseAddress!, frames: $0.count / 2, channels: 2, sampleRate: 48_000)
                }
                let screens = v.frame(time: t, audio: analyzer.features(time: t), skips: 0)
                let shown = screens.map { ScreenFrame.preview(ScreenFrame.rgb565($0, dither: true)) }
                spent += Date().timeIntervalSince(start)
                var both = [UInt8](repeating: 255, count: Visualizer.width * Visualizer.height * 4)
                for y in 0..<Pixels.height {
                    for s in 0..<2 {
                        let src = y * Pixels.width * 4
                        let dst = (y * Visualizer.width + s * Pixels.width) * 4
                        both.replaceSubrange(dst..<dst + Pixels.width * 4, with: shown[s].rgba[src..<src + Pixels.width * 4])
                    }
                }
                let image = CGImage(width: Visualizer.width, height: Visualizer.height, bitsPerComponent: 8, bitsPerPixel: 32,
                                    bytesPerRow: Visualizer.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                    provider: CGDataProvider(data: Data(both) as CFData)!, decode: nil,
                                    shouldInterpolate: false, intent: .defaultIntent)!
                let url = folder.appendingPathComponent(String(format: "%04d.png", f))
                let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
                CGImageDestinationAddImage(dest, image, nil)
                guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
            }
            print("VIS \(Visualizer.effects[e]): \(String(format: "%.1f", spent / Double(n) * 1000)) ms per frame incl. dithering")
        }
    }
}
