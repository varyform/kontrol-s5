import CoreGraphics
import Foundation

extension PageRenderer {
    /// The 16 VGA text colours this layout uses.
    enum VGA {
        static let black = RGB(0, 0, 0), blue = RGB(0, 0, 170), cyan = RGB(0, 170, 170), grey = RGB(170, 170, 170)
        static let brightCyan = RGB(85, 255, 255), white = RGB(255, 255, 255), yellow = RGB(255, 255, 85)
        /// Light blue is left out: it doesn't read on the blue background.
        static let bright = [RGB(255, 85, 85), RGB(85, 255, 85), RGB(255, 255, 85), RGB(255, 85, 255),
                             RGB(85, 255, 255), RGB(255, 255, 255), RGB(170, 85, 0)]

        /// The nearest bright text colour, for cue colours.
        static func nearest(_ c: RGB) -> RGB {
            func d(_ a: RGB) -> Int {
                let r = Int(a.r) - Int(c.r), g = Int(a.g) - Int(c.g), b = Int(a.b) - Int(c.b)
                return r * r + g * g + b * b
            }
            return bright.min { d($0) < d($1) }!
        }
    }

    /// Norton/Volkov Commander, Far Manager: a 60x17 text screen of 8x16
    /// cells. Pad modes as the menu bar, a double-line panel listing the pads
    /// as files beside an info column, position and level as shaded bars, a
    /// command line, and the S5's screen buttons as the function-key bar.
    static func drawCommander(_ p: Page, _ c: Canvas) {
        let ctx = c.ctx
        let cols = 60
        // Monospaced, sized so one character is one 8-pixel cell.
        let size = 8 / c.width("0", 1, weight: .bold)
        func cell(_ col: Int, _ row: Int, _ w: Int = 1, _ h: Int = 1) -> CGRect {
            CGRect(x: col * 8, y: row * 16, width: w * 8, height: h * 16)
        }
        func fill(_ r: CGRect, _ color: RGB) {
            ctx.setFillColor(Canvas.color(color))
            ctx.fill(r)
        }
        func put(_ s: String, _ col: Int, _ row: Int, _ fg: RGB, _ bg: RGB? = nil) {
            if let bg { fill(cell(col, row, s.count), bg) }
            for (k, ch) in s.enumerated() where ch != " " {
                c.text(String(ch), Double((col + k) * 8) + 4, Double(row * 16) + 12 - size * 0.72, size, fg, .center,
                       weight: .bold, shadow: false)
            }
        }
        func hline(_ x0: Double, _ x1: Double, _ y: Double, _ color: RGB) { fill(CGRect(x: x0, y: y, width: x1 - x0 + 1, height: 1), color) }
        func vline(_ x: Double, _ y0: Double, _ y1: Double, _ color: RGB) { fill(CGRect(x: x, y: y0, width: 1, height: y1 - y0 + 1), color) }
        /// ░: a quarter of the pixels lit.
        func shaded(_ r: CGRect, _ color: RGB) {
            ctx.setFillColor(Canvas.color(color))
            for y in stride(from: r.minY, to: r.maxY, by: 2) {
                for x in stride(from: r.minX + (Int(y) % 4 == 0 ? 0 : 1), to: r.maxX, by: 2) { ctx.fill(CGRect(x: x, y: y, width: 1, height: 1)) }
            }
        }
        let letter = ["A", "B", "C", "D"][p.deck - 1]
        let line = VGA.brightCyan

        // Menu bar: the pad modes.
        fill(cell(0, 0, cols), VGA.cyan)
        var col = 2
        for (mode, name) in [(PadMode.hotcue, "Hotcue"), (.sections, "Phrases"), (.loop, "Loop"), (.stems, "Stems"), (.sampler, "Sampler")] {
            let on = p.mode == mode
            put(" \(name) ", col - 1, 0, on ? VGA.white : VGA.black, on ? VGA.black : nil)
            col += name.count + 3
        }
        put("Deck \(letter)", cols - 8, 0, VGA.black)

        // The panel: a double-line frame from row 1 to 14.
        let x0 = 4.0, x1 = Double(cols - 1) * 8 + 4, y0 = 16 + 8.0, y1 = 14 * 16 + 8.0
        for d in [-2.0, 2.0] {
            hline(x0 + d, x1 - d, y0 + d, line)
            hline(x0 + d, x1 - d, y1 - d, line)
            vline(x0 + d, y0 + d, y1 - d, line)
            vline(x1 - d, y0 + d, y1 - d, line)
        }
        let split = 29, rule = 11
        vline(Double(split * 8 + 4), y0 + 2, Double(rule * 16 + 8), line)
        hline(x0 + 2, x1 - 2, Double(rule * 16 + 8), line)
        let title = " \(letter):\\DJAY\\\(modeName(p)) "
        put(title, (cols - title.count) / 2, 1, p.playing ? VGA.black : line, p.playing ? VGA.cyan : VGA.blue)
        if p.neuralMix { put(" NM ", cols - 7, 1, VGA.black, VGA.yellow) }
        put("Name", (1 + split - 4) / 2 + 1, 2, VGA.yellow)
        put("Info", split + (cols - split - 4) / 2, 2, VGA.yellow)

        // The pads as files: name, then <SET> or <ON> where the size goes.
        let cueModes = p.colourPads
        for (k, pad) in p.pads.enumerated() {
            let name = p.mode == .hotcue ? "CUE \(pad.label)" : pad.label.uppercased()
            let color = pad.on ? VGA.nearest(pad.color) : VGA.cyan
            put(String(name.prefix(18)), 2, 3 + k, color)
            if pad.on { put(cueModes ? "<SET>" : " <ON>", split - 6, 3 + k, color) }
        }

        // Info: name on the left, value on the right.
        func info(_ row: Int, _ name: String, _ value: String, _ color: RGB = VGA.white) {
            put(name, split + 2, row, line)
            put(value, cols - 2 - value.count, row, color)
        }
        info(3, "Key", p.key ?? "--", p.keyColor.map(VGA.nearest) ?? VGA.white)
        info(4, "Tempo", p.tempo.map { String(format: "%+.1f%%", $0.percent) } ?? "--")
        // With djay's track, the time left and the artist take the range's and FX parameters' rows.
        let track = p.track
        if let (left, color) = timeLeft(track, VGA.white, warning: VGA.yellow, red: VGA.bright[0]) {
            info(5, "Left", left, color)
        } else {
            info(5, "Range", p.tempo.map { "\u{B1}\($0.range)%" } ?? "--")
        }
        info(6, "Loop", p.loopSize.map { "\($0) beats" } ?? "off", p.looping ? VGA.yellow : VGA.white)
        put("FX", split + 2, 7, line)
        for k in 0..<3 {
            let on = p.fxSlots[k]
            put(on ? "[\(k + 1)]" : "[ ]", cols - 11 + k * 3, 7, on ? (p.fx ? VGA.yellow : VGA.grey) : VGA.cyan)
        }
        if let mix = p.wetDry { put(mix, cols - 12 - mix.count, 7, VGA.white) }
        info(8, "Sync", p.master ? "MASTER" : p.synced ? "on" : "off", p.master || p.synced ? VGA.yellow : VGA.white)
        info(9, "State", p.loaded == false ? "NO TRACK" : p.playing ? "PLAYING" : "PAUSED", p.playing ? VGA.yellow : VGA.white)
        // Where the S5's FX knobs put each slot's parameter (the Shift
        // button's own light shows Shift).
        if let track {
            let room = cols - 2 - (split + 2) - 8
            info(10, "Artist", track.artist.count > room ? track.artist.prefix(room - 1) + "…" : track.artist)
        } else {
            info(10, "Params", p.fxParameters.map { $0.map { "\(Int(($0 * 100).rounded()))" } ?? "--" }.joined(separator: " "))
        }

        // Position and level as shaded bars: █ done, ░ to go.
        let barCol = 7, barWidth = cols - 2 - barCol - 5
        for (row, name, f, suffix) in [(12, "Pos", p.progress ?? 0, p.progress.map { "\(Int($0 * 100))%" } ?? "--"),
                                       (13, "Lvl", Double(p.meter) / 127, "")] {
            put(name, 2, row, line)
            let lit = Int((f * Double(barWidth)).rounded())
            fill(cell(barCol, row, lit), row == 13 && f > 0.9 ? VGA.yellow : line)
            shaded(cell(barCol + lit, row, barWidth - lit), VGA.cyan)
            put(suffix, cols - 2 - suffix.count, row, VGA.white)
        }

        // Command line.
        fill(cell(0, 15, cols), VGA.black)
        let prompt = "\(letter):\\DJAY>"
        var command = p.loaded == false ? "" : p.playing ? "play" : "pause"
        if let track, !command.isEmpty {
            let room = cols - 1 - prompt.count - command.count - 3
            command += " \"\(track.title.count > room ? track.title.prefix(room - 1) + "…" : track.title)\""
        }
        put(prompt, 0, 15, VGA.grey)
        put(command, prompt.count, 15, VGA.grey)
        fill(CGRect(x: (prompt.count + command.count) * 8, y: 15 * 16 + 13, width: 8, height: 2), VGA.grey)

        // Function keys: the screen buttons, left column then right.
        fill(cell(0, 16, cols), VGA.black)
        let keys = [p.deck % 2 == 1 ? "Theme" : "Dim", "Prev", "Next", "Phrase", "Lib", "Jump-", "Jump+", "Loop"]
        for (k, name) in keys.enumerated() {
            let at = k * 7 + (k > 0 ? 1 : 0) * min(k, 4) / 4
            put("\(k + 1)", at, 16, VGA.white)
            put(name.padding(toLength: 6, withPad: " ", startingAt: 0), at + 1, 16, VGA.black, VGA.cyan)
        }
    }
}
