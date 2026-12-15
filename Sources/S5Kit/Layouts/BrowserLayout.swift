import CoreGraphics
import Foundation

extension PageRenderer {
    /// Rows the browser shows at once.
    public static let browserRows = 7

    /// djay's library on the whole screen, in the theme's colours: the folder
    /// and where the selection is in it, then a row a track (cover, title,
    /// artist, key, BPM, length), the selected one on an active panel.
    static func drawBrowser(_ p: Page, _ b: Browser, _ c: Canvas) {
        let t = c.theme, W = Double(Pixels.width), top = 32.0, rowH = 34.0
        let letter = ["A", "B", "C", "D"][p.deck - 1]
        // Skins that paint their own paper (Receipt) have ink as dark as the backdrop.
        func light(_ c: RGB) -> Double { (0.3 * Double(c.r) + 0.59 * Double(c.g) + 0.11 * Double(c.b)) / 255 }
        let screen = CGRect(x: 0, y: 0, width: W, height: Double(Pixels.height))
        let paper = abs(light(t.text) - light(t.background[0])) < 0.35, backdrop = paper ? t.panel.top : t.background[0]
        if paper { c.fill(screen, t.panel.top) }
        // Calm animated backdrops (Matrix's rain) under the text.
        else { c.fill(screen, t.background[0], alpha: 0.75) }
        c.box(4, 4, 22, 22, Palette.deck(p.deck), radius: t.radius / 2, solid: true)
        c.text(letter, 15, 7.5, 17, Palette.background, .center, weight: .bold, shadow: false)
        let position = b.count > 0 ? "\(b.current + 1) / \(b.count)" : ""
        let positionWidth = c.width(position, 13)
        c.text(position, W - 6, 8, 13, t.muted, .right)
        let folder = (b.hasParent ? "‹ " : "") + (b.title.isEmpty ? "Library" : b.title)
        c.text(c.clip(folder, 17, W - 50 - positionWidth - 12, weight: .semibold), 34, 5, 17, t.text, weight: .semibold)

        if b.count == 0 {
            c.text("Empty", W / 2, 120, 17, t.muted, .center)
            return
        }
        for (k, line) in b.lines.enumerated() {
            let y = top + Double(k) * rowH, selected = line.index == b.current
            if selected {
                // The theme's active panel, unless the ink or the panel itself wouldn't show.
                if abs(light(t.text) - light(t.activePanel.top)) > 0.35, abs(light(t.activePanel.top) - light(backdrop)) > 0.06 {
                    c.panel(2, Int(y), Int(W) - 10, Int(rowH) - 2, active: true)
                } else {
                    c.fill(CGRect(x: 2, y: y, width: W - 10, height: rowH - 2), t.text, alpha: 0.14, radius: t.radius)
                    c.fill(CGRect(x: 2, y: y + 3, width: 3, height: rowH - 8), t.text, radius: 1.5)
                }
            }
            guard let row = line.row else {
                c.text("…", 44, y + 8, 14, t.muted)
                continue
            }
            drawBrowserRow(row, line.art, b, c, y: y, height: rowH - 2, selected: selected)
        }
        // Where the rows shown sit in the whole list.
        if b.count > b.lines.count, let first = b.lines.first?.index {
            let track = Double(Pixels.height) - top - 4, h = max(12, track * Double(b.lines.count) / Double(b.count))
            let y = top + (track - h) * Double(first) / Double(b.count - b.lines.count)
            c.fill(CGRect(x: W - 5, y: top, width: 3, height: track), t.muted, alpha: 0.25, radius: 1.5)
            c.fill(CGRect(x: W - 5, y: y, width: 3, height: h), t.text, alpha: 0.8, radius: 1.5)
        }
    }

    private static func drawBrowserRow(_ row: Library.Row, _ art: Art?, _ b: Browser, _ c: Canvas, y: Double, height: Double,
                                       selected: Bool) {
        let t = c.theme, right = Double(Pixels.width) - 14, cover = CGRect(x: 6, y: y + 2, width: height - 4, height: height - 4)
        let ink = row.missing ? Palette.red : row.played && !selected ? t.muted : t.text
        switch row.kind {
        case .track:
            if let art { c.image(art.image, cover, radius: t.radius / 2) } else {
                c.fill(cover, t.muted, alpha: 0.25, radius: t.radius / 2)
                c.text("♪", cover.midX, cover.minY + 4, 18, t.muted, .center)
            }
            // The track on the other deck: its letter over the cover and a bar in its colour.
            if b.isOther(row), let deck = b.other?.deck {
                let color = Palette.deck(deck)
                if !selected { c.fill(CGRect(x: 2, y: y, width: Double(Pixels.width) - 10, height: height), color, alpha: 0.12, radius: t.radius) }
                c.fill(CGRect(x: 0, y: y + 2, width: 3, height: height - 4), color, radius: 1.5)
                c.fill(cover, Palette.background, alpha: 0.45, radius: t.radius / 2)
                c.box(Int(cover.minX) + 6, Int(cover.minY) + 6, Int(cover.width) - 12, Int(cover.height) - 12, color,
                      radius: t.radius / 3, solid: true)
                c.text(["A", "B", "C", "D"][deck - 1], cover.midX, cover.minY + 7.5, 14, Palette.background, .center,
                       weight: .bold, shadow: false)
            }
            var x = right
            if let seconds = row.seconds {
                c.text(Track.clock(seconds, minus: false), x, y + 9, 14, t.muted, .right)
                x -= 46
            }
            c.text(row.bpm.map(String.init) ?? "--", x, y + 9, 14, t.text, .right, weight: .semibold)
            x -= 36
            let key = row.key ?? "--", keyColor = row.key.flatMap(Catalog.keyColor) ?? t.muted
            // Keys that mix with the other deck's sit in a pill of their colour.
            if b.matches(row.key) {
                let w = c.width(key, 14, weight: .semibold) + 10
                c.fill(CGRect(x: x - w + 5, y: y + 6, width: w, height: 21), keyColor, alpha: 0.25, radius: 5)
            }
            c.text(key, x, y + 9, 14, keyColor, .right, weight: .semibold)
            x -= 36
            let left = cover.maxX + 8, room = x - left
            let title = (row.played ? "✓ " : "") + row.title
            c.text(c.clip(title, 14, room, weight: .semibold), left, y + 1, 14, ink, weight: .semibold)
            c.text(c.clip(row.artist, 12, room), left, y + 17, 12, t.muted)
        case .folder, .label, .button:
            c.fill(cover, t.muted, alpha: 0.25, radius: t.radius / 2)
            c.text(row.kind == .button ? "•" : "▤", cover.midX, cover.minY + 5, 16, t.muted, .center)
            let left = cover.maxX + 8
            c.text(c.clip(row.title, 15, right - left - 20, weight: .semibold), left, y + (row.artist.isEmpty ? 8 : 1), 15,
                   ink, weight: .semibold)
            if !row.artist.isEmpty { c.text(c.clip(row.artist, 12, right - left - 20), left, y + 18, 12, t.muted) }
            if row.hasChildren { c.text("›", right, y + 5, 20, t.muted, .right) }
        }
    }
}
