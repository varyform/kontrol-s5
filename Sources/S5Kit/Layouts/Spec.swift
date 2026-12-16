import CoreGraphics
import Foundation

extension PageRenderer {
    /// A black instrument panel after spec-01: the display on top (state,
    /// thin numerals for key, tempo and loop, a dot grid for position and
    /// level), a "12 TABS"-style header, then two rows of keycaps.
    static func drawSpec(_ p: Page, _ c: Canvas) {
        let t = c.theme
        let accent = t.positive
        let label = { (s: String, x: Double, y: Double, color: RGB, align: Canvas.Align) in
            c.text(s, x, y, 9, color, align, weight: .medium, kern: 1.8)
        }

        // The display.
        let panel = CGRect(x: 8, y: 8, width: 464, height: 140)
        c.gradientBox(panel, top: RGB(22, 22, 22), bottom: RGB(10, 10, 10), border: t.panelBorder, radius: 12, highlight: true)
        label("DECK \(["A", "B", "C", "D"][p.deck - 1])", 24, 22, t.muted, .left)
        label("FX", 120, 22, p.fx ? t.text : t.muted, .left)
        for k in 0..<3 {
            let on = p.fxSlots[k]
            c.ctx.setFillColor(Canvas.color(on ? (p.fx ? accent : RGB(150, 150, 146)) : RGB(46, 46, 46)))
            c.ctx.addPath(CGPath(roundedRect: CGRect(x: 144 + Double(k) * 19, y: 21, width: 16, height: 8),
                                 cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
            c.ctx.fillPath()
            if let v = p.fxParameters[k] {
                c.ctx.setFillColor(Canvas.color(RGB(70, 70, 70)))
                c.ctx.fill(CGRect(x: 144 + Double(k) * 19, y: 31, width: 16, height: 1.5))
                c.ctx.setFillColor(Canvas.color(on && p.fx ? accent : RGB(190, 190, 186)))
                c.ctx.fill(CGRect(x: 144 + Double(k) * 19, y: 31, width: 16 * v, height: 1.5))
            }
        }
        // Neural Mix, as one more light after the FX slots.
        label("NM", 220, 22, p.neuralMix ? t.text : t.muted, .left)
        c.ctx.setFillColor(Canvas.color(p.neuralMix ? accent : RGB(46, 46, 46)))
        c.ctx.addPath(CGPath(roundedRect: CGRect(x: 244, y: 21, width: 16, height: 8), cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
        c.ctx.fillPath()
        var right = 456.0
        let state = p.loaded == false ? "NO TRACK" : p.playing ? "PLAYING" : "PAUSED"
        label(state, right, 22, p.playing ? t.text : t.muted, .right)
        right -= c.width(state, 9, kern: 1.8) + 14
        if p.master || p.synced {
            label(p.master ? "MASTER" : "SYNC", right, 22, accent, .right)
        }

        // Key · tempo · loop in thin numerals, a soft glow like a lit display.
        let fields: [(String, String, Bool)] = [
            (p.key ?? "--", "KEY", false),
            (p.tempo.map { String(format: "%+.1f", $0.percent) } ?? "--", p.tempo.map { "TEMPO \u{B1}\($0.range)" } ?? "TEMPO", false),
            (p.loopSize ?? "--", "LOOP", p.looping),
        ]
        let size = 40.0, gap = 34.0
        var x = 24.0
        for (k, (value, name, lit)) in fields.enumerated() {
            if k > 0 {
                c.ctx.setFillColor(Canvas.color(t.muted))
                c.ctx.fillEllipse(in: CGRect(x: x - gap / 2 - 2.5, y: 58, width: 5, height: 5))
            }
            c.ctx.saveGState()
            c.ctx.setShadow(offset: .zero, blur: 7, color: Canvas.color(lit ? accent : RGB(255, 255, 255), 0.35))
            c.text(value, x, 44, size, lit ? accent : t.text, weight: .light, shadow: false)
            c.ctx.restoreGState()
            label(name, x + 1, 90, lit ? accent : t.muted, .left)
            x += max(c.width(value, size, weight: .light), c.width(name, 9, kern: 1.8)) + gap
        }
        // djay's track in the room right of the numerals, the time left on the labels' line.
        if let track = p.track {
            let room = 456 - (x - gap + 18)
            c.text(c.clip(track.title, 15, room), 456, 46, 15, t.text, .right)
            c.text(c.clip(track.artist, 11, room), 456, 67, 11, t.muted, .right)
            if let (left, color) = timeLeft(track, t.muted, warning: t.warning, format: { "\(Track.clock($0, minus: true)) LEFT" }) {
                label(left, 456, 90, color, .right)
            }
        }

        // Dot grid: track position, then the level.
        let cols = 36, pitch = 11.0, dotSize = 8.0, gridX = 456 - Double(cols) * pitch + 3
        let rows: [(String, Int, Int?)] = [
            ("POS", Int(((p.progress ?? 0) * Double(cols)).rounded(.down)), p.progress.map { min(cols - 1, Int($0 * Double(cols))) }),
            ("LVL", Int((Double(p.meter) / 127 * Double(cols)).rounded()), nil),
        ]
        for (r, (name, filled, current)) in rows.enumerated() {
            let y = 112 + Double(r) * 13
            label(name, 24, y, t.muted, .left)
            for col in 0..<cols {
                let color: RGB = if col == current {
                    accent
                } else if col < filled {
                    r == 1 && col >= cols - 4 ? accent : RGB(150, 150, 146)
                } else {
                    RGB(46, 46, 46)
                }
                c.ctx.setFillColor(Canvas.color(color))
                c.ctx.addPath(CGPath(roundedRect: CGRect(x: gridX + Double(col) * pitch, y: y, width: dotSize, height: dotSize),
                                     cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
                c.ctx.fillPath()
            }
        }

        // Header: the deck letter in red, the pad mode, a hairline.
        let mode = modeName(p)
        c.text(["A", "B", "C", "D"][p.deck - 1], 12, 156, 11, accent, weight: .medium)
        c.text(mode, 28, 157, 10, t.muted, weight: .medium, kern: 1.8)
        let ruleX = 28 + c.width(mode, 10, kern: 1.8) + 10
        c.ctx.setFillColor(Canvas.color(RGB(46, 46, 46)))
        c.ctx.fill(CGRect(x: ruleX, y: 162, width: 472 - ruleX, height: 1))

        // Keycaps: tinted by their cue when set; latched ones get the red ring.
        let latching = !p.colourPads
        for row in 0..<2 {
            let tray = CGRect(x: 8, y: 174 + Double(row) * 50, width: 464, height: 34)
            c.gradientBox(tray, top: RGB(30, 30, 30), bottom: RGB(18, 18, 18), border: nil, radius: 8, highlight: false)
            let w = (tray.width - 6 - 6) / 4
            for k in 0..<4 {
                let pad = p.pads[row * 4 + k]
                let key = CGRect(x: tray.minX + 3 + Double(k) * (w + 2), y: tray.minY + 3, width: w, height: tray.height - 6)
                c.keycap(key, tint: pad.on ? pad.color : nil, ring: latching && pad.on ? accent : nil)
                let caption = c.label(pad, 8, w - 4, kern: 1.2).uppercased()
                c.text(caption, key.midX, tray.maxY + 4, c.fit(caption, 8, w - 4), latching && pad.on ? t.text : t.muted,
                       .center, weight: .medium, kern: 1.2)
            }
        }
    }
}

extension Canvas {
    // MARK: Spec parts

    /// An off-white keycap, tinted when `tint` is set, with a dash in the
    /// middle; `ring` draws the selected outline round it.
    func keycap(_ r: CGRect, tint: RGB?, ring: RGB?) {
        func mix(_ a: RGB, _ b: RGB, _ f: Double) -> RGB {
            RGB(UInt8(Double(a.r) + (Double(b.r) - Double(a.r)) * f), UInt8(Double(a.g) + (Double(b.g) - Double(a.g)) * f),
                UInt8(Double(a.b) + (Double(b.b) - Double(a.b)) * f))
        }
        let top = tint.map { mix(RGB(246, 246, 242), $0, 0.38) } ?? RGB(246, 246, 242)
        let bottom = tint.map { mix(RGB(222, 222, 218), $0, 0.5) } ?? RGB(222, 222, 218)
        // The lip, then the face over it.
        gradientBox(r, top: Self.shade(bottom, -0.2), bottom: Self.shade(bottom, -0.35), border: nil, radius: 5, highlight: false)
        gradientBox(CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height - 4), top: top, bottom: bottom,
                    border: nil, radius: 5, highlight: true)
        let dash = tint.map { Self.shade($0, -0.15) } ?? RGB(170, 170, 166)
        ctx.setFillColor(Self.color(dash))
        ctx.fill(CGRect(x: r.midX - 8, y: r.midY - 3, width: 16, height: 2))
        if let ring {
            ctx.setStrokeColor(Self.color(ring))
            ctx.setLineWidth(2)
            ctx.addPath(CGPath(roundedRect: r.insetBy(dx: -1, dy: -1), cornerWidth: 6, cornerHeight: 6, transform: nil))
            ctx.strokePath()
        }
    }
}
