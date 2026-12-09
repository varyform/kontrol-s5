import Accelerate
import Foundation

/// Drawing into the visualizer's float buffer and toning it down to pixels.
extension Visualizer {
    @inline(__always) func sin4k(_ a: Float) -> Float { sine[Int(a) & 4095] }

    func smoothstep(_ x: Float) -> Float {
        let c = max(0, min(1, (x - 0.35) / 0.3))
        return c * c * (3 - 2 * c)
    }

    func decay(_ f: Float) {
        var f = f
        let n = vDSP_Length(acc.count)
        acc.withUnsafeMutableBufferPointer { p in vDSP_vsmul(p.baseAddress!, 1, &f, p.baseAddress!, 1, n) }
    }

    @inline(__always) func add(_ x: Int, _ y: Int, _ r: Float, _ g: Float, _ b: Float) {
        let i = (y * W + x) * 3
        acc[i] += r
        acc[i + 1] += g
        acc[i + 2] += b
    }

    /// Writes straight to the output, for effects without trails.
    @inline(__always) func put(_ x: Int, _ y: Int, _ r: Float, _ g: Float, _ b: Float) {
        let s = x / Pixels.width
        let i = (y * Pixels.width + x - s * Pixels.width) * 4
        out[s][i] = UInt8(min(255, r * 255))
        out[s][i + 1] = UInt8(min(255, g * 255))
        out[s][i + 2] = UInt8(min(255, b * 255))
    }

    /// A soft round blob of light.
    func splat(_ cx: Float, _ cy: Float, _ r: Float, _ c: (Float, Float, Float), _ intensity: Float) {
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
    func streak(_ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float, _ c: (Float, Float, Float)) {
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
    func tonemap(_ fade: Float) {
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
