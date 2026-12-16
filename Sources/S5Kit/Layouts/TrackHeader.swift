import CoreGraphics
import Foundation

extension PageRenderer {
    /// The tiles layout's header with djay's track: the cover (the deck
    /// letter on it), title and artist, play state and tags, the key, and the
    /// time left, amber in the last 30 seconds and red in the last 15.
    /// `extra` tags go after the usual ones.
    static func drawTrackHeader(_ p: Page, _ track: Track, _ c: Canvas, extra: [(String, RGB)] = []) {
        let t = c.theme, radius = t.radius > 0 ? Double(t.radius) : 0, letter = ["A", "B", "C", "D"][p.deck - 1]
        if let art = track.art {
            c.image(art.image, CGRect(x: 0, y: 0, width: 64, height: 64), radius: radius)
            c.box(42, 42, 22, 22, Palette.deck(p.deck), radius: radius / 2, solid: true)
            c.text(letter, 53, 45.5, 17, Palette.background, .center, weight: .bold, shadow: false)
        } else {
            c.box(0, 0, 64, 64, Palette.deck(p.deck), radius: radius, solid: true)
            c.text(letter, 32, 8, 56, Palette.background, .center, weight: .bold, shadow: false)
        }

        let key = p.key ?? "--", keyWidth = c.width(key, 32, weight: .semibold)
        c.text(key, 470, 6, 32, p.keyColor ?? t.text, .right, weight: .semibold)
        if let (left, color) = timeLeft(track, t.text, warning: t.warning) {
            c.text(left, 470, 44, 15, color, .right, weight: .semibold)
        }

        let room = 470 - max(keyWidth, 50) - 14 - 76
        c.text(c.clip(track.title, 19, room, weight: .semibold), 76, 6, 19, t.text, weight: .semibold)
        c.text(c.clip(track.artist, 14, room), 76, 29, 14, t.muted)
        // Play state as an icon of fixed width, so pre-trigger's fast blink
        // doesn't shift the tags after it.
        // The tags' capitals are about 0.72 of their size tall, from their top.
        playState(p.playing, 76, 48, 12 * 0.72, p.playing ? t.positive : t.muted, c)
        var tags: [(String, RGB)] = []
        if p.master { tags.append(("MASTER", t.warning)) } else if p.synced { tags.append(("SYNC", t.positive)) }
        if p.neuralMix { tags.append(("NM", t.positive)) }
        if p.shift { tags.append(("SHIFT", t.warning)) }
        tags += extra
        var x = 76.0 + 9 + 10
        for (tag, color) in tags {
            c.text(tag, x, 48, 12, color, weight: .semibold)
            x += c.width(tag, 12, weight: .semibold) + 12
        }
    }

    /// The time left as "-3:47" in `color`, amber (`warning`) in the last 30
    /// seconds and red in the last 15; nil until djay sends the length.
    static func timeLeft(_ track: Track?, _ color: RGB, warning: RGB, red: RGB = Palette.red,
                         format: (Int) -> String = { Track.clock($0, minus: true) }) -> (String, RGB)? {
        guard let left = track?.remaining else { return nil }
        return (format(left), left <= 15 ? red : left <= 30 ? warning : color)
    }

    /// Along the line above the pads: the section playing, and the next one
    /// with the bars (or, in the last bar, beats) until it, in its colour.
    static func drawSections(_ track: Track, _ c: Canvas, y: Double, right: Double) {
        let t = c.theme
        var x = right
        if let next = track.next, let beats = track.beatsToNext {
            let count = beats > 4 ? "\((beats + 3) / 4) BARS" : beats == 1 ? "1 BEAT" : "\(beats) BEATS"
            let color = beats <= 16 ? Canvas.shade(next.color, 0.25) : t.text
            c.text(count, x, y, 13, color, .right, weight: .bold)
            x -= c.width(count, 13, weight: .bold) + 5
            let name = (next.name.isEmpty ? "NEXT CUE" : next.name.uppercased()) + " IN"
            c.text(name, x, y, 13, t.muted, .right, weight: .semibold)
            x -= c.width(name, 13, weight: .semibold) + 14
        }
        if let now = track.section, !now.name.isEmpty {
            c.text(now.name.uppercased(), x, y, 13, now.color, .right, weight: .bold)
        }
    }

    /// djay's whole-track waveform in `r`: the part played dimmed, the
    /// playhead, and a tick in each cue's colour where it sits.
    static func drawOverview(_ track: Track, _ c: Canvas, _ r: CGRect) {
        c.fill(r, RGB(0, 0, 0), alpha: 0.55, radius: 2)
        if let wave = track.overview { c.image(wave.image, r, radius: 2) }
        let x = r.minX + r.width * (track.progress ?? 0)
        c.fill(CGRect(x: r.minX, y: r.minY, width: x - r.minX, height: r.height), RGB(0, 0, 0), alpha: 0.5)
        for mark in track.marks {
            let mx = (r.minX + r.width * mark.at).rounded()
            c.fill(CGRect(x: mx - 1, y: r.minY, width: 2, height: 5), mark.color)
        }
        c.fill(CGRect(x: x.rounded() - 1, y: r.minY - 2, width: 2, height: r.height + 4), RGB(255, 255, 255))
    }

    /// ▶ playing or ❚❚ paused, `size` square with its top-left at (x, y).
    static func playState(_ playing: Bool, _ x: Double, _ y: Double, _ size: Double, _ color: RGB, _ c: Canvas) {
        let ctx = c.ctx
        ctx.saveGState()
        ctx.setFillColor(Canvas.color(color))
        if playing {
            ctx.move(to: CGPoint(x: x + size * 0.1, y: y))
            ctx.addLine(to: CGPoint(x: x + size, y: y + size / 2))
            ctx.addLine(to: CGPoint(x: x + size * 0.1, y: y + size))
            ctx.closePath()
            ctx.fillPath()
        } else {
            let bar = size * 0.32
            ctx.fill(CGRect(x: x + size * 0.1, y: y, width: bar, height: size))
            ctx.fill(CGRect(x: x + size * 0.9 - bar, y: y, width: bar, height: size))
        }
        ctx.restoreGState()
    }
}
