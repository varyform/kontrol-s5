import Accelerate
import Foundation

/// Full-screen effects for the AUX button. The two screens are one 960×272
/// canvas, so things flow from the left screen to the right one and back.
/// Effects react to the audio (or djay's deck levels) and change every
/// `effectDuration` seconds, or on request.
public final class Visualizer {
    public static let effects = ["Comets", "Plasma", "Waves", "Warp", "Spectrum"]
    /// Effects that need a spectrum and waveform, not just levels.
    static let needsAudio: Set<Int> = [4]
    public static let width = Pixels.width * 2
    public static let height = Pixels.height
    public static let effectDuration = 20.0

    private let W = Visualizer.width, H = Visualizer.height
    /// Light added up over frames, RGB floats; trails fade by decaying it.
    private var acc: [Float]
    private var out: [[UInt8]]
    private var effect = 0
    private var switchedAt: Double?
    private var skips = 0
    private var lastTime: Double?
    private var left: Float = 0, right: Float = 0
    private var rng = SplitMix(seed: 0x5335)

    private let sine: [Float] = (0..<4096).map { Float(sin(Double($0) / 4096 * 2 * .pi)) }
    /// A loop through navy, violet, magenta, amber, gold and teal.
    private let palette: [(Float, Float, Float)] = {
        let stops: [(Float, Float, Float)] = [(0.04, 0.05, 0.2), (0.36, 0.12, 0.66), (0.92, 0.16, 0.56),
                                              (1, 0.52, 0.14), (1, 0.85, 0.45), (0.1, 0.62, 0.78)]
        return (0..<256).map { i in
            let f = Float(i) / 256 * Float(stops.count)
            let a = stops[Int(f) % stops.count], b = stops[(Int(f) + 1) % stops.count]
            let t = f - f.rounded(.down)
            let s = t * t * (3 - 2 * t)
            return (a.0 + (b.0 - a.0) * s, a.1 + (b.1 - a.1) * s, a.2 + (b.2 - a.2) * s)
        }
    }()

    // Comets
    private var comets: [(x: Float, y: Float)] = []
    private var sparks: [Spark] = []
    // Warp
    private var stars: [Star] = []

    struct Spark { var x, y, vx, vy, life: Float; var color: (Float, Float, Float) }
    struct Star { var x, y, z: Float; var warm: Bool }

    public init(effect: Int = 0) {
        acc = [Float](repeating: 0, count: W * H * 3)
        out = [[UInt8]](repeating: [UInt8](repeating: 255, count: Pixels.width * Pixels.height * 4), count: 2)
        self.effect = effect % Self.effects.count
    }

    public var effectName: String { Self.effects[effect] }

    /// One frame for each screen from djay's deck levels (A-D, 0...1).
    public func frame(time: Double, levels: [Double], skips: Int) -> [Pixels] {
        frame(time: time, audio: .levels(levels), skips: skips)
    }

    /// One frame for each screen. `time` in seconds; `skips` counts presses
    /// asking for the next effect.
    public func frame(time: Double, audio: AudioFeatures, skips: Int) -> [Pixels] {
        let dt = Float(min(0.1, max(0, time - (lastTime ?? time))))
        lastTime = time
        let full = !audio.bands.isEmpty
        if switchedAt == nil { start(effect, at: time) }
        if skips != self.skips || time - switchedAt! > Self.effectDuration || (!full && Self.needsAudio.contains(effect)) {
            self.skips = skips
            let choices = Self.effects.indices.filter { $0 != effect && (full || !Self.needsAudio.contains($0)) }
            start(choices[Int(rng.next() % UInt64(choices.count))], at: time)
        }
        // Quick to rise, slow to fall, like a VU meter.
        left += (audio.left - left) * (audio.left > left ? 0.6 : min(1, dt * 2.5))
        right += (audio.right - right) * (audio.right > right ? 0.6 : min(1, dt * 2.5))
        var a = audio
        (a.left, a.right) = (left, right)
        let t = Float(time - switchedAt!)
        let fade = min(1, t / 0.6)

        switch effect {
        case 0: comets(t, dt, a)
        case 1: plasma(t, a, fade)
        case 2: waves(t, a)
        case 3: warp(t, dt, a)
        default: spectrum(a)
        }
        if effect != 1 { tonemap(fade) }
        return out.map { Pixels(rgba: $0) }
    }

    private func start(_ e: Int, at time: Double) {
        effect = e
        switchedAt = time
        vDSP_vclr(&acc, 1, vDSP_Length(acc.count))
        comets = []
        sparks = []
        stars = (0..<420).map { _ in newStar(z: rng.unit() * 0.95 + 0.05) }
    }

    // MARK: Effects

    /// Three glowing comets sweeping across both screens, shedding sparks on loud parts.
    private func comets(_ t: Float, _ dt: Float, _ a: AudioFeatures) {
        let (left, right) = (a.left, a.right)
        decay(0.9)
        let colors: [(Float, Float, Float)] = [(0.2, 0.85, 1.0), (1.0, 0.25, 0.75), (1.0, 0.65, 0.15)]
        for k in 0..<3 {
            let p = Float(k) * 2.1
            let x = 480 + 440 * sin(t * 0.8 + p)
            let y = 136 + 96 * sin(t * 1.55 + p * 1.3) * cos(t * 0.37 + p)
            let level = x < 480 ? left : right
            let r = 6 + 15 * level + 6 * a.beat
            let previous = k < comets.count ? comets[k] : (x: x, y: y)
            // Sub-steps keep fast trails continuous.
            for s in 1...4 {
                let f = Float(s) / 4
                splat(previous.x + (x - previous.x) * f, previous.y + (y - previous.y) * f, r, colors[k], 0.55)
            }
            splat(x, y, r * 0.45, (1, 1, 1), 0.9)
            if k < comets.count { comets[k] = (x, y) } else { comets.append((x, y)) }
            let emit = Int(level * level * 5 + (a.beat > 0.8 ? 14 : 0))
            for _ in 0..<emit {
                let a = rng.unit() * 2 * .pi, v = 40 + rng.unit() * 160
                sparks.append(Spark(x: x, y: y, vx: cos(a) * v, vy: sin(a) * v, life: 1, color: colors[k]))
            }
        }
        sparks = sparks.compactMap { s in
            var s = s
            s.x += s.vx * dt
            s.y += s.vy * dt
            s.vy += 140 * dt
            s.life -= dt * 1.4
            guard s.life > 0, s.x >= 0, s.x < Float(W), s.y >= 0, s.y < Float(H) else { return nil }
            splat(s.x, s.y, 1.6, s.color, s.life * 0.9)
            return s
        }
    }

    /// Plasma whose centre drifts from screen to screen; louder is brighter.
    private func plasma(_ t: Float, _ a: AudioFeatures, _ fade: Float) {
        let level = a.energy
        let cx = 480 + 400 * sin(t * 0.42), cy = 136 + 70 * sin(t * 0.73)
        let k: Float = 4096 / (2 * .pi)
        let columns = (0..<W).map { sin4k((Float($0) * 0.011 - t * 1.4) * k) }
        let shift = Int(t * 28)
        let gain = (0.4 + 0.7 * level + 0.3 * a.beat) * fade
        do {
            for y in 0..<H {
                let row = sin4k((Float(y) * 0.043 + t * 0.9) * k)
                let dy = Float(y) - cy
                for x in 0..<W {
                    let dx = Float(x) - cx
                    let d = (dx * dx + dy * dy).squareRoot()
                    let ripple = sin4k((d * 0.034 - t * 3.2) * k)
                    let diagonal = sin4k(((Float(x) * 0.006 + Float(y) * 0.017) + t * 0.6) * k)
                    let v = (columns[x] + row + ripple + diagonal) * 0.25
                    let (r, g, b) = palette[(Int((v * 0.5 + 0.5) * 255) + shift) & 255]
                    let glow = gain * (0.75 + 0.25 * ripple)
                    put(x, y, r * glow, g * glow, b * glow)
                }
            }
        }
    }

    /// Oscilloscope ribbons; a swell travels left and right, sized by each side's level.
    private func waves(_ t: Float, _ a: AudioFeatures) {
        let (left, right) = (a.left, a.right)
        decay(0.6)
        let wave = a.wave
        let swell = 480 + 420 * sin(t * 0.7)
        for k in 0..<5 {
            let kf = Float(k)
            let freq = 0.012 + kf * 0.0045, speed = 1.6 + kf * 0.45
            var previous: Float?
            for x in 0..<W {
                let xf = Float(x)
                let side = left + (right - left) * smoothstep(xf / Float(W))
                let envelope = 0.22 + exp(-((xf - swell) / 170) * ((xf - swell) / 170))
                let amp = (12 + 84 * side) * envelope * (1 - kf * 0.12) + 14 * a.beat
                let y: Float
                if wave.isEmpty {
                    y = 136 + amp * sin(xf * freq - t * speed + kf * 1.3) * cos(xf * 0.004 - t * 0.5 + kf)
                } else {
                    // The waveform itself, each ribbon a little later than the last.
                    let i = x * (wave.count - 4 * 37 - 1) / W + k * 37
                    y = 136 + amp * 1.25 * wave[i] * (1 + 0.15 * sin(xf * freq - t * speed + kf))
                }
                let hue = (xf / Float(W) * 0.6 + kf * 0.13 + t * 0.05).truncatingRemainder(dividingBy: 1)
                let c = palette[Int(hue * 255) & 255]
                let lo = min(y, previous ?? y), hi = max(y, previous ?? y)
                let y0 = max(0, Int(lo) - 4), y1 = min(H - 1, Int(hi) + 4)
                if y0 <= y1 {
                    for yy in y0...y1 {
                        let yf = Float(yy)
                        let d = yf < lo ? lo - yf : yf > hi ? yf - hi : 0
                        let w = 0.75 / (1 + d * d * 0.9)
                        add(x, yy, (c.0 + 0.25) * w, (c.1 + 0.2) * w, (c.2 + 0.25) * w)
                    }
                }
                previous = y
            }
        }
    }

    /// Flying through stars; the vanishing point roams across both screens.
    private func warp(_ t: Float, _ dt: Float, _ a: AudioFeatures) {
        decay(0.62)
        let cx = 480 + 330 * sin(t * 0.33), cy = 136 + 46 * sin(t * 0.51)
        let speed = 0.18 + 1.3 * a.bass + 1.2 * a.beat
        for i in stars.indices {
            var s = stars[i]
            let (px, py) = (cx + s.x / s.z * 260, cy + s.y / s.z * 260)
            s.z -= speed * dt
            if s.z <= 0.03 {
                stars[i] = newStar(z: 1)
                continue
            }
            let (x, y) = (cx + s.x / s.z * 260, cy + s.y / s.z * 260)
            if x < -50 || x > Float(W) + 50 || y < -50 || y > Float(H) + 50 {
                stars[i] = newStar(z: 1)
                continue
            }
            let b = min(1.4, (1 - s.z) * 1.6)
            let c: (Float, Float, Float) = s.warm ? (1, 0.6, 0.3) : (0.6, 0.8, 1)
            streak(px, py, x, y, (c.0 * b, c.1 * b, c.2 * b))
            stars[i] = s
        }
    }

    /// A spectrogram that pours out of the seam: the left screen flows left,
    /// the right one right. Bass in the middle row, treble at the top and bottom.
    private func spectrum(_ a: AudioFeatures) {
        let shift = 3, half = W / 2
        decay(0.992)
        acc.withUnsafeMutableBufferPointer { p in
            let base = p.baseAddress!
            for y in 0..<H {
                let row = base + y * W * 3
                // Left half moves left, right half moves right.
                (row).update(from: row + shift * 3, count: (half - shift) * 3)
                (row + (half + shift) * 3).update(from: row + half * 3, count: (half - shift) * 3)
            }
        }
        let bands = a.bands
        let mid = Float(H - 1) / 2
        for y in 0..<H {
            let f = abs(Float(y) - mid) / mid * Float(bands.count - 1)
            let i = min(bands.count - 2, Int(f))
            let v = bands[i] + (bands[i + 1] - bands[i]) * (f - Float(i))
            let e = pow(v, 1.6) * (1.4 + 0.7 * a.beat)
            let c = palette[Int(40 + v * 200) & 255]
            for x in (half - shift)..<(half + shift) {
                let i = (y * W + x) * 3
                acc[i] = c.0 * e
                acc[i + 1] = c.1 * e
                acc[i + 2] = c.2 * e
            }
        }
    }

    private func newStar(z: Float) -> Star {
        Star(x: (rng.unit() - 0.5) * 3.2, y: (rng.unit() - 0.5) * 1.6, z: z, warm: rng.unit() < 0.18)
    }

    // MARK: Drawing

    @inline(__always) private func sin4k(_ a: Float) -> Float { sine[Int(a) & 4095] }

    private func smoothstep(_ x: Float) -> Float {
        let c = max(0, min(1, (x - 0.35) / 0.3))
        return c * c * (3 - 2 * c)
    }

    private func decay(_ f: Float) {
        var f = f
        let n = vDSP_Length(acc.count)
        acc.withUnsafeMutableBufferPointer { p in vDSP_vsmul(p.baseAddress!, 1, &f, p.baseAddress!, 1, n) }
    }

    @inline(__always) private func add(_ x: Int, _ y: Int, _ r: Float, _ g: Float, _ b: Float) {
        let i = (y * W + x) * 3
        acc[i] += r
        acc[i + 1] += g
        acc[i + 2] += b
    }

    /// Writes straight to the output, for effects without trails.
    @inline(__always) private func put(_ x: Int, _ y: Int, _ r: Float, _ g: Float, _ b: Float) {
        let s = x / Pixels.width
        let i = (y * Pixels.width + x - s * Pixels.width) * 4
        out[s][i] = UInt8(min(255, r * 255))
        out[s][i + 1] = UInt8(min(255, g * 255))
        out[s][i + 2] = UInt8(min(255, b * 255))
    }

    /// A soft round blob of light.
    private func splat(_ cx: Float, _ cy: Float, _ r: Float, _ c: (Float, Float, Float), _ intensity: Float) {
        let reach = r * 2.4
        let x0 = max(0, Int(cx - reach)), x1 = min(W - 1, Int(cx + reach))
        let y0 = max(0, Int(cy - reach)), y1 = min(H - 1, Int(cy + reach))
        guard x0 <= x1, y0 <= y1 else { return }
        let inv = 1 / (r * r)
        for y in y0...y1 {
            let dy = Float(y) - cy
            for x in x0...x1 {
                let dx = Float(x) - cx
                let d = (dx * dx + dy * dy) * inv
                guard d < 5.8 else { continue }
                let w = intensity / (1 + d * d * 2)
                add(x, y, c.0 * w, c.1 * w, c.2 * w)
            }
        }
    }

    /// A line of light from (x0, y0) to (x1, y1), brighter at its head.
    private func streak(_ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float, _ c: (Float, Float, Float)) {
        let steps = Int(max(abs(x1 - x0), abs(y1 - y0))) + 1
        for s in 0...steps {
            let f = Float(s) / Float(steps)
            let x = Int(x0 + (x1 - x0) * f), y = Int(y0 + (y1 - y0) * f)
            guard x >= 0, x < W, y >= 0, y < H else { continue }
            let w = 0.25 + 0.75 * f
            add(x, y, c.0 * w, c.1 * w, c.2 * w)
        }
    }

    /// Light to pixels, rolling off softly instead of clipping.
    private func tonemap(_ fade: Float) {
        let half = Pixels.width
        acc.withUnsafeBufferPointer { a in
            for s in 0..<2 {
                out[s].withUnsafeMutableBufferPointer { o in
                    for y in 0..<H {
                        var i = (y * W + s * half) * 3
                        var j = y * half * 4
                        for _ in 0..<half {
                            for c in 0..<3 {
                                let v = a[i + c] * fade
                                o[j + c] = UInt8(min(255, v * 400 / (1 + v)))
                            }
                            i += 3
                            j += 4
                        }
                    }
                }
            }
        }
    }
}

/// A small fast generator, seeded so a run looks the same each time.
struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Float { Float(next() >> 40) / Float(1 << 24) }
}
