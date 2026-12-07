import AppKit
import CoreGraphics
import CoreText
import Foundation

/// An RGBA8 image the size of one S5 screen.
public struct Pixels: Equatable, Sendable {
    public static let width = S5Layout.screenWidth
    public static let height = S5Layout.screenHeight
    public var rgba: [UInt8]

    public init(rgba: [UInt8]) { self.rgba = rgba }

    public static func filled(_ c: RGB) -> Pixels {
        var px = [UInt8](repeating: 255, count: width * height * 4)
        for i in stride(from: 0, to: px.count, by: 4) { (px[i], px[i + 1], px[i + 2]) = (c.r, c.g, c.b) }
        return Pixels(rgba: px)
    }
}

/// Draws a deck page with CoreGraphics, top-left origin.
public enum PageRenderer {
    public static func render(_ p: Page, theme: Theme = .classic) -> Pixels {
        let w = Pixels.width, h = Pixels.height
        var px = Backgrounds.shared.pixels(for: theme)
        px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
            draw(p, Canvas(ctx: ctx, theme: theme))
        }
        return Pixels(rgba: px)
    }

    private static func draw(_ p: Page, _ c: Canvas) {
        if c.theme.layout == .orbit { return drawOrbit(p, c) }
        let t = c.theme
        let W = Pixels.width

        // Header: deck letter, transport state, sync tags, key.
        c.box(0, 0, 64, 64, Palette.deck(p.deck), radius: t.radius > 0 ? t.radius : 0, solid: true)
        c.text(["A", "B", "C", "D"][p.deck - 1], 32, 8, 56, Palette.background, .center, weight: .bold, shadow: false)
        let state: (String, RGB) = p.loaded == false ? ("NO TRACK", t.muted)
            : p.playing ? ("PLAYING", t.positive) : ("PAUSED", t.text)
        c.text(state.0, 78, 10, 26, state.1, weight: .semibold)
        var tags: [(String, RGB)] = []
        if p.master { tags.append(("MASTER", t.warning)) } else if p.synced { tags.append(("SYNC", t.positive)) }
        if p.shift { tags.append(("SHIFT", t.warning)) }
        var x = 78.0
        for (tag, color) in tags {
            c.text(tag, x, 42, 16, color)
            x += c.width(tag, 16) + 14
        }
        c.text(p.key ?? "--", 470, 8, 44, t.text, .right, weight: .semibold)
        c.text("KEY", 470, 52, 11, t.muted, .right)

        // Level meter.
        c.meter(0, 68, W, 6, level: p.meter)

        // Tiles: tempo, loop, jump.
        let tiles: [(String, String, RGB, Bool)] = [
            (p.tempo.map { "TEMPO  ±\($0.range)%" } ?? "TEMPO",
             p.tempo.map { String(format: "%+.1f%%", $0.percent) } ?? "--", t.text, false),
            ("LOOP", p.loopSize ?? "--", t.positive, p.looping),
            ("JUMP", p.jump ?? "--", t.text, false),
        ]
        for (k, (label, value, color, active)) in tiles.enumerated() {
            let x = 4 + k * 159
            c.panel(x, 82, 154, 74, active: active)
            c.text(label, Double(x) + 10, 90, 13, t.muted)
            c.text(value, Double(x) + 77, 112, c.fit(value, 40, 136), color, .center, weight: .semibold)
        }

        // Pads: two rows of four, as on the hardware.
        c.text(modeName(p.mode), 6, 162, 13, t.muted)
        drawPads(p, c)
    }

    static func modeName(_ m: PadMode) -> String {
        switch m {
        case .hotcue: "HOTCUE"
        case .sections: "SECTIONS"
        case .loop: "LOOP"
        case .stems: "STEMS"
        case .sampler: "SAMPLER"
        }
    }

    /// Two rows of four, as on the hardware.
    private static func drawPads(_ p: Page, _ c: Canvas) {
        for (k, pad) in p.pads.enumerated() {
            c.pad(4 + (k % 4) * 119, 180 + (k / 4) * 46, 114, 42, pad)
        }
    }

    // MARK: Orbit

    /// The deck as a platter: progress runs round its rim, the level fills an
    /// arc of ticks inside it. Tempo sits on a pitch-fader scale beside it.
    private static func drawOrbit(_ p: Page, _ c: Canvas) {
        let t = c.theme
        let cx = 88.0, cy = 88.0
        let red = RGB(240, 60, 50)

        // Platter: a dark disc with faint grooves.
        c.disc(cx, cy, 70, inner: t.panel.top, outer: t.panel.bottom, border: t.panelBorder)
        for r in stride(from: 34.0, through: 62, by: 7) {
            c.ring(cx, cy, r, width: 1, from: 0, to: 1, RGB(255, 255, 255), alpha: 0.05)
        }

        // Rim: how far the track has played, from the top, clockwise.
        let progress = p.progress ?? 0
        c.ring(cx, cy, 78, width: 6, from: 0, to: 1, Canvas.shade(t.positive, -0.82))
        if progress > 0.002 {
            c.ring(cx, cy, 78, width: 6, from: 0, to: progress, t.positive, glow: true)
            c.dot(cx, cy, 78, at: progress, radius: 4.5, t.text)
        }

        // Level: 32 ticks over the lower three quarters, low left to high right.
        let ticks = 32
        let lit = (Int(p.meter) * ticks + 63) / 127
        for k in 0..<ticks {
            let f = Double(k) / Double(ticks - 1)
            let at = 0.625 + f * 0.75  // 225° round to 495°
            let color = f > 0.9 ? red : f > 0.72 ? RGB(255, 210, 90) : t.positive
            c.tick(cx, cy, from: 56, to: 64, at: at, width: 3,
                   k < lit ? color : Canvas.shade(color, -0.84), glow: k < lit && f > 0.72)
        }

        // Centre: deck letter and pad mode.
        c.text(["A", "B", "C", "D"][p.deck - 1], cx, cy - 30, 50, Palette.deck(p.deck), .center, weight: .bold)
        c.text(modeName(p.mode), cx, cy + 28, 10, t.muted, .center, weight: .semibold)

        // Right column.
        let x0 = 186.0, x1 = 474.0
        let state: (String, RGB) = p.loaded == false ? ("NO TRACK", t.muted)
            : p.playing ? ("PLAYING", t.positive) : ("PAUSED", t.text)
        c.text(state.0, x0, 10, 22, state.1, weight: .bold)
        var tags: [(String, RGB)] = []
        if p.master { tags.append(("MASTER", t.warning)) } else if p.synced { tags.append(("SYNC", t.positive)) }
        if p.shift { tags.append(("SHIFT", RGB(255, 210, 90))) }
        var x = x0
        for (tag, color) in tags { x += c.pill(tag, x, 40, color) + 6 }
        c.text(p.key ?? "--", x1, 6, 40, t.text, .right, weight: .semibold)
        c.text("KEY", x1, 50, 10, t.muted, .right, weight: .semibold)

        // Tempo on a pitch-fader scale, centre is 0%.
        let scaleY = 112.0
        c.text("TEMPO", x0, 72, 11, t.muted, weight: .semibold)
        if let tempo = p.tempo {
            c.text("±\(tempo.range)%", x0 + c.width("TEMPO", 11, weight: .semibold) + 8, 72, 11, t.muted)
        }
        let value = p.tempo.map { String(format: "%+.1f%%", $0.percent) } ?? "--"
        c.text(value, x1, 66, 24, t.text, .right, weight: .semibold)
        c.line(x0, scaleY, x1, scaleY, Canvas.shade(t.muted, -0.45), width: 2)
        for k in 0...16 {
            let tx = x0 + (x1 - x0) * Double(k) / 16
            let h = k == 8 ? 9.0 : k % 4 == 0 ? 6 : 3
            c.line(tx, scaleY - h, tx, scaleY + h, k == 8 ? t.text : Canvas.shade(t.muted, -0.3), width: k == 8 ? 2 : 1)
        }
        if let tempo = p.tempo {
            let f = max(-1, min(1, tempo.percent / Double(tempo.range)))
            let mx = (x0 + x1) / 2 + f * (x1 - x0) / 2
            c.marker(mx, scaleY, t.positive)
        }

        // Loop and jump as two chips.
        let chipW = (x1 - x0 - 8) / 2
        for (k, (label, v, active)) in [("LOOP", p.loopSize, p.looping), ("JUMP", p.jump, false)].enumerated() {
            let left = x0 + Double(k) * (chipW + 8)
            c.panel(Int(left), 128, Int(chipW), 40, active: active)
            c.text(label, left + 12, 143, 11, active ? t.text : t.muted, weight: .semibold)
            c.text(v ?? "--", left + chipW - 12, 136, 22, active ? t.text : t.positive, .right, weight: .semibold)
        }

        drawPads(p, c)
    }
}

/// Backgrounds are slow to generate, so each theme's is made once.
final class Backgrounds: @unchecked Sendable {
    static let shared = Backgrounds()
    private let lock = NSLock()
    private var cache: [String: [UInt8]] = [:]

    func pixels(for theme: Theme) -> [UInt8] {
        if let px = lock.withLock({ cache[theme.id] }) { return px }
        let px = theme.backgroundPixels(width: Pixels.width, height: Pixels.height)
        lock.withLock { cache[theme.id] = px }
        return px
    }
}

private struct Canvas {
    let ctx: CGContext
    let theme: Theme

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
            gradientBox(r, top: pad.on ? c : off, bottom: pad.on ? c : off, border: nil, radius: theme.radius, highlight: false)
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
        text(pad.label, Double(x) + Double(w) / 2, Double(y) + 12, fit(pad.label, 18, Double(w) - 10),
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

    // MARK: Text

    enum Weight { case regular, medium, semibold, bold }

    private func font(_ size: Double, _ weight: Weight) -> CTFont {
        let w: NSFont.Weight = switch weight {
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        }
        let base = NSFont.systemFont(ofSize: size, weight: w)
        let design: NSFontDescriptor.SystemDesign? = switch theme.font {
        case .standard: nil
        case .rounded: .rounded
        case .monospaced: .monospaced
        }
        if let design, let d = base.fontDescriptor.withDesign(design), let f = NSFont(descriptor: d, size: size) {
            return f as CTFont
        }
        return base as CTFont
    }

    private func line(_ s: String, _ size: Double, _ color: RGB, _ weight: Weight) -> CTLine {
        let attrs = [kCTFontAttributeName: font(size, weight), kCTForegroundColorAttributeName: Self.color(color)] as CFDictionary
        return CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, s as CFString, attrs)!)
    }

    func width(_ s: String, _ size: Double, weight: Weight = .medium) -> Double {
        CTLineGetTypographicBounds(line(s, size, theme.text, weight), nil, nil, nil)
    }

    /// Largest size up to `max` at which `s` fits in `width`.
    func fit(_ s: String, _ max: Double, _ width: Double) -> Double {
        let w = self.width(s, max)
        return w <= width ? max : Swift.max(8, max * width / w)
    }

    /// Draws `s` with its cap-height box starting at `top`.
    func text(_ s: String, _ x: Double, _ top: Double, _ size: Double, _ color: RGB, _ align: Align = .left,
              weight: Weight = .medium, shadow: Bool = true) {
        let l = line(s, size, color, weight)
        let w = CTLineGetTypographicBounds(l, nil, nil, nil)
        let left = switch align {
        case .left: x
        case .center: x - w / 2
        case .right: x - w
        }
        ctx.saveGState()
        if shadow, theme.textShadow {
            // Shadow offsets ignore the flip: negative y is down on screen.
            ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 2, color: CGColor(gray: 0, alpha: 0.8))
        }
        // The context is flipped to a top-left origin; flip glyphs back upright.
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = CGPoint(x: left, y: top + size * 0.72)
        CTLineDraw(l, ctx)
        ctx.restoreGState()
    }
}
