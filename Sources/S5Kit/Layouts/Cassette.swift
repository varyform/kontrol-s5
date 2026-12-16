import CoreGraphics
import Foundation

extension PageRenderer {
    /// The deck as a cassette: a hand-written label, reels holding what's
    /// left of the track (turning while it plays), a VU ladder, and tape-deck
    /// keys for pads.
    static func drawCassette(_ p: Page, _ c: Canvas) {
        let t = c.theme, ctx = c.ctx
        let cream = t.text, label = RGB(239, 230, 207), labelInk = RGB(31, 27, 22), marker = "MarkerFelt-Wide"
        let letter = ["A", "B", "C", "D"][p.deck - 1]

        // The shell.
        let shell = CGRect(x: 14, y: 8, width: 452, height: 168)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 10, color: CGColor(gray: 0, alpha: 0.6))
        c.gradientBox(shell, top: t.panel.top, bottom: t.panel.bottom, border: nil, radius: 10, highlight: true)
        ctx.restoreGState()
        for (sx, sy) in [(21.0, 15.0), (459.0, 15.0), (21.0, 169.0), (459.0, 169.0)] { c.circle(sx, sy, 3, RGB(90, 84, 75)) }

        // The label: ruled card, written on in marker.
        let card = CGRect(x: 30, y: 18, width: 420, height: 62)
        c.fill(card, label, radius: 4)
        for y in stride(from: card.minY + 15, to: card.maxY, by: 16) { c.fill(CGRect(x: card.minX, y: y, width: card.width, height: 1), RGB(217, 205, 176)) }
        c.text(letter, 40, 26, 40, labelInk, shadow: false, face: marker)
        let state = p.loaded == false ? "no tape" : p.playing ? "now playing" : "paused"
        let keyInk = Canvas.shade(p.keyColor ?? labelInk, -0.3), pencil = RGB(106, 95, 76)
        let tempo = " · \(tempoText(p))" + (p.tempo.map { " (±\($0.range))" } ?? "")
        let loop = p.loopSize.map { "loop \($0)" + (p.looping ? "!" : "") } ?? "no loop"
        let fx = fxList(p, " + ").map { "fx \($0)" + (p.fx ? "" : " (off)") } ?? "no fx"
        let settings = "\(loop) · \(fx)" + (p.wetDry.map { " · wet \($0)" } ?? "")
        let side = "side \(letter) · \(modeName(p).lowercased())"
        if let track = p.track {
            // A mixtape's label: the track and who it's by, the settings in small.
            let room = (p.key == nil ? 440 : 392) - 82.0
            c.text(c.clip(track.title, 14, room, face: marker), 82, 26, 14, labelInk, shadow: false, face: marker)
            c.runs([(c.clip(track.artist, 14, room - c.width(tempo, 14, face: marker), face: marker), labelInk, .regular), (tempo, pencil, .regular)],
                   82, 42, 14, face: marker)
            c.runs([(c.clip("\(side) · \(settings)", 11, room, face: marker), pencil, .regular)], 82, 59, 11, face: marker)
        } else {
            c.runs([("\(state) · ", labelInk, .regular), (p.key ?? "--", keyInk, .regular), (tempo, labelInk, .regular)],
                   82, 26, 14, face: marker)
            c.runs([(settings, labelInk, .regular)], 82, 42, 14, face: marker)
            c.runs([(side, pencil, .regular)], 82, 59, 11, face: marker)
        }
        if let key = p.key {
            let badge = p.keyColor ?? labelInk, w = c.width(key, 22, face: marker) + 16
            c.rotated(5, about: 418, 44) {
                c.fill(CGRect(x: 418 - w / 2, y: 31, width: w, height: 28), badge)
                c.text(key, 418, 37, 22, Canvas.ink(on: badge), .center, shadow: false, face: marker)
            }
        }

        // The window: tape on each reel by how much of the track is left. The
        // reels turn clockwise, so the tape winds from the right onto the left.
        let window = CGRect(x: 120, y: 90, width: 240, height: 58)
        let progress = p.progress ?? 0
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: window, cornerWidth: 29, cornerHeight: 29, transform: nil))
        ctx.clip()
        c.fill(window, RGB(11, 10, 9))
        let turn = p.playing ? c.time * 0.5 : 0
        for (cx, tape) in [(160.0, progress), (320.0, 1 - progress)] {
            c.disc(cx, 119, 12 + 20 * tape, inner: RGB(58, 36, 22), outer: RGB(40, 25, 15), border: nil)
            c.circle(cx, 119, 11, RGB(233, 226, 208))
            c.ring(cx, 119, 6.5, width: 2, from: 0, to: 1, RGB(42, 39, 36))
            for k in 0..<6 { c.tick(cx, 119, from: 2.5, to: 6, at: turn + Double(k) / 6, width: 1.5, RGB(42, 39, 36)) }
        }
        ctx.restoreGState()
        c.stroke(window, RGB(74, 69, 62), width: 2, radius: 29)
        let counter = timeLeft(p.track, t.muted, warning: t.warning, red: RGB(229, 57, 53)) ?? ("\(Int(progress * 100))%", t.muted)
        c.text(counter.0, 240, 96, 8, counter.1, .center, shadow: false)

        // Badges on the left, the VU ladder on the right.
        if p.neuralMix {
            c.stroke(CGRect(x: 34, y: 102, width: 24, height: 14), RGB(127, 214, 255), width: 1)
            c.text("NM", 46, 105.5, 9, RGB(127, 214, 255), .center, weight: .bold, shadow: false)
        }
        if p.master || p.synced { c.text(p.master ? "MASTER" : "SYNC", 34, 124, 9, t.warning, weight: .bold, shadow: false) }
        if p.shift { c.text("SHIFT", 34, 140, 9, RGB(255, 107, 94), weight: .bold, shadow: false) }
        let lit = Int((Double(p.meter) / 127 * 10).rounded())
        for k in 0..<10 {
            let h = 8 + Double(k) * 2.8
            let color = k >= 8 ? RGB(229, 57, 53) : k >= 6 ? t.warning : t.positive
            c.fill(CGRect(x: 368 + Double(k) * 8, y: 138 - h, width: 6, height: h), k < lit ? color : Canvas.shade(color, -0.78), radius: 1)
        }

        // The head opening along the bottom, narrowing to the edge, with its two holes.
        ctx.saveGState()
        ctx.addLines(between: [CGPoint(x: 134, y: 154), CGPoint(x: 346, y: 154), CGPoint(x: 329, y: 176), CGPoint(x: 151, y: 176)])
        ctx.closePath()
        ctx.setFillColor(Canvas.color(RGB(29, 27, 24)))
        ctx.fillPath()
        ctx.restoreGState()
        c.circle(213, 165, 4, RGB(11, 10, 9))
        c.circle(267, 165, 4, RGB(11, 10, 9))

        // Pads as tape-deck keys, a light along each one's top.
        let w = (452 - 12) / 4.0
        for (k, pad) in p.pads.enumerated() {
            let r = CGRect(x: 14 + Double(k % 4) * (w + 4), y: 180 + Double(k / 4) * 44, width: w, height: 40)
            c.gradientBox(r, top: RGB(58, 54, 49), bottom: RGB(35, 32, 28), border: nil, radius: 4, highlight: true)
            c.fill(CGRect(x: r.minX, y: r.maxY - 3, width: r.width, height: 3), RGB(18, 17, 16))
            ctx.saveGState()
            if pad.on { ctx.setShadow(offset: .zero, blur: 8, color: Canvas.color(pad.color, 0.8)) }
            c.fill(CGRect(x: r.minX + 6, y: r.minY + 5, width: r.width - 12, height: 5), pad.on ? pad.color : RGB(46, 42, 38), radius: 2)
            ctx.restoreGState()
            let name = padName(p, k)
            c.text(name, r.midX, r.minY + 19, c.fit(name, 10, r.width - 12), pad.on ? cream : RGB(106, 99, 89), .center,
                   weight: .bold, shadow: false)
        }
    }
}
