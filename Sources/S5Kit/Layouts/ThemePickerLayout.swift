import CoreGraphics
import Foundation

/// Each theme drawn once with the sample deck, at twice the picker's size
/// for the Mac's window.
final class ThemeThumbs: @unchecked Sendable {
    static let shared = ThemeThumbs()
    static let width = 86.0, height = 48.0
    private let lock = NSLock()
    private var images: [String: CGImage] = [:]

    func image(_ theme: Theme) -> CGImage? {
        lock.withLock {
            if let image = images[theme.id] { return image }
            let (_, state, side) = SampleDecks.states()[0]
            var page = Page(state, side)
            page.show(Self.track)
            let w = Int(Self.width) * 2, h = Int(Self.height) * 2
            guard let full = PageRenderer.image(page, theme: theme, time: 2, scale: 1),
                  let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.interpolationQuality = .high
            ctx.draw(full, in: CGRect(x: 0, y: 0, width: w, height: h))
            images[theme.id] = ctx.makeImage()
            return images[theme.id]
        }
    }

    private static let track = SampleDecks.tracks()[0]
}

extension PageRenderer {
    /// Draws the picker's previews ahead of time, so it opens at once.
    public static func prepareThemePicker() {
        for theme in Theme.all { _ = ThemeThumbs.shared.image(theme) }
    }

    /// Every theme as a small preview, the one in use framed. Plain colours
    /// whatever the theme, so only the picked one changes while turning.
    static func drawThemePicker(_ canvas: Canvas) {
        let c = Canvas(ctx: canvas.ctx, theme: .classic), W = Double(Pixels.width), H = Double(Pixels.height)
        let columns = 5, rows = 4, top = 24.0, cellW = W / Double(columns), cellH = (H - top) / Double(rows)
        let all = Theme.all, at = all.firstIndex(of: canvas.theme) ?? 0, size = columns * rows, page = at / size
        c.fill(CGRect(x: 0, y: 0, width: W, height: H), Palette.background)
        c.text("THEMES", 6, 5, 13, c.theme.muted, weight: .semibold)
        c.text(canvas.theme.name, W / 2, 3, 16, c.theme.text, .center, weight: .semibold)
        c.text("\(at + 1) / \(all.count)", W - 6, 5, 13, c.theme.muted, .right)
        for (k, theme) in all.dropFirst(page * size).prefix(size).enumerated() {
            let selected = theme == canvas.theme
            let x = Double(k % columns) * cellW + (cellW - ThemeThumbs.width) / 2, y = top + Double(k / columns) * cellH
            let frame = CGRect(x: x, y: y, width: ThemeThumbs.width, height: ThemeThumbs.height)
            if selected { c.fill(frame.insetBy(dx: -3, dy: -3), c.theme.warning, radius: 5) }
            if let image = ThemeThumbs.shared.image(theme) { c.image(image, frame, radius: 3) }
            c.text(theme.name, x + ThemeThumbs.width / 2, y + ThemeThumbs.height + 2, 10,
                   selected ? c.theme.warning : c.theme.muted, .center, weight: selected ? .semibold : .medium)
        }
    }
}
