import CoreGraphics
import Foundation

/// Mystify across both screens, on black: shapes whose corners bounce off the
/// edges, each trailed by echoes of where it was, slowly changing colour.
/// Ported from the pipes screensavers (src/savers/mystify), both its modes.
public final class Screensaver {
    struct Mode {
        let name: String
        /// Shapes (lo...hi), corners per shape, echoes per shape, steps between echoes.
        let polys: ClosedRange<Int>, verts: Int, trail: Int, gap: Int
        /// Corners are a closed chain of cubic Béziers, three per curve, rather than a polygon.
        let curve: Bool
    }

    static let modes = [
        Mode(name: "Mystify", polys: 2...2, verts: 4, trail: 7, gap: 5, curve: false),
        Mode(name: "Beziers", polys: 1...2, verts: 6, trail: 12, gap: 3, curve: true),
    ]
    public static var modeNames: [String] { modes.map(\.name) }
    /// Fixed simulation step, so echoes stay evenly spaced at any frame rate.
    static let step = 1.0 / 60
    static let hueRate = 0.035
    static let width = Pixels.width * 2, height = Pixels.height

    private struct Corner { var x, y, vx, vy: Double }
    private struct Shape {
        var hue: Double
        var corners: [Corner]
        /// Newest first: corner positions and colour per step.
        var history: [(points: [CGPoint], hue: Double)] = []
    }

    let mode: Mode
    private var shapes: [Shape] = []
    private var rng: SplitMix
    private var lastTime: Double?
    private var pending = 0.0

    public var modeName: String { mode.name }

    public init(seed: UInt64 = .random(in: 0...UInt64.max), mode: Int? = nil) {
        rng = SplitMix(seed: seed)
        let m = mode ?? Int(rng.next() % UInt64(Self.modes.count))
        self.mode = Self.modes[m % Self.modes.count]
        let count = self.mode.polys.lowerBound + Int(rng.next() % UInt64(self.mode.polys.count))
        shapes = (0..<count).map { i in
            Shape(hue: Double(i) / Double(count) + rand(0, 0.25),
                  corners: (0..<self.mode.verts).map { _ in
                      Corner(x: rand(0, Double(Self.width)), y: rand(0, Double(Self.height)), vx: speed(), vy: speed())
                  })
        }
    }

    private func rand(_ a: Double, _ b: Double) -> Double { a + Double(rng.unit()) * (b - a) }
    private func speed() -> Double { rand(1.5, 3.5) * (rng.next() & 1 == 0 ? -1 : 1) }

    private func advance() {
        let w = Double(Self.width), h = Double(Self.height)
        let keep = (mode.trail - 1) * mode.gap + 1
        for s in shapes.indices {
            for c in shapes[s].corners.indices {
                var v = shapes[s].corners[c]
                v.x += v.vx
                v.y += v.vy
                if v.x < 0 { v.x = -v.x; v.vx = rand(1.5, 3.5) }
                if v.x > w { v.x = 2 * w - v.x; v.vx = -rand(1.5, 3.5) }
                if v.y < 0 { v.y = -v.y; v.vy = rand(1.5, 3.5) }
                if v.y > h { v.y = 2 * h - v.y; v.vy = -rand(1.5, 3.5) }
                shapes[s].corners[c] = v
            }
            shapes[s].hue = (shapes[s].hue + Self.hueRate * Self.step).truncatingRemainder(dividingBy: 1)
            shapes[s].history.insert((shapes[s].corners.map { CGPoint(x: $0.x, y: $0.y) }, shapes[s].hue), at: 0)
            if shapes[s].history.count > keep { shapes[s].history.removeLast() }
        }
    }

    /// A fully saturated hue, 0...1.
    static func color(_ h: Double) -> (Double, Double, Double) {
        func k(_ n: Double) -> Double {
            let x = (n + h * 6).truncatingRemainder(dividingBy: 6)
            return 1 - max(0, min(1, min(x, 4 - x)))
        }
        return (k(5), k(3), k(1))
    }

    /// The left and right screens at `time` seconds.
    public func frame(time: Double) -> [Pixels] {
        pending += min(0.25, time - (lastTime ?? time - Self.step))
        lastTime = time
        while pending >= Self.step {
            advance()
            pending -= Self.step
        }

        let w = Self.width, h = Self.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.setFillColor(CGColor(gray: 0, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
            ctx.setLineJoin(.round)
            ctx.setLineCap(.round)
            // Lighten keeps crossings as bright as one line, like the original's MAX blending.
            ctx.setBlendMode(.lighten)
            for shape in shapes {
                for e in stride(from: mode.trail - 1, through: 0, by: -1) {
                    guard e * mode.gap < shape.history.count else { continue }
                    let echo = shape.history[e * mode.gap]
                    let (r, g, b) = Self.color(echo.hue)
                    let path = outline(echo.points)
                    // Glow, then the core.
                    for (width, alpha) in [(7.0, 0.12), (3.5, 0.25), (1.5, 1.0)] {
                        ctx.setStrokeColor(CGColor(srgbRed: r * alpha, green: g * alpha, blue: b * alpha, alpha: 1))
                        ctx.setLineWidth(width)
                        ctx.addPath(path)
                        ctx.strokePath()
                    }
                }
            }
        }
        // Split into the two screens.
        let row = Pixels.width * 4
        return (0..<2).map { s in
            var out = [UInt8](repeating: 255, count: Pixels.width * Pixels.height * 4)
            for y in 0..<h {
                out.withUnsafeMutableBytes { o in
                    px.withUnsafeBytes { p in
                        o.baseAddress!.advanced(by: y * row).copyMemory(from: p.baseAddress!.advanced(by: (y * w + s * Pixels.width) * 4),
                                                                        byteCount: row)
                    }
                }
            }
            return Pixels(rgba: out)
        }
    }

    private func outline(_ pts: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.move(to: pts[0])
        if mode.curve {
            for j in stride(from: 0, to: pts.count, by: 3) {
                path.addCurve(to: pts[(j + 3) % pts.count], control1: pts[j + 1], control2: pts[j + 2])
            }
        } else {
            for p in pts.dropFirst() { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}

/// When to show the screensaver: once no deck has played and the S5 hasn't
/// been touched for `after` seconds.
public struct Idle: Sendable {
    public var after: Double
    private var lastActive: Double?

    public init(after: Double) { self.after = after }

    /// Any control on the S5 was used.
    public mutating func touched(now: Double) { lastActive = now }

    /// Whether the screensaver should show now.
    public mutating func update(now: Double, playing: Bool) -> Bool {
        if playing || lastActive == nil { lastActive = now }
        return now - lastActive! >= after
    }
}
