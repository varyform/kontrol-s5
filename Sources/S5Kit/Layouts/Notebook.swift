import CoreGraphics
import Foundation

extension PageRenderer {
    static let pen = RGB(43, 58, 103), redPen = RGB(217, 74, 58), pencil = RGB(154, 162, 191)

    /// Ruled paper with a red margin. Drawn once (`Backgrounds.painted`).
    static func drawNotebookPaper(_ c: Canvas) {
        c.fill(CGRect(x: 0, y: 0, width: 480, height: 272), RGB(251, 248, 238))
        for y in stride(from: 6.0, to: 272, by: 16) { c.fill(CGRect(x: 0, y: y, width: 480, height: 1), RGB(207, 224, 243)) }
        c.fill(CGRect(x: 30, y: 0, width: 1, height: 272), RGB(240, 160, 160))
    }

    /// Everything in ballpoint: the key circled, tempo and loop jotted down,
    /// the track as a pencil line, the pads as wobbly hatched boxes.
    static func drawNotebook(_ p: Page, _ c: Canvas) {
        let ctx = c.ctx
        c.rotated(-8, about: 20, 20) {
            c.text(["A", "B", "C", "D"][p.deck - 1], 8, 10, 26, pen, weight: .bold, shadow: false)
        }

        // State, or djay's track with its artist pencilled under; sync, NM,
        // and the key circled in red.
        let key = p.key ?? "--", kw = c.width(key, 28, weight: .bold)
        var x: Double
        if let track = p.track {
            let tags = (p.master || p.synced ? c.width(p.master ? "master" : "sync", 16) + 28 : 0)
                + (p.neuralMix ? c.width("NM", 16, weight: .bold) + 14 : 0) + (p.shift ? c.width("shift", 16, weight: .bold) : 0)
            let title = c.clip(track.title, 20, 466 - kw - 40 - 42 - tags, weight: .bold)
            x = c.runs([(title, pen, .bold)], 42, 16, 20) + 14
            c.text(c.clip("by " + track.artist, 13, 300), 44, 38, 13, pencil, shadow: false)
        } else {
            let state = p.loaded == false ? "no track" : p.playing ? "playing!" : "paused"
            x = c.runs([(state, pen, .bold)], 42, 18, 22) + 14
        }
        if p.master || p.synced {
            x = c.runs([(p.master ? "master" : "sync", pen, .regular)], x, 22, 16) + 4
            ctx.setStrokeColor(Canvas.color(redPen))
            ctx.setLineWidth(2)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: x, y: 27))
            ctx.addLine(to: CGPoint(x: x + 4, y: 32))
            ctx.addLine(to: CGPoint(x: x + 12, y: 20))
            ctx.strokePath()
            x += 24
        }
        if p.neuralMix {
            let w = c.width("NM", 16, weight: .bold)
            c.text("NM", x, 22, 16, pen, weight: .bold, shadow: false)
            c.fill(CGRect(x: x - 1, y: 37, width: w + 2, height: 1.5), redPen)
            c.fill(CGRect(x: x + 1, y: 40, width: w, height: 1.5), redPen)
            x += w + 14
        }
        if p.shift { c.text("shift", x, 22, 16, redPen, weight: .bold, shadow: false) }
        c.rotated(4, about: 440, 28) {
            c.text(key, 466 - 14, 18, 28, Canvas.shade(p.keyColor ?? pen, -0.2), .right, weight: .bold, shadow: false)
            scribble(CGRect(x: 466 - kw - 28, y: 8, width: kw + 28, height: 40), c, seed: 7, color: redPen, width: 2.5, loops: 2)
        }

        // Tempo, loop, FX.
        x = c.runs([("tempo ", pen, .regular), (tempoText(p), pen, .bold), (p.tempo.map { " (±\($0.range))" } ?? "", pencil, .regular)],
                   42, 58, 16) + 18
        x = c.runs([("loop ", pen, .regular)], x, 58, 16)
        let loop = p.loopSize ?? "--", lw = c.width(loop, 16, weight: .bold)
        c.text(loop, x + 6, 58, 16, pen, weight: .bold, shadow: false)
        if p.looping { scribble(CGRect(x: x, y: 52, width: lw + 12, height: 24), c, seed: 3, color: pen, width: 2, loops: 1) }
        x += lw + 30
        x = c.runs([("fx ", pen, .regular)], x, 58, 16)
        for k in 0..<3 {
            let on = p.fxSlots[k], s = "\(k + 1)", w = c.width(s, 16, weight: .bold)
            c.text(s, x, 58, 16, on && p.fx ? pen : pencil, weight: on ? .bold : .regular, shadow: false)
            if !on { c.fill(CGRect(x: x - 2, y: 63, width: w + 4, height: 1.5), pencil) }
            x += w + 6
        }
        if let wet = p.wetDry { c.runs([("· wet \(wet)", pen, .regular)], x, 58, 16) }

        // The track: inked so far, dashed pencil to come; a red tick where we are.
        let progress = p.progress ?? 0, px = 42 + 420 * progress
        func wave(_ from: Double, _ to: Double) {
            ctx.move(to: CGPoint(x: from, y: 96 + sin(from / 23) * 3))
            var wx = from
            while wx < to { wx = min(to, wx + 4); ctx.addLine(to: CGPoint(x: wx, y: 96 + sin(wx / 23) * 3 + sin(wx / 7) * 0.8)) }
        }
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setStrokeColor(Canvas.color(pen))
        ctx.setLineWidth(2.5)
        wave(42, px)
        ctx.strokePath()
        ctx.setStrokeColor(Canvas.color(pencil))
        ctx.setLineWidth(1.5)
        ctx.setLineDash(phase: 0, lengths: [4, 5])
        wave(px, 462)
        ctx.strokePath()
        ctx.restoreGState()
        ctx.setStrokeColor(Canvas.color(redPen))
        ctx.setLineWidth(2.5)
        ctx.move(to: CGPoint(x: px - 6, y: 80))
        ctx.addLine(to: CGPoint(x: px, y: 90))
        ctx.addLine(to: CGPoint(x: px + 7, y: 79))
        ctx.strokePath()
        let here = p.track?.remaining.map { "we're here, \(Track.clock($0)) to go" } ?? "we're here (\(Int(progress * 100))%)"
        let hw = c.width(here, 13)
        let tally = Int((Double(p.meter) / 127 * 10).rounded())
        c.text(here, px + 16 + hw > 380 ? px - 14 - hw : px + 16, 76, 13, redPen, shadow: false)
        c.text("loud", 400, 76, 13, pencil, .right, shadow: false)
        for k in 0..<tally {
            let tx = 406 + Double(k) * 6 + (k >= 5 ? 4 : 0)
            c.line(tx, 74, tx + 1, 87, k >= 8 ? redPen : pen, width: 1.5)
        }

        // Pads: wobbly boxes, hatched in their colour once set.
        let w = (426 - 30) / 4.0
        for (k, pad) in p.pads.enumerated() {
            let r = CGRect(x: 40 + Double(k % 4) * (w + 10), y: 114 + Double(k / 4) * 68, width: w, height: 58)
            c.rotated(Theme.noise(k, 1, seed: 71) * 5 - 2.5, about: r.midX, r.midY) {
                let shape = wobbly(r, seed: k)
                if pad.on {
                    ctx.saveGState()
                    ctx.addPath(shape)
                    ctx.clip()
                    c.fill(r, Theme.mix(pad.color, RGB(251, 248, 238), 0.35))
                    ctx.setStrokeColor(Canvas.color(pad.color))
                    ctx.setLineWidth(5)
                    for d in stride(from: -r.height, to: r.width, by: 8) {
                        ctx.move(to: CGPoint(x: r.minX + d, y: r.maxY))
                        ctx.addLine(to: CGPoint(x: r.minX + d + r.height * 0.7, y: r.minY))
                    }
                    ctx.strokePath()
                    ctx.restoreGState()
                }
                ctx.addPath(shape)
                ctx.setStrokeColor(Canvas.color(pen))
                ctx.setLineWidth(2.5)
                ctx.strokePath()
                let label = pad.on || !cueMode(p) ? padName(p, k).lowercased() : "—"
                let size = c.fit(label, 20, w - 12)
                let ink = pad.on ? (Canvas.ink(on: pad.color).r > 128 ? RGB(255, 255, 255) : pen) : pencil
                c.text(label, r.midX, r.midY - size * 0.4, size, ink, .center, weight: .bold, shadow: false)
            }
        }
    }

    /// A box drawn freehand: corners a little off, sides a little bowed.
    private static func wobbly(_ r: CGRect, seed: Int) -> CGPath {
        func j(_ i: Int) -> Double { Theme.noise(seed, i, seed: 73) * 4 - 2 }
        let pts = [CGPoint(x: r.minX + j(0), y: r.minY + j(1)), CGPoint(x: r.maxX + j(2), y: r.minY + j(3)),
                   CGPoint(x: r.maxX + j(4), y: r.maxY + j(5)), CGPoint(x: r.minX + j(6), y: r.maxY + j(7))]
        let path = CGMutablePath()
        path.move(to: pts[0])
        for k in 0..<4 {
            let a = pts[k], b = pts[(k + 1) % 4]
            path.addQuadCurve(to: b, control: CGPoint(x: (a.x + b.x) / 2 + j(8 + k) * 1.5, y: (a.y + b.y) / 2 + j(12 + k) * 1.5))
        }
        path.closeSubpath()
        return path
    }

    /// A pen ring round `r`, gone round `loops` times, never quite closing.
    private static func scribble(_ r: CGRect, _ c: Canvas, seed: Int, color: RGB, width: Double, loops: Int) {
        let ctx = c.ctx
        ctx.saveGState()
        ctx.setStrokeColor(Canvas.color(color))
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        let steps = 48 * loops + 6
        for s in 0...steps {
            let a = Double(s) / 48 * 2 * .pi - 2.2
            let wobble = 1 + (Theme.noise(seed, s / 8, seed: 79) - 0.5) * 0.12 + Double(s) / Double(steps) * 0.06
            let pt = CGPoint(x: r.midX + cos(a) * r.width / 2 * wobble, y: r.midY + sin(a) * r.height / 2 * wobble)
            if s == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
        }
        ctx.strokePath()
        ctx.restoreGState()
    }
}
