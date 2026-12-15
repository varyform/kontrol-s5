import CoreGraphics
import Foundation

extension Canvas {
    // MARK: Round things (angles are turns: 0 is the top, clockwise)

    private static func angle(_ turns: Double) -> CGFloat { CGFloat((turns - 0.25) * 2 * .pi) }

    func disc(_ cx: Double, _ cy: Double, _ r: Double, inner: RGB, outer: RGB, border: RGB?) {
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r))
        ctx.clip()
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [Self.color(Self.shade(inner, 0.06)), Self.color(outer)] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: cx - r * 0.3, y: cy - r * 0.35), startRadius: 0,
                               endCenter: CGPoint(x: cx, y: cy), endRadius: r, options: [])
        ctx.restoreGState()
        if let border {
            ctx.setStrokeColor(Self.color(border))
            ctx.setLineWidth(1)
            ctx.strokeEllipse(in: CGRect(x: cx - r + 0.5, y: cy - r + 0.5, width: 2 * r - 1, height: 2 * r - 1))
        }
    }

    func ring(_ cx: Double, _ cy: Double, _ r: Double, width: Double, from: Double, to: Double, _ c: RGB,
              alpha: Double = 1, glow: Bool = false) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        if glow { ctx.setShadow(offset: .zero, blur: 8, color: Self.color(c, 0.9)) }
        ctx.setStrokeColor(Self.color(c, alpha))
        ctx.setLineWidth(width)
        ctx.setLineCap(to - from < 1 ? .round : .butt)
        ctx.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: Self.angle(from), endAngle: Self.angle(to),
                   clockwise: false)
        ctx.strokePath()
    }

    func dot(_ cx: Double, _ cy: Double, _ r: Double, at turns: Double, radius: Double, _ c: RGB) {
        let a = Double(Self.angle(turns))
        let x = cx + cos(a) * r, y = cy + sin(a) * r
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 6, color: Self.color(c, 0.8))
        ctx.setFillColor(Self.color(c))
        ctx.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
        ctx.restoreGState()
    }

    func tick(_ cx: Double, _ cy: Double, from r0: Double, to r1: Double, at turns: Double, width: Double, _ c: RGB,
              glow: Bool = false) {
        let a = Double(Self.angle(turns))
        ctx.saveGState()
        if glow { ctx.setShadow(offset: .zero, blur: 5, color: Self.color(c, 0.9)) }
        ctx.setStrokeColor(Self.color(c))
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: cx + cos(a) * r0, y: cy + sin(a) * r0))
        ctx.addLine(to: CGPoint(x: cx + cos(a) * r1, y: cy + sin(a) * r1))
        ctx.strokePath()
        ctx.restoreGState()
    }

    func line(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ c: RGB, width: Double) {
        ctx.setStrokeColor(Self.color(c))
        ctx.setLineWidth(width)
        ctx.setLineCap(.butt)
        ctx.move(to: CGPoint(x: x0, y: y0))
        ctx.addLine(to: CGPoint(x: x1, y: y1))
        ctx.strokePath()
    }

    /// A fader cap on a scale: a rounded bar with a glow.
    func marker(_ x: Double, _ y: Double, _ c: RGB) {
        let r = CGRect(x: x - 5, y: y - 13, width: 10, height: 26)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 8, color: Self.color(c, 0.9))
        gradientBox(r, top: Self.shade(c, 0.25), bottom: Self.shade(c, -0.2), border: nil, radius: 3, highlight: false)
        ctx.restoreGState()
        ctx.setFillColor(Self.color(Self.shade(c, 0.6)))
        ctx.fill(CGRect(x: x - 4, y: y - 0.5, width: 8, height: 1))
    }

    /// An outlined tag; returns its width.
    func pill(_ s: String, _ x: Double, _ y: Double, _ c: RGB) -> Double {
        let w = width(s, 11, weight: .bold) + 14
        let r = CGRect(x: x, y: y, width: w, height: 18)
        gradientBox(r, top: Self.shade(c, -0.7), bottom: Self.shade(c, -0.8), border: c, radius: 9, highlight: false)
        text(s, x + w / 2, y + 4, 11, c, .center, weight: .bold, shadow: false)
        return w
    }

    /// A picture in `r`, upright in the flipped context, its corners rounded.
    func image(_ image: CGImage, _ r: CGRect, radius: Double) {
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.clip()
        ctx.translateBy(x: r.minX, y: r.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(origin: .zero, size: r.size))
        ctx.restoreGState()
    }
}
