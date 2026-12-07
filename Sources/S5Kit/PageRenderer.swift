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
    public static func render(_ p: Page) -> Pixels {
        let w = Pixels.width, h = Pixels.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
            draw(p, Canvas(ctx: ctx))
        }
        return Pixels(rgba: px)
    }

    private static func draw(_ p: Page, _ c: Canvas) {
        let W = Pixels.width
        c.fill(0, 0, W, Pixels.height, Palette.background)

        // Header: deck letter, transport state, sync tags, key.
        c.fill(0, 0, 64, 64, Palette.deck(p.deck))
        c.text(["A", "B", "C", "D"][p.deck - 1], 32, 8, 56, Palette.background, .center, weight: .bold)
        let state: (String, RGB) = p.loaded == false ? ("NO TRACK", Palette.muted)
            : p.playing ? ("PLAYING", Palette.green) : ("PAUSED", Palette.text)
        c.text(state.0, 78, 10, 26, state.1)
        var tags: [(String, RGB)] = []
        if p.master { tags.append(("MASTER", Palette.orange)) } else if p.synced { tags.append(("SYNC", Palette.green)) }
        if p.shift { tags.append(("SHIFT", Palette.orange)) }
        var x = 78.0
        for (t, color) in tags {
            c.text(t, x, 42, 16, color)
            x += c.width(t, 16) + 14
        }
        c.text(p.key ?? "--", 470, 8, 44, Palette.text, .right)
        c.text("KEY", 470, 52, 11, Palette.muted, .right)

        // Level meter.
        c.fill(0, 68, W, 6, Palette.panel)
        c.fill(0, 68, Int(p.meter) * W / 127, 6, p.meter > 115 ? Palette.red : Palette.green)

        // Tiles: tempo, loop, jump.
        let tiles: [(String, String, RGB, Bool)] = [
            (p.tempo.map { "TEMPO  ±\($0.range)%" } ?? "TEMPO",
             p.tempo.map { String(format: "%+.1f%%", $0.percent) } ?? "--", Palette.text, false),
            ("LOOP", p.loopSize ?? "--", Palette.green, p.looping),
            ("JUMP", p.jump ?? "--", Palette.text, false),
        ]
        for (k, (label, value, color, active)) in tiles.enumerated() {
            let x = 4 + k * 159
            c.fill(x, 82, 154, 74, active ? RGB(20, 70, 35) : Palette.panel)
            c.text(label, Double(x) + 10, 90, 13, Palette.muted)
            c.text(value, Double(x) + 77, 112, c.fit(value, 40, 136), color, .center)
        }

        // Pads: two rows of four, as on the hardware.
        let mode = switch p.mode {
        case .hotcue: "HOTCUE"
        case .sections: "SECTIONS"
        case .loop: "LOOP"
        case .stems: "STEMS"
        case .sampler: "SAMPLER"
        }
        c.text(mode, 6, 162, 13, Palette.muted)
        for (k, pad) in p.pads.enumerated() {
            let x = 4 + (k % 4) * 119, y = 180 + (k / 4) * 46
            let col = pad.color
            c.fill(x, y, 114, 42, pad.on ? col : RGB(col.r / 5, col.g / 5, col.b / 5))
            let bright = Int(col.r) + Int(col.g) + Int(col.b) > 400
            c.text(pad.label, Double(x) + 57, Double(y) + 12, c.fit(pad.label, 18, 104),
                   pad.on && bright ? Palette.background : Palette.text, .center)
        }
    }
}

private struct Canvas {
    let ctx: CGContext

    enum Align { case left, center, right }

    func fill(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: RGB) {
        ctx.setFillColor(red: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: 1)
        ctx.fill(CGRect(x: x, y: y, width: w, height: h))
    }

    private func line(_ s: String, _ size: Double, _ color: RGB, _ weight: NSFontWeight) -> CTLine {
        let font = CTFontCreateUIFontForLanguage(.system, size, nil)!
        let traits = [kCTFontWeightTrait: weight.value] as CFDictionary
        let desc = CTFontDescriptorCreateWithAttributes([kCTFontTraitsAttribute: traits] as CFDictionary)
        let styled = CTFontCreateCopyWithAttributes(font, size, nil, desc)
        let cg = CGColor(srgbRed: CGFloat(color.r) / 255, green: CGFloat(color.g) / 255, blue: CGFloat(color.b) / 255, alpha: 1)
        let attrs = [kCTFontAttributeName: styled, kCTForegroundColorAttributeName: cg] as CFDictionary
        return CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, s as CFString, attrs)!)
    }

    func width(_ s: String, _ size: Double, weight: NSFontWeight = .medium) -> Double {
        CTLineGetTypographicBounds(line(s, size, Palette.text, weight), nil, nil, nil)
    }

    /// Largest size up to `max` at which `s` fits in `width`.
    func fit(_ s: String, _ max: Double, _ width: Double) -> Double {
        let w = self.width(s, max)
        return w <= width ? max : Swift.max(8, max * width / w)
    }

    /// Draws `s` with its cap-height box starting at `top`.
    func text(_ s: String, _ x: Double, _ top: Double, _ size: Double, _ color: RGB, _ align: Align = .left,
              weight: NSFontWeight = .medium) {
        let l = line(s, size, color, weight)
        let w = CTLineGetTypographicBounds(l, nil, nil, nil)
        let left = switch align {
        case .left: x
        case .center: x - w / 2
        case .right: x - w
        }
        ctx.saveGState()
        // The context is flipped to a top-left origin; flip glyphs back upright.
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = CGPoint(x: left, y: top + size * 0.72)
        CTLineDraw(l, ctx)
        ctx.restoreGState()
    }
}

/// CoreText font weights, without AppKit.
struct NSFontWeight {
    let value: Double
    static let medium = NSFontWeight(value: 0.23)
    static let bold = NSFontWeight(value: 0.4)
}
