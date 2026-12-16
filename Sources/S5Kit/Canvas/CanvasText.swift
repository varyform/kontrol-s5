import AppKit
import CoreGraphics
import CoreText
import Foundation

extension Canvas {
    // MARK: Text

    enum Weight { case light, regular, medium, semibold, bold }

    private func font(_ size: Double, _ weight: Weight, face: String? = nil) -> CTFont {
        if let face, let f = NSFont(name: face, size: size) { return f as CTFont }
        if case let .named(regular, bold) = theme.font,
           let f = NSFont(name: weight == .semibold || weight == .bold ? bold : regular, size: size) {
            return f as CTFont
        }
        let w: NSFont.Weight = switch weight {
        case .light: .light
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        }
        if theme.font == .futura {
            let name = switch weight {
            case .light, .regular, .medium: "Futura-Medium"
            case .semibold, .bold: "Futura-Bold"
            }
            if let f = NSFont(name: name, size: size) { return f as CTFont }
        }
        let base = NSFont.systemFont(ofSize: size, weight: w)
        let design: NSFontDescriptor.SystemDesign? = switch theme.font {
        case .standard, .futura, .named: nil
        case .rounded: .rounded
        case .monospaced: .monospaced
        }
        if let design, let d = base.fontDescriptor.withDesign(design), let f = NSFont(descriptor: d, size: size) {
            return f as CTFont
        }
        return base as CTFont
    }

    private func line(_ s: String, _ size: Double, _ color: RGB, _ weight: Weight, kern: Double = 0,
                      face: String? = nil) -> CTLine {
        let attrs = [kCTFontAttributeName: font(size, weight, face: face), kCTForegroundColorAttributeName: Self.color(color),
                     kCTKernAttributeName: kern as CFNumber] as CFDictionary
        return CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, s as CFString, attrs)!)
    }

    func width(_ s: String, _ size: Double, weight: Weight = .medium, kern: Double = 0, face: String? = nil) -> Double {
        CTLineGetTypographicBounds(line(s, size, theme.text, weight, kern: kern, face: face), nil, nil, nil)
    }

    /// The pad's label, or its short one when the label won't fit `width` at `size`.
    func label(_ pad: Page.Pad, _ size: Double, _ width: Double, weight: Weight = .medium, kern: Double = 0) -> String {
        guard let short = pad.short, self.width(pad.label, size, weight: weight, kern: kern) > width else { return pad.label }
        return short
    }

    /// `s` cut short with "…" to fit `width` at `size`.
    func clip(_ s: String, _ size: Double, _ width: Double, weight: Weight = .medium, face: String? = nil) -> String {
        guard self.width(s, size, weight: weight, face: face) > width else { return s }
        var cut = Substring(s)
        while !cut.isEmpty, self.width(cut.trimmingCharacters(in: .whitespaces) + "…", size, weight: weight, face: face) > width {
            cut = cut.dropLast()
        }
        return cut.trimmingCharacters(in: .whitespaces) + "…"
    }

    /// Largest size up to `max` at which `s` fits in `width`.
    func fit(_ s: String, _ max: Double, _ width: Double) -> Double {
        let w = self.width(s, max)
        return w <= width ? max : Swift.max(8, max * width / w)
    }

    /// Draws `s` with its cap-height box starting at `top`.
    func text(_ s: String, _ x: Double, _ top: Double, _ size: Double, _ color: RGB, _ align: Align = .left,
              weight: Weight = .medium, shadow: Bool = true, kern: Double = 0, face: String? = nil) {
        let l = line(s, size, color, weight, kern: kern, face: face)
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
