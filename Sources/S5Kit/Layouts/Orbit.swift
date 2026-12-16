import CoreGraphics
import Foundation

extension PageRenderer {
    // MARK: Orbit

    /// The deck as a platter: progress runs round its rim, the level fills an
    /// arc of ticks inside it. Tempo sits on a pitch-fader scale beside it.
    static func drawOrbit(_ p: Page, _ c: Canvas) {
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

        // Centre: the cover as the record's label, or the deck letter; the pad mode.
        let letter = ["A", "B", "C", "D"][p.deck - 1]
        if let art = p.track?.art {
            let r = 26.0, ay = cy - 6
            c.image(art.image, CGRect(x: cx - r, y: ay - r, width: 2 * r, height: 2 * r), radius: r)
            c.disc(cx + 20, ay + 20, 10, inner: Palette.deck(p.deck), outer: Palette.deck(p.deck), border: nil)
            c.text(letter, cx + 20, ay + 14, 12, Palette.background, .center, weight: .bold, shadow: false)
        } else {
            c.text(letter, cx, cy - 30, 50, Palette.deck(p.deck), .center, weight: .bold)
        }
        c.text(modeName(p), cx, cy + 28, 10, t.muted, .center, weight: .semibold)

        // Right column.
        let x0 = 186.0, x1 = 474.0
        let key = p.key ?? "--"
        c.text(key, x1, 6, 40, p.keyColor ?? t.text, .right, weight: .semibold)
        var tags: [(String, RGB)] = []
        if p.master { tags.append(("MASTER", t.warning)) } else if p.synced { tags.append(("SYNC", t.positive)) }
        if p.neuralMix { tags.append(("NM", t.positive)) }
        if p.shift { tags.append(("SHIFT", RGB(255, 210, 90))) }
        var x = x0
        if let track = p.track {
            // The title and artist where the play state was; the state as an icon before the tags.
            let room = x1 - max(c.width(key, 40, weight: .semibold), 54) - 12 - x0
            c.text(c.clip(track.title, 18, room, weight: .bold), x0, 8, 18, t.text, weight: .bold)
            c.text(c.clip(track.artist, 13, room), x0, 30, 13, t.muted)
            playState(p.playing, x0 + 1, 50, 10, p.playing ? t.positive : t.muted, c)
            x += 18
            if let (left, color) = timeLeft(track, t.text, warning: RGB(255, 210, 90)) {
                c.text(left, x1, 50, 12, color, .right, weight: .bold)
            }
        } else {
            let state: (String, RGB) = p.loaded == false ? ("NO TRACK", t.muted)
                : p.playing ? ("PLAYING", t.positive) : ("PAUSED", t.text)
            c.text(state.0, x0, 10, 22, state.1, weight: .bold)
            c.text("KEY", x1, 50, 10, t.muted, .right, weight: .semibold)
        }
        for (tag, color) in tags { x += c.pill(tag, x, p.track == nil ? 40 : 46, color) + 6 }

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

        // Loop and FX as two chips.
        let chipW = (x1 - x0 - 8) / 2
        c.panel(Int(x0), 128, Int(chipW), 40, active: p.looping)
        // Capitals centred on the chip (rows 128-168).
        c.text("LOOP", x0 + 12, 144, 11, p.looping ? t.text : t.muted, weight: .semibold)
        c.text(p.loopSize ?? "--", x0 + chipW - 12, 140, 22, p.looping ? t.text : t.positive, .right, weight: .semibold)
        let fxLeft = x0 + chipW + 8
        c.panel(Int(fxLeft), 128, Int(chipW), 40, active: false)
        c.text("FX", fxLeft + 12, 144, 11, p.fx ? t.text : t.muted, weight: .semibold)
        c.fxSlots(CGRect(x: fxLeft + chipW - 12 - 80, y: 136, width: 80, height: 24), p, on: t.positive, radius: 6)

        drawPads(p, c)
    }
}
