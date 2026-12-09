import CoreGraphics
import Foundation

extension Canvas {
    // MARK: Radio parts

    /// A round indicator lamp: lit with a glow, or dark glass.
    func lamp(_ x: Double, _ y: Double, on: Bool, _ c: RGB) {
        let r = CGRect(x: x - 5, y: y - 5, width: 10, height: 10)
        ctx.saveGState()
        if on { ctx.setShadow(offset: .zero, blur: 9, color: Self.color(c, 1)) }
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [Self.color(on ? Self.shade(c, 0.6) : RGB(70, 66, 60)),
                                    Self.color(on ? c : RGB(24, 22, 20))] as CFArray, locations: [0, 1])!
        ctx.addEllipse(in: r)
        ctx.clip()
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: x - 1.5, y: y - 1.5), startRadius: 0,
                               endCenter: CGPoint(x: x, y: y), endRadius: 5, options: [])
        ctx.restoreGState()
        ctx.setStrokeColor(Self.color(RGB(90, 86, 80)))
        ctx.setLineWidth(1)
        ctx.strokeEllipse(in: r.insetBy(dx: -0.5, dy: -0.5))
    }

    /// A small recessed window with an amber readout.
    func window(_ r: CGRect, label: String, value: String, lit: Bool) {
        gradientBox(r, top: RGB(8, 7, 6), bottom: RGB(20, 18, 15), border: RGB(78, 74, 66), radius: 3, highlight: false)
        let amber = RGB(255, 172, 60)
        text(label, r.minX + 7, r.minY + 6, 8, theme.muted, weight: .semibold)
        ctx.saveGState()
        if lit { ctx.setShadow(offset: .zero, blur: 6, color: Self.color(amber, 0.8)) }
        text(value, r.maxX - 8, r.minY + 16, fit(value, 22, r.width - 16), lit ? amber : Self.shade(amber, -0.6), .right, weight: .bold)
        ctx.restoreGState()
    }

    /// A chrome piano key seen from above: top face, a darker front lip,
    /// and a round coloured cap. Pressed keys sit lower and the cap glows.
    func pianoKey(_ r: CGRect, _ pad: Page.Pad, pressed: Bool) {
        let drop = pressed ? 3.0 : 0
        let lip = pressed ? 4.0 : 8.0
        let top = CGRect(x: r.minX, y: r.minY + drop, width: r.width, height: r.height - lip - drop)
        let front = CGRect(x: r.minX + 1, y: top.maxY - 2, width: r.width - 2, height: lip + 2)
        // Front lip, then the top face over it.
        gradientBox(front, top: RGB(120, 120, 118), bottom: RGB(52, 52, 50), border: nil, radius: 3, highlight: false)
        gradientBox(top, top: pressed ? RGB(196, 196, 192) : RGB(238, 238, 234),
                    bottom: pressed ? RGB(120, 120, 116) : RGB(150, 150, 146),
                    border: RGB(84, 84, 80), radius: 3, highlight: true)
        // Brushed streaks across the chrome.
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: top.insetBy(dx: 1, dy: 1), cornerWidth: 2, cornerHeight: 2, transform: nil))
        ctx.clip()
        for k in stride(from: 0.0, to: top.height, by: 3) {
            ctx.setFillColor(CGColor(gray: 1, alpha: k.truncatingRemainder(dividingBy: 6) == 0 ? 0.10 : 0.0))
            ctx.fill(CGRect(x: top.minX, y: top.minY + k, width: top.width, height: 1))
        }
        ctx.restoreGState()
        // The cap.
        let empty = !pad.on && pad.color == Palette.panel
        let cap = CGRect(x: top.midX - 8, y: top.midY - 8, width: 16, height: 16)
        ctx.saveGState()
        if pad.on { ctx.setShadow(offset: .zero, blur: 10, color: Self.color(pad.color, 1)) }
        let base = empty ? RGB(96, 96, 92) : pad.on ? pad.color : Self.shade(pad.color, -0.5)
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [Self.color(Self.shade(base, 0.45)), Self.color(base), Self.color(Self.shade(base, -0.35))] as CFArray,
                           locations: [0, 0.55, 1])!
        ctx.addEllipse(in: cap)
        ctx.clip()
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: cap.midX - 2.5, y: cap.midY - 3), startRadius: 0,
                               endCenter: CGPoint(x: cap.midX, y: cap.midY), endRadius: 8, options: [])
        ctx.restoreGState()
        ctx.setStrokeColor(Self.color(RGB(70, 70, 66)))
        ctx.setLineWidth(1)
        ctx.strokeEllipse(in: cap.insetBy(dx: -0.5, dy: -0.5))
    }
}
