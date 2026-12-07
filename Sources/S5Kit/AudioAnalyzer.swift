import Accelerate
import Foundation

/// What the visualizer reacts to.
public struct AudioFeatures: Sendable {
    /// Loudness per side, 0...1.
    public var left: Float
    public var right: Float
    /// Spectrum in log-spaced bands from bass up, 0...1; empty when only levels are known.
    public var bands: [Float]
    /// 1 on a kick, falling to 0 before the next.
    public var beat: Float
    /// The latest samples, mono, about -1...1, oldest first; empty when unknown.
    public var wave: [Float]

    public init(left: Float, right: Float, bands: [Float] = [], beat: Float = 0, wave: [Float] = []) {
        (self.left, self.right, self.bands, self.beat, self.wave) = (left, right, bands, beat, wave)
    }

    /// Djay's deck levels (A-D, 0...1) when there's no audio to analyse.
    public static func levels(_ decks: [Double]) -> AudioFeatures {
        func at(_ i: Int) -> Float { Float(i < decks.count ? max(0, min(1, decks[i])) : 0) }
        return AudioFeatures(left: max(at(0), at(2)), right: max(at(1), at(3)))
    }

    public var energy: Float { max(left, right) }
    /// The lowest bands, or the level when there's no spectrum.
    public var bass: Float { bands.count >= 3 ? (bands[0] + bands[1] + bands[2]) / 3 : energy }
}

/// Turns audio into `AudioFeatures`: fed from the audio thread, read by the
/// visualizer about 30 times a second.
public final class AudioAnalyzer: @unchecked Sendable {
    public static let bandCount = 24
    static let fftSize = 2048
    static let waveLength = 960

    private let lock = NSLock()
    // Guarded by `lock`:
    private var leftRing = [Float](repeating: 0, count: AudioAnalyzer.fftSize)
    private var rightRing = [Float](repeating: 0, count: AudioAnalyzer.fftSize)
    private var head = 0
    private var sampleRate = 48_000.0
    private var lastSignal = Date.distantPast
    // Kick detection, on the audio as it comes in:
    private var low1: Float = 0, low2: Float = 0
    private var blockEnergy: Float = 0, blockCount = 0
    private var slowEnergy: Float = 0
    private var samplesSinceOnset = Int.max / 2
    private var onsets = 0

    // Used by `features` only:
    private let dft = vDSP_DFT_zrop_CreateSetup(nil, vDSP_Length(AudioAnalyzer.fftSize), .FORWARD)!
    private let window: [Float] = {
        var w = [Float](repeating: 0, count: AudioAnalyzer.fftSize)
        vDSP_hann_window(&w, vDSP_Length(w.count), Int32(vDSP_HANN_NORM))
        return w
    }()
    private var bands = [Float](repeating: 0, count: AudioAnalyzer.bandCount)
    private var beat: Float = 0
    private var lastTime: Double?
    private var waveGain: Float = 1

    public init() {}

    deinit { vDSP_DFT_DestroySetup(dft) }

    /// Interleaved or one-channel float samples; stereo is read from the
    /// first two channels.
    public func feed(_ samples: UnsafePointer<Float>, frames: Int, channels: Int, sampleRate: Double) {
        guard frames > 0, channels > 0 else { return }
        lock.withLock {
            self.sampleRate = sampleRate
            var loud = false
            for f in 0..<frames {
                let l = samples[f * channels]
                let r = channels > 1 ? samples[f * channels + 1] : l
                leftRing[head] = l
                rightRing[head] = r
                head = (head + 1) % Self.fftSize
                onset((l + r) * 0.5, sampleRate)
                if !loud, abs(l) > 1e-4 || abs(r) > 1e-4 { loud = true }
            }
            if loud { lastSignal = Date() }
        }
    }

    /// Two separate channels.
    public func feed(left: UnsafePointer<Float>, right: UnsafePointer<Float>, frames: Int, sampleRate: Double) {
        guard frames > 0 else { return }
        lock.withLock {
            self.sampleRate = sampleRate
            var loud = false
            for f in 0..<frames {
                leftRing[head] = left[f]
                rightRing[head] = right[f]
                head = (head + 1) % Self.fftSize
                onset((left[f] + right[f]) * 0.5, sampleRate)
                if !loud, abs(left[f]) > 1e-4 || abs(right[f]) > 1e-4 { loud = true }
            }
            if loud { lastSignal = Date() }
        }
    }

    /// Kicks: energy below ~150 Hz, in 5 ms blocks, jumping well above its
    /// recent average. A kick does that in a block or two; a bass note swells
    /// more slowly. Call with `lock` held.
    private func onset(_ x: Float, _ rate: Double) {
        let a = Float(1 - exp(-2 * Double.pi * 150 / rate))
        low1 += (x - low1) * a
        low2 += (low1 - low2) * a
        blockEnergy += low2 * low2
        blockCount += 1
        samplesSinceOnset += 1
        let block = Int(rate / 200)
        guard blockCount >= block else { return }
        let e = blockEnergy / Float(blockCount)
        blockEnergy = 0
        blockCount = 0
        if e > slowEnergy * 5, e > 1e-4, samplesSinceOnset > Int(rate * 0.22) {
            onsets += 1
            samplesSinceOnset = 0
        }
        // About 150 ms of memory.
        slowEnergy += (e - slowEnergy) * 0.035
    }

    /// Whether anything but silence came in lately.
    public var hasSignal: Bool { lock.withLock { Date().timeIntervalSince(lastSignal) < 2 } }

    public func features(time: Double) -> AudioFeatures {
        let n = Self.fftSize
        var l = [Float](repeating: 0, count: n), r = [Float](repeating: 0, count: n)
        let rate: Double = lock.withLock {
            // Oldest first.
            for i in 0..<n {
                l[i] = leftRing[(head + i) % n]
                r[i] = rightRing[(head + i) % n]
            }
            return sampleRate
        }
        let dt = Float(min(0.2, max(0.001, time - (lastTime ?? time - 1.0 / 30))))
        lastTime = time

        // Levels from the last 1024 samples, -50...0 dBFS to 0...1.
        func level(_ x: [Float]) -> Float {
            var ms: Float = 0
            x.withUnsafeBufferPointer { vDSP_measqv($0.baseAddress! + n / 2, 1, &ms, vDSP_Length(n / 2)) }
            let db = 10 * log10(max(ms, 1e-10))
            return max(0, min(1, (db + 50) / 50))
        }

        // Spectrum of the mono mix.
        var mono = [Float](repeating: 0, count: n)
        vDSP_vasm(l, 1, r, 1, [0.5], &mono, 1, vDSP_Length(n))
        vDSP_vmul(mono, 1, window, 1, &mono, 1, vDSP_Length(n))
        var re = [Float](repeating: 0, count: n / 2), im = [Float](repeating: 0, count: n / 2)
        var inRe = [Float](repeating: 0, count: n / 2), inIm = [Float](repeating: 0, count: n / 2)
        for i in 0..<n / 2 {
            inRe[i] = mono[2 * i]
            inIm[i] = mono[2 * i + 1]
        }
        vDSP_DFT_Execute(dft, inRe, inIm, &re, &im)
        var power = [Float](repeating: 0, count: n / 2)
        for i in 1..<n / 2 { power[i] = re[i] * re[i] + im[i] * im[i] }

        // Log-spaced bands from 35 Hz to 16 kHz.
        let binHz = rate / Double(n)
        for b in 0..<Self.bandCount {
            let lo = 35 * pow(16_000 / 35, Double(b) / Double(Self.bandCount))
            let hi = 35 * pow(16_000 / 35, Double(b + 1) / Double(Self.bandCount))
            let i0 = max(1, Int(lo / binHz)), i1 = max(i0 + 1, min(n / 2, Int(hi / binHz)))
            var peak: Float = 0
            for i in i0..<i1 { peak = max(peak, power[i]) }
            // Higher bands get a lift, since music has less energy up there.
            let db = 10 * log10(max(peak, 1e-12)) + Float(b) * 0.8
            let target = max(0, min(1, (db - 14) / 46))
            let speed: Float = target > bands[b] ? 0.7 : min(1, dt * 5)
            bands[b] += (target - bands[b]) * speed
        }

        // Beat: a kick found by `onset` since the last look.
        let kicked = lock.withLock {
            defer { onsets = 0 }
            return onsets > 0
        }
        if kicked { beat = 1 } else { beat = max(0, beat - dt * 3.5) }

        // The newest samples for the oscilloscope, kept at a steady size.
        var wave = (0..<Self.waveLength).map { (l[n - Self.waveLength + $0] + r[n - Self.waveLength + $0]) * 0.5 }
        var peak: Float = 0
        vDSP_maxmgv(wave, 1, &peak, vDSP_Length(wave.count))
        let wanted = peak > 1e-3 ? min(8, 0.9 / peak) : waveGain
        waveGain += (wanted - waveGain) * (wanted < waveGain ? 0.5 : min(1, dt * 1.5))
        vDSP_vsmul(wave, 1, [waveGain], &wave, 1, vDSP_Length(wave.count))

        return AudioFeatures(left: level(l), right: level(r), bands: bands, beat: beat, wave: wave)
    }
}
