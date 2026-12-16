import Foundation

extension Visualizer {
    /// Northern lights over both screens: three curtains swaying under a
    /// starry sky, rays rippling along them. Each curtain hangs from a wavy
    /// hem and fades upwards from green to violet; how high it reaches and
    /// how bright it glows follows the bass, mids and treble (or, from
    /// djay's levels alone, the side it's over), and kicks make it flare.
    func aurora(_ t: Float, _ a: AudioFeatures) {
        decay(0.5)
        let k = Float(4096) / (2 * .pi)
        // Stars where the curtains don't reach, twinkling; the same every frame.
        for i in 0..<140 {
            let x = Int(Theme.noise(i, 1, seed: 91) * Double(W)), y = Int(Theme.noise(i, 2, seed: 91) * Double(H) * 0.8)
            let twinkle = 0.22 + 0.16 * sin4k((t * 1.7 + Float(i)) * k)
            add(x, y, twinkle, twinkle, twinkle * 1.2)
        }
        // Each curtain's drive: a part of the spectrum, or the level.
        let bands = a.bands
        func band(_ from: Int, _ to: Int) -> Float? {
            guard bands.count >= to else { return nil }
            return bands[from..<to].reduce(0, +) / Float(to - from)
        }
        let drives = [band(0, 4), band(6, 14), band(14, 24)]
        let tints: [(low: (Float, Float, Float), high: (Float, Float, Float))] = [
            ((0.15, 1.0, 0.45), (0.55, 0.2, 0.95)),
            ((0.1, 0.85, 0.7), (0.25, 0.35, 1.0)),
            ((0.5, 1.0, 0.35), (0.95, 0.25, 0.6)),
        ]
        for c in 0..<3 {
            let cf = Float(c)
            let tint = tints[c]
            for x in 0..<W {
                let xf = Float(x)
                let level = drives[c] ?? (a.left + (a.right - a.left) * smoothstep(xf / Float(W)))
                // The hem, swaying.
                let hem = 200 - cf * 26 + 30 * sin4k((xf * 0.0042 + t * 0.23 + cf * 1.9) * k)
                    + 12 * sin4k((xf * 0.013 - t * 0.41 * (cf + 1)) * k)
                // Rays: folds along the curtain drifting sideways.
                let fold = sin4k((xf * 0.009 + t * 0.17 + cf) * k) * 3
                let ray = 0.5 + 0.3 * sin4k((xf * 0.11 + fold + t * (0.9 + cf * 0.3)) * k)
                    + 0.2 * sin4k((xf * 0.31 - fold * 0.5 + t * 2.1) * k)
                let reach = (40 + 150 * level + 40 * a.beat) * (0.6 + 0.4 * ray)
                let glow = (0.12 + 0.55 * level + 0.35 * a.beat) * ray
                guard glow > 0.01 else { continue }
                let top = max(0, Int(hem - reach)), bottom = min(H - 1, Int(hem + 6))
                guard top <= bottom else { continue }
                for y in top...bottom {
                    let up = (hem - Float(y)) / reach  // 0 at the hem, 1 at the top
                    let w: Float = up < 0 ? glow * exp(up * reach * 0.45) : glow * pow(1 - min(1, up), 1.6)
                    let m = min(1, max(0, up))
                    add(x, y, (tint.low.0 + (tint.high.0 - tint.low.0) * m) * w,
                        (tint.low.1 + (tint.high.1 - tint.low.1) * m) * w,
                        (tint.low.2 + (tint.high.2 - tint.low.2) * m) * w)
                }
            }
        }
    }
}
