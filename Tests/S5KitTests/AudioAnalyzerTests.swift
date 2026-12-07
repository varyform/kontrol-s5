import Foundation
import Testing
@testable import S5Kit

/// A made-up dance loop at 124 BPM: kick, bassline, hats and a chord pad.
struct SyntheticTrack {
    let rate = 48_000.0
    var t = 0.0

    mutating func next(_ frames: Int) -> [Float] {
        var out = [Float](repeating: 0, count: frames * 2)
        let beat = 60 / 124.0
        for f in 0..<frames {
            let pos = t.truncatingRemainder(dividingBy: beat)
            let kick = pos < 0.18 ? sin(2 * .pi * (50 + 90 * exp(-pos * 30)) * pos) * exp(-pos * 14) : 0
            let bar = Int(t / beat) % 4
            let bassHz = [55.0, 55, 65.4, 49][bar]
            let off = (t + beat / 2).truncatingRemainder(dividingBy: beat)
            let bass = sin(2 * .pi * bassHz * t) * 0.35 * min(1, off * 8) * exp(-off * 3)
            let hatPos = (t + beat / 2).truncatingRemainder(dividingBy: beat / 2)
            let hat = hatPos < 0.04 ? Double.random(in: -1...1) * 0.18 * exp(-hatPos * 90) : 0
            let pad = (sin(2 * .pi * 220 * t) + sin(2 * .pi * 277.2 * t) + sin(2 * .pi * 329.6 * t)) * 0.05
            let l = Float((kick * 0.8 + bass + hat + pad * 1.2))
            let r = Float((kick * 0.8 + bass + hat * 0.7 + pad * 0.8))
            out[f * 2] = l
            out[f * 2 + 1] = r
            t += 1 / rate
        }
        return out
    }
}

@Suite struct AudioAnalyzerTests {
    static func feed(_ a: AudioAnalyzer, _ samples: [Float], channels: Int) {
        samples.withUnsafeBufferPointer { a.feed($0.baseAddress!, frames: samples.count / channels, channels: channels, sampleRate: 48_000) }
    }

    @Test func silenceIsQuiet() {
        let a = AudioAnalyzer()
        Self.feed(a, [Float](repeating: 0, count: 4096), channels: 1)
        let f = a.features(time: 0)
        #expect(!a.hasSignal)
        #expect(f.left == 0 && f.right == 0)
        #expect(f.bands.allSatisfy { $0 < 0.05 })
    }

    @Test func aBassToneLightsTheBassBands() {
        let a = AudioAnalyzer()
        let tone = (0..<4096).map { Float(0.5 * sin(2 * Double.pi * 100 * Double($0) / 48_000)) }
        Self.feed(a, tone, channels: 1)
        var f = a.features(time: 0)
        for k in 1...5 { f = a.features(time: Double(k) / 30) }
        #expect(a.hasSignal)
        #expect(f.left > 0.7)
        let loudest = f.bands.indices.max { f.bands[$0] < f.bands[$1] }!
        #expect(loudest < 8, "100 Hz is a bass band, got \(loudest)")
        #expect(f.bands[18...].allSatisfy { $0 < 0.3 }, "\(f.bands)")
        #expect(f.wave.count == 960 && f.wave.map(abs).max()! > 0.5)
    }

    @Test func kicksAreBeats() {
        let a = AudioAnalyzer()
        var track = SyntheticTrack()
        var beats = 0
        var was: Float = 0
        for k in 0..<(30 * 8) {
            Self.feed(a, track.next(1600), channels: 2)
            let f = a.features(time: Double(k) / 30)
            if f.beat == 1, was < 1 { beats += 1 }
            was = f.beat
        }
        // 8 seconds at 124 BPM is about 16 kicks.
        #expect((12...18).contains(beats), "\(beats) beats")
    }
}
