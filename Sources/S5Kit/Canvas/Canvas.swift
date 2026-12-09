import CoreGraphics
import Foundation

struct Canvas {
    let ctx: CGContext
    let theme: Theme
    /// Seconds, for animated themes.
    var time = 0.0

    enum Align { case left, center, right }

    static func color(_ c: RGB, _ alpha: Double = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: alpha)
    }

    static func shade(_ c: RGB, _ f: Double) -> RGB {
        f >= 0 ? Theme.mix(c, RGB(255, 255, 255), f) : Theme.mix(c, RGB(0, 0, 0), -f)
    }

    private func path(_ r: CGRect, _ radius: Double) -> CGPath {
        CGPath(roundedRect: r, cornerWidth: min(radius, r.width / 2), cornerHeight: min(radius, r.height / 2), transform: nil)
    }

    /// A rounded rectangle filled top to bottom, with an optional border and a
    /// faint highlight along its top edge.
    func gradientBox(_ r: CGRect, top: RGB, bottom: RGB, border: RGB?, radius: Double, highlight: Bool, alpha: Double = 1) {
        let shape = path(r, radius)
        ctx.saveGState()
        ctx.addPath(shape)
        ctx.clip()
        ctx.setAlpha(alpha)
        if top == bottom {
            ctx.setFillColor(Self.color(top))
            ctx.fill(r)
        } else {
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [Self.color(top), Self.color(bottom)] as CFArray,
                               locations: [0, 1])!
            ctx.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.minX, y: r.maxY), options: [])
        }
        if highlight {
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.10))
            ctx.fill(CGRect(x: r.minX, y: r.minY, width: r.width, height: 1))
        }
        ctx.restoreGState()
        if let border {
            ctx.saveGState()
            ctx.setAlpha(alpha)
            defer { ctx.restoreGState() }
            ctx.addPath(path(r.insetBy(dx: 0.5, dy: 0.5), radius))
            ctx.setStrokeColor(Self.color(border))
            ctx.setLineWidth(1)
            ctx.strokePath()
        }
    }

    func box(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: RGB, radius: Double, solid: Bool) {
        let r = CGRect(x: x, y: y, width: w, height: h)
        if theme.padStyle == .flat {
            gradientBox(r, top: c, bottom: c, border: nil, radius: radius, highlight: false)
        } else {
            gradientBox(r, top: Self.shade(c, 0.15), bottom: Self.shade(c, -0.25), border: nil, radius: radius, highlight: true)
        }
    }

    /// Panels let a little of the background texture through.
    var panelAlpha: Double { theme.texture == .none ? 1 : 0.8 }

    func panel(_ x: Int, _ y: Int, _ w: Int, _ h: Int, active: Bool, dim: Bool = false) {
        let (top, bottom) = active ? theme.activePanel : theme.panel
        gradientBox(CGRect(x: x, y: y, width: w, height: h), top: top, bottom: bottom, border: theme.panelBorder,
                    radius: theme.radius, highlight: theme.panelBorder != nil, alpha: dim ? panelAlpha * 0.6 : panelAlpha)
    }

    func pad(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ pad: Page.Pad) {
        let r = CGRect(x: x, y: y, width: w, height: h)
        let c = pad.color
        let off = RGB(c.r / 5, c.g / 5, c.b / 5)
        let empty = !pad.on && c == Palette.panel
        switch theme.padStyle {
        case _ where empty && theme.padStyle != .flat:
            panel(x, y, w, h, active: false, dim: true)
        case .flat:
            // An empty pad is a blank tile, so a flush grid keeps its shape.
            let fill = empty ? theme.panel.top : pad.on ? c : off
            gradientBox(r, top: fill, bottom: fill, border: nil, radius: theme.radius, highlight: false)
        case .bevel:
            let base = pad.on ? c : off
            gradientBox(r, top: Self.shade(base, pad.on ? 0.22 : 0.06), bottom: Self.shade(base, -0.3),
                        border: Self.shade(base, pad.on ? 0.35 : 0.12), radius: theme.radius, highlight: true)
        case .glow:
            if pad.on {
                ctx.saveGState()
                ctx.setShadow(offset: .zero, blur: 10, color: Self.color(c, 0.9))
                gradientBox(r, top: Self.shade(c, 0.15), bottom: Self.shade(c, -0.2), border: nil, radius: theme.radius, highlight: false)
                ctx.restoreGState()
                gradientBox(r, top: Self.shade(c, 0.15), bottom: Self.shade(c, -0.2), border: Self.shade(c, 0.5),
                            radius: theme.radius, highlight: true)
            } else {
                gradientBox(r, top: Self.shade(off, 0.04), bottom: Self.shade(off, -0.3), border: Self.shade(c, -0.45),
                            radius: theme.radius, highlight: false)
            }
        }
        let bright = Int(c.r) + Int(c.g) + Int(c.b) > 400
        let dark = pad.on && bright
        let label = self.label(pad, 18, Double(w) - 10, weight: .semibold)
        let size = fit(label, 18, Double(w) - 10)
        // Capitals centred on the pad whatever size the label fits at.
        text(label, Double(x) + Double(w) / 2, Double(y) + Double(h) / 2 - size * 0.37, size,
             dark ? Palette.background : theme.text, .center, weight: .semibold, shadow: !dark)
    }

    func meter(_ x: Int, _ y: Int, _ w: Int, _ h: Int, level: UInt8) {
        let red = RGB(240, 40, 40)
        switch theme.meter {
        case .bar:
            gradientBox(CGRect(x: x, y: y, width: w, height: h), top: theme.panel.top, bottom: theme.panel.top,
                        border: nil, radius: 0, highlight: false)
            let lit = Int(level) * w / 127
            let c = level > 115 ? red : theme.positive
            gradientBox(CGRect(x: x, y: y, width: lit, height: h), top: c, bottom: c, border: nil, radius: 0, highlight: false)
        case .segments:
            let count = 40, gap = 2
            let seg = (w - gap * (count - 1)) / count
            let lit = (Int(level) * count + 63) / 127
            for i in 0..<count {
                let f = Double(i) / Double(count - 1)
                let c = f > 0.9 ? red : f > 0.72 ? theme.warning : theme.positive
                let sx = x + i * (seg + gap)
                let r = CGRect(x: sx, y: y, width: seg, height: h)
                if i < lit {
                    gradientBox(r, top: Self.shade(c, 0.2), bottom: Self.shade(c, -0.15), border: nil, radius: 1, highlight: false)
                } else {
                    gradientBox(r, top: Self.shade(c, -0.82), bottom: Self.shade(c, -0.88), border: nil, radius: 1, highlight: false)
                }
            }
        }
    }

    // MARK: FX

    /// FX slots 1-3 as numbered squares: filled when the slot is on, dimmed
    /// while the deck's FX section is off.
    func fxSlots(_ r: CGRect, _ p: Page, on: RGB, radius: Double) {
        let gap = 6.0, w = (r.width - gap * 2) / 3
        for k in 0..<3 {
            let box = CGRect(x: r.minX + Double(k) * (w + gap), y: r.minY, width: w, height: r.height)
            let lit = p.fxSlots[k]
            let fill = lit ? (p.fx ? on : Self.shade(on, -0.55)) : Self.shade(theme.panel.1, 0.15)
            ctx.setFillColor(Self.color(fill))
            ctx.addPath(CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.fillPath()
            if !lit, let border = theme.panelBorder {
                ctx.setStrokeColor(Self.color(border))
                ctx.setLineWidth(1)
                ctx.addPath(CGPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), cornerWidth: radius, cornerHeight: radius, transform: nil))
                ctx.strokePath()
            }
            let ink = lit ? Self.ink(on: fill) : theme.muted
            // Where the S5's knob put the slot's parameter, along the bottom.
            let level = p.fxParameters[k]
            let size = min(18, r.height * (level == nil ? 0.55 : 0.5))
            text("\(k + 1)", box.midX, box.midY - size * (level == nil ? 0.36 : 0.5), size, ink, .center, weight: .bold, shadow: false)
            if let level {
                let track = CGRect(x: box.minX + 4, y: box.maxY - 6, width: box.width - 8, height: 2.5)
                ctx.setFillColor(Self.color(ink, 0.25))
                ctx.fill(track)
                ctx.setFillColor(Self.color(ink, 0.9))
                ctx.fill(CGRect(x: track.minX, y: track.minY, width: track.width * level, height: track.height))
            }
        }
    }

    /// Black or white, whichever reads on `c`.
    static func ink(on c: RGB) -> RGB {
        0.299 * Double(c.r) + 0.587 * Double(c.g) + 0.114 * Double(c.b) > 150 ? RGB(16, 16, 16) : RGB(250, 250, 250)
    }
}
