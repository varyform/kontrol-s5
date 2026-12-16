import CoreGraphics
import Foundation

extension PageRenderer {
    /// A till receipt coming out of a slot, tilted and running off the
    /// bottom: key, tempo and loop as items, the pads as line items, FX and
    /// the dry/wet as the total, the track position as a part-inked barcode.
    static func drawReceipt(_ p: Page, _ c: Canvas) {
        let t = c.theme
        let paper = RGB(244, 239, 227), cream = RGB(233, 226, 208)

        c.rotated(-2.2, about: 243, 4) {
            c.ctx.saveGState()
            c.ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(gray: 0, alpha: 0.55))
            c.fill(CGRect(x: 112, y: 4, width: 262, height: 330), paper)
            c.ctx.restoreGState()
            drawReceiptPaper(p, c, x0: 126, x1: 360, top: 18)
        }

        // The printer's slot, over the paper.
        c.fill(CGRect(x: 96, y: -6, width: 288, height: 18), RGB(5, 5, 5), radius: 6)
        c.fill(CGRect(x: 102, y: 12, width: 276, height: 2), RGB(44, 42, 39))

        // Beside it: the deck, and a light while it prints.
        c.text(["A", "B", "C", "D"][p.deck - 1], 12, 22, 30, cream, weight: .bold, shadow: false)
        c.text(p.loaded == false ? "NO PAPER" : p.playing ? "PRINTING" : "PAUSED", 12, 60, 8, RGB(140, 135, 124),
               shadow: false, kern: 1)
        c.ctx.saveGState()
        if p.playing { c.ctx.setShadow(offset: .zero, blur: 8, color: Canvas.color(t.positive)) }
        c.circle(16, 78, 4, p.playing ? t.positive : RGB(60, 58, 54))
        c.ctx.restoreGState()
        if p.shift { c.text("SHIFT", 12, 92, 8, RGB(245, 196, 49), weight: .bold, shadow: false, kern: 1) }
        if p.track == nil { c.text("NO NAMES,", 468, 242, 8, RGB(140, 135, 124), .right, shadow: false) }
        c.text("NO REFUNDS", 468, 254, 8, RGB(140, 135, 124), .right, shadow: false)
    }

    private static func drawReceiptPaper(_ p: Page, _ c: Canvas, x0: Double, x1: Double, top: Double) {
        let ink = c.theme.text, grey = c.theme.muted, mid = (x0 + x1) / 2
        func rule(_ y: Double) {
            c.ctx.saveGState()
            c.ctx.setStrokeColor(Canvas.color(grey))
            c.ctx.setLineWidth(1)
            c.ctx.setLineDash(phase: 0, lengths: [3, 2])
            c.ctx.move(to: CGPoint(x: x0, y: y))
            c.ctx.addLine(to: CGPoint(x: x1, y: y))
            c.ctx.strokePath()
            c.ctx.restoreGState()
        }
        func row(_ y: Double, _ left: String, _ right: String, bold: Bool = true, size: Double = 9) {
            c.text(left, x0, y, size, ink, shadow: false)
            c.text(right, x1, y, size, ink, .right, weight: bold ? .bold : .regular, shadow: false)
        }

        let sync = [p.master ? "MASTER" : p.synced ? "SYNC" : nil, p.neuralMix ? "NM" : nil]
        if let track = p.track {
            // djay's track as the shop's name, the artist and tags under it.
            c.text(c.clip(track.title.uppercased(), 11, x1 - x0, weight: .bold), mid, top, 11, ink, .center, weight: .bold,
                   shadow: false)
            let tags = sync.compactMap { $0 }.joined(separator: " · ")
            let artist = c.clip(track.artist, 8, x1 - x0 - (tags.isEmpty ? 0 : c.width(" · " + tags, 8)))
            c.text([artist, tags].filter { !$0.isEmpty }.joined(separator: " · "), mid, top + 15, 8, grey, .center, shadow: false)
        } else {
            c.text("DJAY · DECK \(["A", "B", "C", "D"][p.deck - 1])", mid, top, 11, ink, .center, weight: .bold, shadow: false, kern: 2)
            let tags = [modeName(p), stateWord(p)] + sync
            c.text(tags.compactMap { $0 }.joined(separator: " · "), mid, top + 15, 8, grey, .center, shadow: false)
        }
        rule(top + 27)

        c.text("KEY", x0, top + 38, 9, ink, shadow: false)
        c.text(p.key ?? "--", x1, top + 33, 18, Canvas.shade(p.keyColor ?? ink, -0.25), .right, weight: .bold, shadow: false)
        row(top + 54, "TEMPO \(p.tempo.map { "±\($0.range)%" } ?? "")", tempoText(p))
        c.text("LOOP \(p.loopSize.map { "\($0) BEATS" } ?? "--")", x0, top + 66, 9, ink, shadow: false)
        let state = p.looping ? "ACTIVE" : "OFF", sw = c.width(state, 9, weight: .bold)
        if p.looping { c.fill(CGRect(x: x1 - sw - 3, y: top + 64, width: sw + 6, height: 11), ink) }
        c.text(state, x1, top + 66, 9, p.looping ? RGB(244, 239, 227) : ink, .right, weight: .bold, shadow: false)
        rule(top + 79)

        // The pads, two to a line.
        let colW = (x1 - x0 - 12) / 2
        for (k, pad) in p.pads.enumerated() {
            let x = x0 + Double(k % 2) * (colW + 12), y = top + 85 + Double(k / 2) * 13
            let color = pad.on ? ink : grey
            if pad.on { c.fill(CGRect(x: x, y: y, width: 7, height: 7), pad.color) }
            c.stroke(CGRect(x: x, y: y, width: 7, height: 7), pad.on ? ink : grey, width: 1)
            let name = padName(p, k), price = pad.on ? (cueMode(p) ? "SET" : "ON") : "---"
            c.text(name, x + 11, y, 9, color, shadow: false)
            c.text(price, x + colW, y, 9, color, .right, shadow: false)
            let from = x + 13 + c.width(name, 9), to = x + colW - c.width(price, 9) - 3
            var dx = from
            while dx < to { c.fill(CGRect(x: dx, y: y + 6, width: 1, height: 1), grey); dx += 3 }
        }
        rule(top + 139)

        // FX as items: where each knob is, in six steps.
        func fx(_ k: Int, _ x: Double, _ y: Double) {
            let on = p.fxSlots[k]
            c.text("FX\(k + 1)", x, y, 9, on && p.fx ? ink : grey, weight: .bold, shadow: false)
            guard on else { c.text("void", x + 30, y, 9, grey, shadow: false); return }
            let v = p.fxParameters[k]
            for s in 0..<6 {
                let lit = v.map { Double(s) < $0 * 6 } ?? false
                c.fill(CGRect(x: x + 30 + Double(s) * 6, y: y - 1, width: 4, height: 8), lit ? ink : RGB(214, 207, 190))
            }
            if let v { c.text("\(Int((v * 100).rounded()))", x + 70, y, 9, ink, shadow: false) }
        }
        fx(0, x0, top + 145)
        fx(1, mid + 6, top + 145)
        fx(2, x0, top + 158)
        c.text("LVL", mid + 6, top + 158, 9, ink, weight: .bold, shadow: false)
        let lit = Int((Double(p.meter) / 127 * 10).rounded())
        for s in 0..<10 { c.fill(CGRect(x: mid + 30 + Double(s) * 5, y: top + 157, width: 4, height: 8), s < lit ? ink : RGB(214, 207, 190)) }
        rule(top + 171)

        row(top + 177, "TOTAL D/W", p.wetDry ?? "--", size: 11)
        let played = p.progress ?? 0
        if let elapsed = p.track?.elapsed, let left = p.track?.remaining {
            c.text("PAID \(Track.clock(elapsed)) · \(Track.clock(left)) DUE", x0, top + 192, 8, grey, shadow: false)
        } else {
            c.text("PAID \(Int(played * 100))% OF TRACK", x0, top + 192, 8, grey, shadow: false)
        }
        c.text("THANK YOU", x1, top + 192, 8, grey, .right, shadow: false)

        // The barcode: inked as far as the track has played.
        var x = x0, k = 0
        while x < x1 {
            let w = Double([1, 2, 1, 3, 1, 1, 2][k % 7]), gap = Double([2, 1, 3, 1, 2, 1, 1][(k * 3) % 7])
            c.fill(CGRect(x: x, y: top + 204, width: w, height: 22), ink, alpha: (x - x0) / (x1 - x0) < played ? 1 : 0.22)
            x += w + gap
            k += 1
        }
    }
}
