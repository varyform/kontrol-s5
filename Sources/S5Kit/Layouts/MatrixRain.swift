import CoreGraphics
import CoreText
import Foundation

/// Matrix's falling code, cheap enough to redraw 15 times a second: glyph
/// shapes are drawn once, then each frame lights grid cells under each
/// column's falling head and stamps their shapes in green.
///
/// As in the film, the glyphs mostly stay put and the light moves down
/// through them a row at a time; a few glyphs flicker to others.
enum MatrixRain {
    static let columns = 40, rows = 18
    static let cellW = 12, cellH = 15
    /// Frames a second the rain is meant to be drawn at; it moves in whole rows.
    public static let fps = 15.0

    /// A heavy Japanese face, so thin katakana strokes survive the small cells.
    nonisolated(unsafe) static let font = CTFontCreateWithName("HiraginoSans-W6" as CFString, 12.5, nil)

    /// Half-width katakana, digits and a few symbols: those the font has.
    static let glyphs = Array("ｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓﾔﾕﾖﾗﾘﾙﾚﾛﾜﾝ0123456789Z:=*+-<>").filter { ch in
        var units = Array(String(ch).utf16), found = [CGGlyph](repeating: 0, count: units.count)
        return CTFontGetGlyphsForCharacters(font, &units, &found, units.count) && found.allSatisfy { $0 != 0 }
    }

    /// One coverage mask (0...255) per glyph, a cell in size.
    static let masks: [[UInt8]] = glyphs.map { glyph in
        var mask = [UInt8](repeating: 0, count: cellW * cellH)
        mask.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: cellW, height: cellH, bitsPerComponent: 8, bytesPerRow: cellW,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            let attrs = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: CGColor(gray: 1, alpha: 1)] as CFDictionary
            let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, String(glyph) as CFString, attrs)!)
            let width = CTLineGetTypographicBounds(line, nil, nil, nil)
            // Mirrored left to right: the film's code is.
            ctx.translateBy(x: CGFloat(cellW), y: 0)
            ctx.scaleBy(x: -1, y: 1)
            ctx.textPosition = CGPoint(x: (Double(cellW) - width) / 2, y: 3)
            CTLineDraw(line, ctx)
        }
        // The context's rows run bottom-up; flip them so row 0 is the top.
        var flipped = [UInt8](repeating: 0, count: mask.count)
        for y in 0..<cellH { for x in 0..<cellW { flipped[y * cellW + x] = mask[(cellH - 1 - y) * cellW + x] } }
        return flipped
    }

    struct Column {
        let speed: Double  // rows a second
        let length: Int
        let cycle: Int  // rows from one head to the next, gap included
        let phase: Double
    }

    /// Each deck's screen gets its own rain.
    static func columns(deck: Int) -> [Column] {
        (0..<columns).map { col in
            let n = { (seed: UInt32) in Theme.noise(col, deck, seed: seed) }
            let length = 6 + Int(n(21) * 12)
            return Column(speed: 5 + n(29) * 9, length: length, cycle: rows + length + Int(n(31) * 14), phase: n(23) * 40)
        }
    }

    /// Black with the rain at `time` seconds; dimmed above `dimBelow` rows so
    /// the readout stays legible.
    static func pixels(deck: Int, time: Double, dimAbove y: Int) -> [UInt8] {
        let w = Pixels.width, h = Pixels.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        for i in stride(from: 3, to: px.count, by: 4) { px[i] = 255 }
        let step = Int((time * fps).rounded(.down))
        for (col, c) in columns(deck: deck).enumerated() {
            let head = Int((c.phase + time * c.speed).rounded(.down)) % c.cycle
            for k in 0..<c.length {
                let row = head - k
                guard row >= 0, row < rows else { continue }
                // Which glyph: fixed per cell, flickering to another now and then.
                let flicker = Theme.noise(col * 31 + row, step / 3, seed: UInt32(deck * 7)) < 0.06 ? step / 3 : 0
                let g = Int(Theme.noise(col, row + flicker * 97, seed: UInt32(deck * 97 + col)) * Double(glyphs.count)) % glyphs.count
                let fade = 1 - Double(k) / Double(c.length)
                var (r, gg, b) = k == 0 ? (200.0, 255.0, 210.0) : (0.0, 200 * (0.2 + 0.65 * fade), 60 * (0.2 + 0.65 * fade))
                let top = row * cellH + 1
                if top < y { (r, gg, b) = (r * 0.5, gg * 0.5, b * 0.5) }
                stamp(masks[g], into: &px, x: col * cellW, y: top, (r, gg, b))
            }
        }
        return px
    }

    private static func stamp(_ mask: [UInt8], into px: inout [UInt8], x: Int, y: Int, _ c: (Double, Double, Double)) {
        let w = Pixels.width
        for my in 0..<cellH {
            let py = y + my
            guard py >= 0, py < Pixels.height else { continue }
            for mx in 0..<cellW {
                let a = Double(mask[my * cellW + mx]) / 255
                guard a > 0 else { continue }
                let i = (py * w + x + mx) * 4
                px[i] = max(px[i], UInt8(c.0 * a))
                px[i + 1] = max(px[i + 1], UInt8(c.1 * a))
                px[i + 2] = max(px[i + 2], UInt8(c.2 * a))
            }
        }
    }
}
