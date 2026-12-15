import CoreGraphics
import Foundation

extension PageRenderer {
    /// The Waveform theme: the track header (tempo, loop and FX among its
    /// tags), djay's detailed waveform scrolling past a centre playhead with
    /// beat lines and cues, the overview, the section countdown and the pads.
    static func drawWaveformLayout(_ p: Page, _ track: Track, _ wave: Wave, _ c: Canvas) {
        let t = c.theme
        var extra: [(String, RGB)] = []
        if let tempo = p.tempo { extra.append((String(format: "%+.1f%%", tempo.percent), t.text)) }
        if let loop = p.loopSize { extra.append(("LOOP \(loop)", p.looping ? t.positive : t.muted)) }
        if p.fx {
            let on = p.fxSlots.indices.filter { p.fxSlots[$0] }.map { "\($0 + 1)" }
            extra.append(("FX " + (on.isEmpty ? "–" : on.joined(separator: "·")), t.positive))
        }
        drawTrackHeader(p, track, c, extra: extra)
        drawWave(wave, at: track.wavePoint ?? 0, c, CGRect(x: 0, y: 68, width: Double(Pixels.width), height: 72))
        drawOverview(track, c, CGRect(x: 4, y: 145, width: Double(Pixels.width) - 8, height: 13))
        c.text(modeName(p), 6, 163, 13, t.muted)
        drawSections(track, c, y: 163, right: 474)
        drawPads(p, c)
    }

    /// Five points to a pixel: about 7.6 seconds across the screen.
    static let pointsPerPixel = 5

    /// The waveform around point `centre`: each column the tallest of its
    /// points in their average colour, the part played a little darker, a
    /// line on each beat (brighter on the bar), cues in their colours and the
    /// playhead down the middle.
    static func drawWave(_ wave: Wave, at centre: Int, _ c: Canvas, _ r: CGRect) {
        let ctx = c.ctx, mid = r.midY, half = r.height / 2 - 2, w = Int(r.width), ppp = pointsPerPixel
        c.fill(r, RGB(0, 0, 0), alpha: 0.6)
        func x(_ point: Double) -> Double { r.minX + Double(w / 2) + ((point - Double(centre)) / Double(ppp)).rounded() }
        // Columns hold fixed runs of points (multiples of five from the track's
        // start), so the picture moves whole pixels as one instead of each
        // column's points changing as the playhead moves, which shimmered.
        let shift = Int((Double(centre % ppp) / Double(ppp)).rounded()), base = centre - centre % ppp
        for col in 0..<w {
            let first = base + (col - w / 2 + shift) * ppp
            var tallest: UInt8 = 0, sum = (0, 0, 0), n = 0
            for i in first..<first + ppp {
                guard let pt = wave.point(i) else { continue }
                tallest = max(tallest, pt.height)
                sum = (sum.0 + Int(pt.color.r), sum.1 + Int(pt.color.g), sum.2 + Int(pt.color.b))
                n += 1
            }
            guard n > 0 else { continue }
            let color = RGB(UInt8(sum.0 / n), UInt8(sum.1 / n), UInt8(sum.2 / n))
            let h = max(1, half * Double(tallest) / 255)
            ctx.setFillColor(Canvas.color(Canvas.shade(color, col < w / 2 ? -0.35 : 0.1)))
            ctx.fill(CGRect(x: r.minX + Double(col), y: mid - h, width: 1, height: h * 2))
        }
        // Beat lines between the grid's anchors, which come every bar.
        for (a, b) in zip(wave.beats, wave.beats.dropFirst()) where b.beat > a.beat {
            let step = (b.point - a.point) / Double(b.beat - a.beat)
            for k in 0..<(b.beat - a.beat) {
                let bx = x(a.point + Double(k) * step)
                guard bx >= r.minX, bx < r.maxX else { continue }
                let bar = (a.beat + k) % 4 == 0
                c.fill(CGRect(x: bx.rounded(), y: r.minY, width: 1, height: r.height), RGB(255, 255, 255), alpha: bar ? 0.35 : 0.12)
            }
        }
        for cue in wave.cues {
            let cx = x(cue.point).rounded()
            guard cx >= r.minX, cx < r.maxX else { continue }
            c.fill(CGRect(x: cx - 1, y: r.minY, width: 2, height: r.height), cue.color)
            ctx.setFillColor(Canvas.color(cue.color))
            ctx.move(to: CGPoint(x: cx - 6, y: r.minY))
            ctx.addLine(to: CGPoint(x: cx + 6, y: r.minY))
            ctx.addLine(to: CGPoint(x: cx, y: r.minY + 7))
            ctx.closePath()
            ctx.fillPath()
        }
        c.fill(CGRect(x: r.minX + Double(w / 2) - 1, y: r.minY, width: 2, height: r.height), RGB(255, 255, 255))
    }
}
