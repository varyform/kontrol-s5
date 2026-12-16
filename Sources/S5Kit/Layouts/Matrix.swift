import CoreGraphics
import Foundation

extension PageRenderer {
    /// Green code raining down black (`MatrixRain`, the background); over it
    /// the deck as a terminal readout, and the pads as bracketed slots.
    static func drawMatrix(_ p: Page, _ c: Canvas) {
        let ctx = c.ctx
        let green = c.theme.positive, pale = c.theme.text, dim = c.theme.muted
        let mono = 11.0
        func glow(_ draw: () -> Void) {
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 6, color: Canvas.color(green, 0.8))
            draw()
            ctx.restoreGState()
        }
        let letter = ["A", "B", "C", "D"][p.deck - 1]
        glow {
            c.text("DECK_\(letter)", 10, 10, 18, green, weight: .bold, shadow: false)
            c.text(p.key ?? "--", 470, 6, 44, pale, .right, weight: .bold, shadow: false)
        }
        let state = p.loaded == false ? "NO SIGNAL" : p.playing ? "PLAYING" : "PAUSED"
        let status = "STATUS: \(state)\(p.master ? "  //  MASTER" : p.synced ? "  //  SYNC" : "")\(p.neuralMix ? "  //  NM" : "")"
        c.text(status, 10, 34, mono, p.playing ? green : dim, weight: .medium, shadow: false)
        // The time left as a countdown, flashing white in the last 30 seconds.
        if let (left, color) = timeLeft(p.track, dim, warning: pale, red: pale,
                                        format: { String(format: "T-%02d:%02d", $0 / 60, $0 % 60) }) {
            let x = 10 + c.width(status, mono, weight: .medium) + 14
            c.text("//", x, 34, mono, dim, weight: .medium, shadow: false)
            if color == pale { glow { c.text(left, x + 20, 34, mono, pale, weight: .bold, shadow: false) } } else {
                c.text(left, x + 20, 34, mono, p.playing ? green : dim, weight: .medium, shadow: false)
            }
        }

        // Terminal lines: djay's track first when the feed sends one.
        let track: [(String, String, Bool)] = p.track.map {
            [("track", c.clip($0.title, mono, 206, weight: .bold), true), ("artist", c.clip($0.artist, mono, 206, weight: .medium), false)]
        } ?? []
        let lines: [(String, String, Bool)] = track + [
            ("tempo", p.tempo.map { String(format: "%+.1f%%  [range \u{B1}%d]", $0.percent, $0.range) } ?? "--", false),
            ("loop", p.loopSize.map { "\($0)\(p.looping ? "  [ACTIVE]" : "")" } ?? "off", p.looping),
            ("fx", (0..<3).map { p.fxSlots[$0] ? "[\($0 + 1)]" : "[ ]" }.joined(separator: " ")
                + (p.wetDry.map { " d/w \($0)" } ?? "") + (p.fx ? "" : "  (bypassed)"),
             p.fx && p.fxSlots.contains(true)),
            ("mode", modeName(p).lowercased(), false),
        ]
        for (k, (name, value, hot)) in lines.enumerated() {
            let y = track.isEmpty ? 58 + Double(k) * 18 : 54 + Double(k) * 15
            c.text(">", 10, y, mono, dim, weight: .medium, shadow: false)
            c.text(name.padding(toLength: 6, withPad: " ", startingAt: 0), 24, y, mono, dim, weight: .medium, shadow: false)
            if hot { glow { c.text(value, 84, y, mono, green, weight: .bold, shadow: false) } } else {
                c.text(value, 84, y, mono, pale, weight: .medium, shadow: false)
            }
        }

        // Position and level as runs of glyph cells.
        for (k, (name, f)) in [("pos", p.progress ?? 0), ("lvl", Double(p.meter) / 127)].enumerated() {
            let y = 136 + Double(k) * 14
            c.text(name, 300, y, 9, dim, weight: .medium, shadow: false)
            let cells = 24
            let lit = Int((f * Double(cells)).rounded())
            for i in 0..<cells {
                ctx.setFillColor(Canvas.color(i < lit ? (i == lit - 1 ? pale : green) : RGB(0, 40, 14)))
                ctx.fill(CGRect(x: 324 + Double(i) * 6, y: y, width: 4, height: 8))
            }
        }

        // Pads: bracketed slots; set ones glow, with their cue colour as a small mark.
        for (k, pad) in p.pads.enumerated() {
            let r = CGRect(x: 4 + (k % 4) * 119, y: 178 + (k / 4) * 46, width: 114, height: 42)
            ctx.setFillColor(Canvas.color(pad.on ? RGB(0, 36, 12) : RGB(0, 8, 3), 0.7))
            ctx.fill(r)
            ctx.setStrokeColor(Canvas.color(pad.on ? green : RGB(0, 90, 30)))
            ctx.setLineWidth(1)
            ctx.stroke(r.insetBy(dx: 0.5, dy: 0.5))
            let label = c.label(pad, 14, r.width - 30, weight: .bold)
            if pad.on {
                glow { c.text(label, r.midX, r.minY + 15, c.fit(label, 14, r.width - 30), pale, .center, weight: .bold, shadow: false) }
                ctx.setFillColor(Canvas.color(pad.color))
                ctx.fill(CGRect(x: r.minX + 6, y: r.minY + 6, width: 5, height: 5))
            } else {
                c.text(label, r.midX, r.minY + 15, c.fit(label, 14, r.width - 30), RGB(0, 110, 36), .center, weight: .medium, shadow: false)
            }
        }
    }
}
