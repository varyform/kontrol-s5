import CoreGraphics
import Foundation

extension PageRenderer {
    /// A split-flap board: the state and key as flaps up top, the pads as
    /// eight departures, tempo, loop and FX along the bottom.
    static func drawDepartures(_ p: Page, _ c: Canvas) {
        let t = c.theme
        let tile = RGB(29, 29, 31), rule = RGB(42, 42, 46), dimmed = RGB(91, 91, 98)
        let cyan = RGB(127, 214, 255)

        // Header: the deck letter on an amber flap, the state, the key as the gate.
        let letter = ["A", "B", "C", "D"][p.deck - 1]
        let lw = flap(letter, 10, 8, 26, RGB(11, 11, 12), c, tile: t.text)
        let x0 = 10 + lw + 10
        let key = p.key ?? "--"
        let tags = [(p.master ? "MASTER" : p.synced ? "SYNC" : nil, t.text), (p.neuralMix ? "NM" : nil, cyan),
                    (p.shift ? "SHIFT" : nil, t.warning)].compactMap { tag, color in tag.map { ($0, color) } }
        var x = x0
        if let track = p.track {
            // djay's track as the destination: the title on the flaps, in
            // green while it plays; the artist and the time left above.
            let small = [(track.artist.uppercased(), t.muted)] + (timeLeft(track, t.text, warning: t.warning, format: {
                "DEPARTS IN " + Track.clock($0)
            }).map { [($0.0, $0.1)] } ?? [])
            var sx = x0
            for (k, (s, color)) in small.enumerated() {
                let s = k == 0 ? c.clip(s, 8, 250) + " · " : s
                c.text(s, sx, 10, 8, color, shadow: false, kern: 2)
                sx += c.width(s, 8, kern: 2)
            }
            let tagsW = tags.reduce(0) { $0 + flapWidth($1.0, 11, c) + 6 }
            let room = Int((470 - flapWidth(key, 24, c) - 12 - x0 - tagsW) / tileWidth(12, c))
            let title = track.title.uppercased()
            x += flap(title.count > room ? title.prefix(room - 1) + "…" : title, x0, 22, 12,
                      p.playing ? t.positive : t.text, c) + 6
        } else {
            c.text("DEPARTURES · DECK \(letter) · \(modeName(p))", x0, 10, 8, t.muted, shadow: false, kern: 2)
            x += flap(stateWord(p), x0, 21, 14, p.playing ? t.positive : p.loaded == false ? t.muted : t.text, c) + 6
        }
        for (tag, color) in tags { x += flap(tag, x, 24, 11, color, c) + 6 }
        c.text("GATE", 470, 10, 8, t.muted, .right, shadow: false, kern: 2)
        _ = flap(key, 470 - flapWidth(key, 24, c), 18, 24, p.keyColor ?? t.text, c)

        // The board.
        let cols = (no: 10.0, name: 42.0, line: 314.0, status: 374.0)
        for (label, x) in [("NO", cols.no), ("DESTINATION", cols.name), ("LINE", cols.line), ("STATUS", cols.status)] {
            c.text(label, x, 48, 7.5, t.muted, shadow: false, kern: 1.5)
        }
        c.fill(CGRect(x: 10, y: 57, width: 460, height: 1), rule)
        let cues = cueMode(p)
        for (k, pad) in p.pads.enumerated() {
            let y = 61 + Double(k) * 18
            _ = flap(String(format: "%02d", k + 1), cols.no, y, 11, t.text, c)
            _ = flap(padName(p, k), cols.name, y, 11, pad.on ? t.text : dimmed, c)
            c.fill(CGRect(x: cols.line, y: y + 2, width: 54, height: 10), pad.on ? pad.color : RGB(35, 35, 39), radius: 2)
            let status = cues ? (pad.on ? "ON TIME" : "CANCELLED") : (pad.on ? "BOARDING" : "SCHEDULED")
            _ = flap(status, cols.status, y, 11, pad.on ? t.positive : cues ? t.warning : dimmed, c)
        }

        // Tempo, loop, FX, then the level as a dotted bar.
        let size = 9.0, y = 210.0
        x = c.runs([("TEMPO ", t.muted, .medium), (tempoText(p), t.text, .bold),
                    (p.tempo.map { " ±\($0.range)" } ?? "", t.muted, .medium)], 10, y, size) + 12
        x = c.runs([("LOOP ", t.muted, .medium)], x, y, size)
        let loop = p.loopSize ?? "--"
        let loopW = c.width(loop, size, weight: .bold)
        if p.looping { c.fill(CGRect(x: x - 2, y: y - 3, width: loopW + 4, height: size + 4), t.text) }
        x = c.runs([(loop, p.looping ? RGB(11, 11, 12) : t.text, .bold)], x, y, size) + 12
        x = c.runs([("FX ", t.muted, .medium), (fxList(p) ?? "off", p.fx ? t.text : t.muted, .bold)]
                   + (p.wetDry.map { [(" D/W ", t.muted, .medium), ($0, t.text, .bold)] } ?? []), x, y, size) + 12
        let dots = Int((470 - x) / 5), lit = Int((Double(p.meter) / 127 * Double(dots)).rounded())
        for k in 0..<max(0, dots) {
            c.fill(CGRect(x: x + Double(k) * 5, y: y, width: 3, height: 6),
                   k < lit ? (Double(k) / Double(dots) > 0.9 ? t.warning : t.text) : rule)
        }

        // Track position along the very bottom.
        c.fill(CGRect(x: 0, y: 266, width: 480, height: 6), rule)
        c.fill(CGRect(x: 0, y: 266, width: 480 * (p.progress ?? 0), height: 6), t.text)
    }

    private static func tileWidth(_ size: Double, _ c: Canvas) -> Double { (c.width("0", size, weight: .bold) + size * 0.18).rounded() }

    private static func flapWidth(_ s: String, _ size: Double, _ c: Canvas) -> Double {
        Double(s.count) * tileWidth(size, c) + 2
    }

    /// One character per flap tile, each split across the middle; returns the width.
    @discardableResult
    private static func flap(_ s: String, _ x: Double, _ y: Double, _ size: Double, _ color: RGB, _ c: Canvas,
                             tile: RGB = RGB(29, 29, 31)) -> Double {
        let cw = tileWidth(size, c), h = (size * 1.3).rounded()
        for (k, ch) in s.enumerated() {
            let r = CGRect(x: x + 1 + Double(k) * cw, y: y, width: cw - 1, height: h)
            c.fill(r, tile, radius: 1)
            guard ch != " " else { continue }
            c.text(String(ch), r.midX, y + h / 2 - size * 0.36, size, color, .center, weight: .bold, shadow: false)
        }
        c.fill(CGRect(x: x + 1, y: y + (h / 2).rounded(), width: Double(s.count) * cw, height: 1), RGB(0, 0, 0), alpha: 0.5)
        return flapWidth(s, size, c)
    }
}
