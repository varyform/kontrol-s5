import CoreGraphics
import Foundation

extension PageRenderer {
    /// A Swiss poster: the whole screen in the key's colour, the key too big
    /// to fit, the state running down the edge, the pads as numbered blocks.
    static func drawPoster(_ p: Page, _ c: Canvas) {
        let black = RGB(17, 17, 17), white = RGB(255, 255, 255)
        let ground = p.keyColor ?? RGB(226, 226, 222)
        c.fill(CGRect(x: 0, y: 0, width: 480, height: 272), ground)
        // Light key colours (yellow, mint) take black where white would vanish.
        let accent = Canvas.ink(on: ground).r < 128 ? black : white

        c.text(p.key ?? "--", -12, -30, 210, black, weight: .bold, shadow: false, kern: -6)
        c.rotated(90, about: 474, 8) {
            c.text(stateWord(p), 474, 8, 40, accent, weight: .bold, shadow: false)
        }

        // Deck, tempo, loop, FX: small label, big figure.
        let blocks: [(String, String, Bool)] = [
            ("Deck", ["A", "B", "C", "D"][p.deck - 1], false),
            (p.tempo.map { "Tempo ±\($0.range)" } ?? "Tempo", p.tempo.map { String(format: "%+.1f", $0.percent) } ?? "--", false),
            ("Loop", (p.loopSize ?? "--") + (p.looping ? " ●" : ""), p.looping),
            (fxList(p).map { "FX \($0), dry/wet" } ?? "FX", fxList(p) == nil ? "off" : p.wetDry.map { String($0.dropLast()) } ?? "--", false),
        ]
        for (k, (label, value, hot)) in blocks.enumerated() {
            let y = 14 + Double(k) * 36
            c.text(label, 318, y, 9, black, shadow: false)
            c.text(value, 318, y + 12, 20, hot ? accent : black, weight: .bold, shadow: false)
        }

        // Tags, then the track's position as a rule.
        var x = 14.0
        for (tag, bg, fg) in [(p.master ? "MASTER" : p.synced ? "SYNC" : nil, black, ground), (p.neuralMix ? "NM" : nil, white, black),
                              (p.shift ? "SHIFT" : nil, white, black)] {
            guard let tag else { continue }
            let w = c.width(tag, 11, weight: .bold, kern: 0.5) + 12
            c.fill(CGRect(x: x, y: 152, width: w, height: 15), bg)
            c.text(tag, x + 6, 155.5, 11, fg, weight: .bold, shadow: false, kern: 0.5)
            x += w + 6
        }
        if let track = p.track {
            // The poster's small print: what's on and who by, and how long it runs.
            var right = 430.0
            if let (left, color) = timeLeft(track, black, warning: black, red: black) {
                c.text(left, right, 155.5, 11, color, .right, weight: .bold, shadow: false)
                right -= c.width(left, 11, weight: .bold) + 12
            }
            let title = c.clip(track.title, 11, right - x, weight: .bold)
            c.text(title, x, 155.5, 11, black, weight: .bold, shadow: false)
            let after = x + c.width(title, 11, weight: .bold) + 8
            if right - after > 30 { c.text(c.clip(track.artist, 11, right - after), after, 155.5, 11, black, shadow: false) }
        } else {
            c.text(modeName(p), x, 155.5, 11, black, weight: .bold, shadow: false, kern: 0.5)
        }
        c.fill(CGRect(x: 14, y: 180, width: 416, height: 2), black)
        let dot = 14 + 416 * (p.progress ?? 0)
        c.circle(dot, 181, 7, black)
        c.circle(dot, 181, 5, white)

        // The level as a black column on the right.
        let level = Double(p.meter) / 127
        c.fill(CGRect(x: 434, y: 30, width: 6, height: 150), black, alpha: 0.2)
        c.fill(CGRect(x: 434, y: 30 + 150 * (1 - level), width: 6, height: 150 * level), black)

        // Pads: eight blocks in a row, filled with their colour once set.
        let w = (452 - 28) / 8.0
        for (k, pad) in p.pads.enumerated() {
            let r = CGRect(x: 14 + Double(k) * (w + 4), y: 198, width: w, height: 62)
            if pad.on { c.fill(r, pad.color) }
            c.stroke(r, black, width: 2)
            let ink = pad.on ? Canvas.ink(on: pad.color) : black
            c.text("\(k + 1)", r.minX + 5, r.maxY - 5 - 26 * 0.72, 26, ink, weight: .bold, shadow: false)
            // Hotcues are numbered, unless djay's feed named them.
            if p.mode != .hotcue || Int(pad.label) == nil {
                let label = pad.short ?? pad.label
                c.text(label, r.minX + 5, r.minY + 6, c.fit(label, 8, w - 10), ink, weight: .bold, shadow: false)
            }
        }
    }
}
