import AppKit
import CoreGraphics
import CoreText
import Foundation

/// An RGBA8 image the size of one S5 screen.
public struct Pixels: Equatable, Sendable {
    public static let width = S5Layout.screenWidth
    public static let height = S5Layout.screenHeight
    public var rgba: [UInt8]

    public init(rgba: [UInt8]) { self.rgba = rgba }

    /// Darkened to `factor` (0...1), for the brightness setting.
    public func dimmed(by factor: Double) -> Pixels {
        guard factor < 1 else { return self }
        let k = UInt16(max(0, min(1, factor)) * 256)
        var out = rgba
        for i in out.indices where i % 4 != 3 { out[i] = UInt8((UInt16(out[i]) * k) >> 8) }
        return Pixels(rgba: out)
    }

    public static func filled(_ c: RGB) -> Pixels {
        var px = [UInt8](repeating: 255, count: width * height * 4)
        for i in stride(from: 0, to: px.count, by: 4) { (px[i], px[i + 1], px[i + 2]) = (c.r, c.g, c.b) }
        return Pixels(rgba: px)
    }
}

/// Draws a deck page with CoreGraphics, top-left origin.
public enum PageRenderer {
    /// `time` (seconds) moves animated themes (`Theme.frameRate`); others ignore it.
    public static func render(_ p: Page, theme: Theme = .classic, time: Double = 0) -> Pixels {
        let w = Pixels.width, h = Pixels.height
        var px = theme.layout == .matrix ? MatrixRain.pixels(deck: p.deck, time: time, dimAbove: 170)
            : Backgrounds.shared.pixels(for: theme)
        px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
            draw(p, Canvas(ctx: ctx, theme: theme, time: time))
        }
        return Pixels(rgba: px)
    }

    private static func draw(_ p: Page, _ c: Canvas) {
        switch c.theme.layout {
        case .orbit: return drawOrbit(p, c)
        case .radio: return drawRadio(p, c)
        case .spec: return drawSpec(p, c)
        case .commander: return drawCommander(p, c)
        case .matrix: return drawMatrix(p, c)
        case .drummer: return drawDrummerLayout(p, c)
        case .tiles: break
        }
        let t = c.theme
        let W = Pixels.width

        // Header: deck letter, transport state, sync tags, key.
        c.box(0, 0, 64, 64, Palette.deck(p.deck), radius: t.radius > 0 ? t.radius : 0, solid: true)
        c.text(["A", "B", "C", "D"][p.deck - 1], 32, 8, 56, Palette.background, .center, weight: .bold, shadow: false)
        let state: (String, RGB) = p.loaded == false ? ("NO TRACK", t.muted)
            : p.playing ? ("PLAYING", t.positive) : ("PAUSED", t.text)
        c.text(state.0, 78, 10, 26, state.1, weight: .semibold)
        var tags: [(String, RGB)] = []
        if p.master { tags.append(("MASTER", t.warning)) } else if p.synced { tags.append(("SYNC", t.positive)) }
        if p.shift { tags.append(("SHIFT", t.warning)) }
        var x = 78.0
        for (tag, color) in tags {
            c.text(tag, x, 42, 16, color)
            x += c.width(tag, 16) + 14
        }
        c.text(p.key ?? "--", 470, 8, 44, p.keyColor ?? t.text, .right, weight: .semibold)
        c.text("KEY", 470, 52, 11, t.muted, .right)

        // Level meter.
        c.meter(0, 68, W, 6, level: p.meter)

        // Tiles: tempo, loop, FX.
        let tiles: [(String, String, RGB, Bool)] = [
            (p.tempo.map { "TEMPO  ±\($0.range)%" } ?? "TEMPO",
             p.tempo.map { String(format: "%+.1f%%", $0.percent) } ?? "--", t.text, false),
            ("LOOP", p.loopSize ?? "--", t.positive, p.looping),
        ]
        for (k, (label, value, color, active)) in tiles.enumerated() {
            let x = 4 + k * 159
            c.panel(x, 82, 154, 74, active: active)
            c.text(label, Double(x) + 10, 90, 13, t.muted)
            c.text(value, Double(x) + 77, 112, c.fit(value, 40, 136), color, .center, weight: .semibold)
        }
        c.panel(322, 82, 154, 74, active: false)
        c.text("FX", 332, 90, 13, p.fx ? t.text : t.muted)
        if let mix = p.wetDry { c.text("D/W \(mix)", 466, 90, 13, t.muted, .right) }
        c.fxSlots(CGRect(x: 334, y: 110, width: 130, height: 36), p, on: t.positive, radius: Double(t.radius) / 2)

        // Pads: two rows of four, as on the hardware.
        c.text(modeName(p.mode), 6, 162, 13, t.muted)
        drawPads(p, c)
    }

    static func modeName(_ m: PadMode) -> String {
        switch m {
        case .hotcue: "HOTCUE"
        case .sections: "PHRASES"
        case .loop: "LOOP"
        case .stems: "STEMS"
        case .sampler: "SAMPLER"
        }
    }

    /// Two rows of four, as on the hardware.
    private static func drawPads(_ p: Page, _ c: Canvas) {
        for (k, pad) in p.pads.enumerated() {
            c.pad(4 + (k % 4) * 119, 180 + (k / 4) * 46, 114, 42, pad)
        }
    }

    // MARK: Orbit

    /// The deck as a platter: progress runs round its rim, the level fills an
    /// arc of ticks inside it. Tempo sits on a pitch-fader scale beside it.
    private static func drawOrbit(_ p: Page, _ c: Canvas) {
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

        // Centre: deck letter and pad mode.
        c.text(["A", "B", "C", "D"][p.deck - 1], cx, cy - 30, 50, Palette.deck(p.deck), .center, weight: .bold)
        c.text(modeName(p.mode), cx, cy + 28, 10, t.muted, .center, weight: .semibold)

        // Right column.
        let x0 = 186.0, x1 = 474.0
        let state: (String, RGB) = p.loaded == false ? ("NO TRACK", t.muted)
            : p.playing ? ("PLAYING", t.positive) : ("PAUSED", t.text)
        c.text(state.0, x0, 10, 22, state.1, weight: .bold)
        var tags: [(String, RGB)] = []
        if p.master { tags.append(("MASTER", t.warning)) } else if p.synced { tags.append(("SYNC", t.positive)) }
        if p.shift { tags.append(("SHIFT", RGB(255, 210, 90))) }
        var x = x0
        for (tag, color) in tags { x += c.pill(tag, x, 40, color) + 6 }
        c.text(p.key ?? "--", x1, 6, 40, p.keyColor ?? t.text, .right, weight: .semibold)
        c.text("KEY", x1, 50, 10, t.muted, .right, weight: .semibold)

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
        c.text("LOOP", x0 + 12, 143, 11, p.looping ? t.text : t.muted, weight: .semibold)
        c.text(p.loopSize ?? "--", x0 + chipW - 12, 136, 22, p.looping ? t.text : t.positive, .right, weight: .semibold)
        let fxLeft = x0 + chipW + 8
        c.panel(Int(fxLeft), 128, Int(chipW), 40, active: false)
        c.text("FX", fxLeft + 12, 143, 11, p.fx ? t.text : t.muted, weight: .semibold)
        c.fxSlots(CGRect(x: fxLeft + chipW - 12 - 80, y: 136, width: 80, height: 24), p, on: t.positive, radius: 6)

        drawPads(p, c)
    }
}

// MARK: - Commander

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
    fileprivate static func drawCommander(_ p: Page, _ c: Canvas) {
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
        let title = " \(letter):\\DJAY\\\(modeName(p.mode)) "
        put(title, (cols - title.count) / 2, 1, p.playing ? VGA.black : line, p.playing ? VGA.cyan : VGA.blue)
        put("Name", (1 + split - 4) / 2 + 1, 2, VGA.yellow)
        put("Info", split + (cols - split - 4) / 2, 2, VGA.yellow)

        // The pads as files: name, then <SET> or <ON> where the size goes.
        let cueModes = [PadMode.hotcue, .sections].contains(p.mode)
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
        info(5, "Range", p.tempo.map { "\u{B1}\($0.range)%" } ?? "--")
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
        info(10, "Params", p.fxParameters.map { $0.map { "\(Int(($0 * 100).rounded()))" } ?? "--" }.joined(separator: " "))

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
        let command = p.loaded == false ? "" : p.playing ? "play" : "pause"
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

// MARK: - Drummer

extension PageRenderer {
    static let skin = RGB(214, 160, 124), shirt = RGB(22, 22, 24), brass = RGB(206, 160, 70)
    static let chrome = (top: RGB(236, 236, 240), bottom: RGB(120, 120, 128))

    /// The studio wall: warm wooden boards with staggered black slats, lit
    /// from the middle. Drawn once (`Backgrounds.painted`).
    fileprivate static func drawStudioWall(_ c: Canvas) {
        let ctx = c.ctx
        let plank = 10.0
        for row in 0..<Int(272 / plank) + 1 {
            let y = Double(row) * plank
            let tone = Theme.noise(row, 0, seed: 41)
            ctx.setFillColor(Canvas.color(Theme.mix(RGB(168, 104, 52), RGB(220, 156, 90), tone)))
            ctx.fill(CGRect(x: 0, y: y, width: 480, height: plank))
            // Grain.
            for g in 0..<3 {
                ctx.setFillColor(CGColor(gray: 0, alpha: 0.08 + 0.06 * Theme.noise(row, g, seed: 42)))
                ctx.fill(CGRect(x: 0, y: y + 1 + Theme.noise(row, g, seed: 43) * (plank - 3), width: 480, height: 1))
            }
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.45))
            ctx.fill(CGRect(x: 0, y: y + plank - 1, width: 480, height: 1))
            // Black slats along the board.
            var x = Theme.noise(row, 1, seed: 47) * 80 - 40
            var k = 0
            while x < 480 {
                let length = 26 + Theme.noise(row, k, seed: 53) * 70
                if Theme.noise(row, k, seed: 59) < 0.5 {
                    ctx.setFillColor(Canvas.color(RGB(22, 16, 12)))
                    ctx.fill(CGRect(x: x, y: y + 2, width: length, height: plank - 4))
                }
                x += length + 8 + Theme.noise(row, k, seed: 61) * 60
                k += 1
            }
        }
        // Warm light in the middle, dark corners.
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [CGColor(srgbRed: 1, green: 0.85, blue: 0.6, alpha: 0.12), CGColor(gray: 0, alpha: 0.55)] as CFArray,
                           locations: [0, 1])!
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: 340, y: 70), startRadius: 0, endCenter: CGPoint(x: 340, y: 70), endRadius: 380,
                               options: [.drawsAfterEndLocation])
    }

    /// Info on the left, the drummer on the right, drums for pads below.
    fileprivate static func drawDrummerLayout(_ p: Page, _ c: Canvas) {
        let t = c.theme
        let ctx = c.ctx
        let level = Double(p.meter) / 127

        // Info panel.
        let panel = CGRect(x: 8, y: 8, width: 236, height: 158)
        ctx.saveGState()
        ctx.setAlpha(0.82)
        c.gradientBox(panel, top: t.panel.top, bottom: t.panel.bottom, border: t.panelBorder, radius: 10, highlight: true)
        ctx.restoreGState()
        c.text(["A", "B", "C", "D"][p.deck - 1], 20, 18, 40, t.text, weight: .bold)
        let state = p.loaded == false ? "NO TRACK" : p.playing ? "PLAYING" : "PAUSED"
        c.text(state, 58, 20, 15, p.playing ? t.positive : t.muted, weight: .bold)
        if p.master || p.synced { c.text(p.master ? "MASTER" : "SYNC", 58, 42, 11, t.warning, weight: .semibold) }
        c.text(p.key ?? "--", 232, 16, 34, p.keyColor ?? t.text, .right, weight: .bold)
        c.text("KEY", 232, 54, 9, t.muted, .right, weight: .semibold)
        let rows: [(String, String, Bool)] = [
            (p.tempo.map { "TEMPO \u{B1}\($0.range)%" } ?? "TEMPO", p.tempo.map { String(format: "%+.1f%%", $0.percent) } ?? "--", false),
            ("LOOP", p.loopSize ?? "--", p.looping),
        ]
        for (k, (name, value, hot)) in rows.enumerated() {
            let y = 72 + Double(k) * 24
            c.text(name, 20, y + 4, 10, t.muted, weight: .semibold)
            c.text(value, 232, y, 18, hot ? t.positive : t.text, .right, weight: .bold)
        }
        c.text("FX", 20, 124, 10, p.fx ? t.text : t.muted, weight: .semibold)
        c.fxSlots(CGRect(x: 52, y: 118, width: 84, height: 20), p, on: t.positive, radius: 4)
        if let mix = p.wetDry { c.text("D/W \(mix)", 232, 124, 10, t.muted, .right, weight: .semibold) }
        // YouTube's red progress bar.
        let bar = CGRect(x: 20, y: 150, width: 212, height: 4)
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.25))
        ctx.fill(bar)
        let done = bar.width * (p.progress ?? 0)
        let red = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                             colors: [Canvas.color(RGB(255, 0, 40)), Canvas.color(RGB(255, 40, 140))] as CFArray, locations: [0, 1])!
        ctx.saveGState()
        ctx.clip(to: CGRect(x: bar.minX, y: bar.minY, width: done, height: bar.height))
        ctx.drawLinearGradient(red, start: CGPoint(x: bar.minX, y: 0), end: CGPoint(x: bar.maxX, y: 0), options: [])
        ctx.restoreGState()
        if p.progress != nil {
            ctx.setFillColor(Canvas.color(RGB(255, 0, 40)))
            ctx.fillEllipse(in: CGRect(x: bar.minX + done - 5, y: bar.midY - 5, width: 10, height: 10))
        }

        drummer(c, cx: 366, level: p.playing ? level : level * 0.3, time: c.time)

        // Drums for pads.
        for (k, pad) in p.pads.enumerated() {
            c.drum(CGRect(x: 4 + (k % 4) * 119, y: 174 + (k / 4) * 49, width: 114, height: 46), pad,
                   latched: ![.hotcue, .sections].contains(p.mode))
        }
    }

    /// A tiny bearded drummer behind two toms, between two cymbals. How hard
    /// and fast he plays follows `level` (0...1); at rest he only breathes.
    fileprivate static func drummer(_ c: Canvas, cx: Double, level: Double, time: Double) {
        let ctx = c.ctx
        let effort = max(0, min(1, level))
        let rate = 1.5 + 5.5 * effort  // hits a second per hand
        let phase = time * rate * .pi
        let swing = 0.15 + 0.85 * effort
        // Each hand: 0 resting on the drum, 1 at the top of the swing.
        let lift = [abs(sin(phase)) * swing, abs(cos(phase)) * swing]
        let bob = sin(phase * 2) * 2 * effort + sin(time * 2) * 0.6
        let shoulderY = 98.0 + bob
        // Drawn at 1.2x, anchored at the bottom of the toms.
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: cx, y: 168)
        ctx.scaleBy(x: 1.2, y: 1.2)
        ctx.translateBy(x: -cx, y: -168)

        func shaped(_ fill: RGB, _ build: (CGMutablePath) -> Void) {
            let path = CGMutablePath()
            build(path)
            ctx.addPath(path)
            ctx.setFillColor(Canvas.color(fill))
            ctx.fillPath()
        }
        func ellipse(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ fill: RGB) {
            ctx.setFillColor(Canvas.color(fill))
            ctx.fillEllipse(in: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h))
        }

        // Cymbals, tilting more the harder they're hit.
        for (k, x) in [cx - 70, cx + 74].enumerated() {
            let y = k == 0 ? 92.0 : 80
            ctx.saveGState()
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: (k == 0 ? -0.18 : 0.16) + (lift[k] < 0.15 ? 0.08 * effort * (k == 0 ? -1 : 1) : 0))
            ctx.setFillColor(Canvas.color(RGB(60, 60, 64)))
            ctx.fill(CGRect(x: -1, y: 0, width: 2, height: 90))
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                               colors: [Canvas.color(RGB(244, 206, 120)), Canvas.color(brass), Canvas.color(RGB(120, 84, 30))] as CFArray,
                               locations: [0, 0.5, 1])!
            ctx.addEllipse(in: CGRect(x: -34, y: -5, width: 68, height: 10))
            ctx.clip()
            ctx.drawLinearGradient(g, start: CGPoint(x: -34, y: -5), end: CGPoint(x: 34, y: 5), options: [])
            ctx.restoreGState()
        }

        // Torso: black tee, red letters across the chest.
        shaped(shirt) { p in
            p.move(to: CGPoint(x: cx - 26, y: shoulderY))
            p.addLine(to: CGPoint(x: cx + 26, y: shoulderY))
            p.addLine(to: CGPoint(x: cx + 22, y: 150))
            p.addLine(to: CGPoint(x: cx - 22, y: 150))
            p.closeSubpath()
        }
        for k in 0..<3 {
            ctx.setFillColor(Canvas.color(k == 0 ? RGB(230, 60, 50) : RGB(235, 230, 220), 0.9))
            ctx.fill(CGRect(x: cx - 12, y: shoulderY + 12 + Double(k) * 6, width: k == 0 ? 6 : 22, height: 3))
            if k == 0 { ctx.fill(CGRect(x: cx - 5, y: shoulderY + 12, width: 17, height: 3)) }
        }

        // Head: face, big black beard, cap, headphones.
        let hy = 70 + bob
        ellipse(cx, hy, 24, 28, skin)
        shaped(RGB(18, 14, 12)) { p in
            p.move(to: CGPoint(x: cx - 12, y: hy - 1))
            p.addQuadCurve(to: CGPoint(x: cx, y: hy + 30), control: CGPoint(x: cx - 15, y: hy + 24))
            p.addQuadCurve(to: CGPoint(x: cx + 12, y: hy - 1), control: CGPoint(x: cx + 15, y: hy + 24))
            p.addQuadCurve(to: CGPoint(x: cx - 12, y: hy - 1), control: CGPoint(x: cx, y: hy + 7))
            p.closeSubpath()
        }
        ellipse(cx - 5, hy - 3, 2.5, 2.5, RGB(30, 20, 16))
        ellipse(cx + 5, hy - 3, 2.5, 2.5, RGB(30, 20, 16))
        shaped(RGB(14, 14, 16)) { p in
            p.addArc(center: CGPoint(x: cx, y: hy - 6), radius: 13, startAngle: .pi, endAngle: 0, clockwise: false)
            p.closeSubpath()
        }
        ctx.setFillColor(Canvas.color(RGB(14, 14, 16)))
        ctx.fill(CGRect(x: cx - 16, y: hy - 8, width: 30, height: 3))
        ctx.setFillColor(Canvas.color(RGB(235, 235, 235)))
        ctx.fill(CGRect(x: cx - 2, y: hy - 15, width: 4, height: 4))
        for side in [-1.0, 1.0] { ellipse(cx + side * 13, hy - 1, 7, 11, RGB(30, 30, 34)) }

        // Arms and sticks: shoulder, elbow out to the side, hand over the drum.
        for (k, side) in [-1.0, 1.0].enumerated() {
            let shoulder = CGPoint(x: cx + side * 23, y: shoulderY + 6)
            let up = lift[k]
            let hand = CGPoint(x: cx + side * (30 - 6 * up), y: 136 - 30 * up)
            let elbow = CGPoint(x: cx + side * 40, y: shoulderY + 26 - 8 * up)
            ctx.setStrokeColor(Canvas.color(skin))
            ctx.setLineCap(.round)
            ctx.setLineWidth(7)
            ctx.move(to: shoulder)
            ctx.addLine(to: elbow)
            ctx.addLine(to: hand)
            ctx.strokePath()
            // The stick points down at the drum, or up and out mid-swing.
            let angle = (side < 0 ? Double.pi * 0.62 : Double.pi * 0.38) - side * up * 1.6
            ctx.setStrokeColor(Canvas.color(RGB(236, 214, 170)))
            ctx.setLineWidth(2.5)
            ctx.move(to: hand)
            ctx.addLine(to: CGPoint(x: hand.x + cos(angle) * 34, y: hand.y + sin(angle) * 34 * (up > 0.5 ? -1 : 1)))
            ctx.strokePath()
            ellipse(hand.x, hand.y, 8, 8, skin)
        }

        // Two toms in front, their heads jumping on a hit.
        for (k, side) in [-1.0, 1.0].enumerated() {
            let x = cx + side * 28, top = 142.0
            let shell = CGRect(x: x - 26, y: top, width: 52, height: 26)
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                               colors: [Canvas.color(RGB(40, 120, 180)), Canvas.color(RGB(120, 60, 170)),
                                        Canvas.color(RGB(30, 150, 120))] as CFArray, locations: [0, 0.5, 1])!
            ctx.saveGState()
            ctx.clip(to: shell)
            ctx.drawLinearGradient(g, start: CGPoint(x: shell.minX, y: 0), end: CGPoint(x: shell.maxX, y: 0), options: [])
            ctx.restoreGState()
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.35))
            ctx.fill(CGRect(x: shell.minX, y: shell.minY + 6, width: shell.width, height: 14))
            let hit = lift[k] < 0.12 ? effort : 0
            ellipse(x, top, 54, 12 - 2 * hit, RGB(150, 150, 156))
            ellipse(x, top - hit, 50, 9, RGB(236, 220, 186))
        }
    }
}

// MARK: - Matrix

extension PageRenderer {
    /// Green code raining down black (`MatrixRain`, the background); over it
    /// the deck as a terminal readout, and the pads as bracketed slots.
    fileprivate static func drawMatrix(_ p: Page, _ c: Canvas) {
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
        c.text("STATUS: \(state)\(p.master ? "  //  MASTER" : p.synced ? "  //  SYNC" : "")", 10, 34, mono, p.playing ? green : dim,
               weight: .medium, shadow: false)

        // Terminal lines.
        let lines: [(String, String, Bool)] = [
            ("tempo", p.tempo.map { String(format: "%+.1f%%  [range \u{B1}%d]", $0.percent, $0.range) } ?? "--", false),
            ("loop", p.loopSize.map { "\($0)\(p.looping ? "  [ACTIVE]" : "")" } ?? "off", p.looping),
            ("fx", (0..<3).map { p.fxSlots[$0] ? "[\($0 + 1)]" : "[ ]" }.joined(separator: " ")
                + (p.wetDry.map { " d/w \($0)" } ?? "") + (p.fx ? "" : "  (bypassed)"),
             p.fx && p.fxSlots.contains(true)),
            ("mode", modeName(p.mode).lowercased(), false),
        ]
        for (k, (name, value, hot)) in lines.enumerated() {
            let y = 58 + Double(k) * 18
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

// MARK: - Spec

extension PageRenderer {
    /// A black instrument panel after spec-01: the display on top (state,
    /// thin numerals for key, tempo and loop, a dot grid for position and
    /// level), a "12 TABS"-style header, then two rows of keycaps.
    fileprivate static func drawSpec(_ p: Page, _ c: Canvas) {
        let t = c.theme
        let accent = t.positive
        let label = { (s: String, x: Double, y: Double, color: RGB, align: Canvas.Align) in
            c.text(s, x, y, 9, color, align, weight: .medium, kern: 1.8)
        }

        // The display.
        let panel = CGRect(x: 8, y: 8, width: 464, height: 140)
        c.gradientBox(panel, top: RGB(22, 22, 22), bottom: RGB(10, 10, 10), border: t.panelBorder, radius: 12, highlight: true)
        label("DECK \(["A", "B", "C", "D"][p.deck - 1])", 24, 22, t.muted, .left)
        label("FX", 120, 22, p.fx ? t.text : t.muted, .left)
        for k in 0..<3 {
            let on = p.fxSlots[k]
            c.ctx.setFillColor(Canvas.color(on ? (p.fx ? accent : RGB(150, 150, 146)) : RGB(46, 46, 46)))
            c.ctx.addPath(CGPath(roundedRect: CGRect(x: 144 + Double(k) * 19, y: 21, width: 16, height: 8),
                                 cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
            c.ctx.fillPath()
            if let v = p.fxParameters[k] {
                c.ctx.setFillColor(Canvas.color(RGB(70, 70, 70)))
                c.ctx.fill(CGRect(x: 144 + Double(k) * 19, y: 31, width: 16, height: 1.5))
                c.ctx.setFillColor(Canvas.color(on && p.fx ? accent : RGB(190, 190, 186)))
                c.ctx.fill(CGRect(x: 144 + Double(k) * 19, y: 31, width: 16 * v, height: 1.5))
            }
        }
        var right = 456.0
        let state = p.loaded == false ? "NO TRACK" : p.playing ? "PLAYING" : "PAUSED"
        label(state, right, 22, p.playing ? t.text : t.muted, .right)
        right -= c.width(state, 9, kern: 1.8) + 14
        if p.master || p.synced {
            label(p.master ? "MASTER" : "SYNC", right, 22, accent, .right)
        }

        // Key · tempo · loop in thin numerals, a soft glow like a lit display.
        let fields: [(String, String, Bool)] = [
            (p.key ?? "--", "KEY", false),
            (p.tempo.map { String(format: "%+.1f", $0.percent) } ?? "--", p.tempo.map { "TEMPO \u{B1}\($0.range)" } ?? "TEMPO", false),
            (p.loopSize ?? "--", "LOOP", p.looping),
        ]
        let size = 40.0, gap = 34.0
        var x = 24.0
        for (k, (value, name, lit)) in fields.enumerated() {
            if k > 0 {
                c.ctx.setFillColor(Canvas.color(t.muted))
                c.ctx.fillEllipse(in: CGRect(x: x - gap / 2 - 2.5, y: 58, width: 5, height: 5))
            }
            c.ctx.saveGState()
            c.ctx.setShadow(offset: .zero, blur: 7, color: Canvas.color(lit ? accent : RGB(255, 255, 255), 0.35))
            c.text(value, x, 44, size, lit ? accent : t.text, weight: .light, shadow: false)
            c.ctx.restoreGState()
            label(name, x + 1, 90, lit ? accent : t.muted, .left)
            x += max(c.width(value, size, weight: .light), c.width(name, 9, kern: 1.8)) + gap
        }

        // Dot grid: track position, then the level.
        let cols = 36, pitch = 11.0, dotSize = 8.0, gridX = 456 - Double(cols) * pitch + 3
        let rows: [(String, Int, Int?)] = [
            ("POS", Int(((p.progress ?? 0) * Double(cols)).rounded(.down)), p.progress.map { min(cols - 1, Int($0 * Double(cols))) }),
            ("LVL", Int((Double(p.meter) / 127 * Double(cols)).rounded()), nil),
        ]
        for (r, (name, filled, current)) in rows.enumerated() {
            let y = 112 + Double(r) * 13
            label(name, 24, y, t.muted, .left)
            for col in 0..<cols {
                let color: RGB = if col == current {
                    accent
                } else if col < filled {
                    r == 1 && col >= cols - 4 ? accent : RGB(150, 150, 146)
                } else {
                    RGB(46, 46, 46)
                }
                c.ctx.setFillColor(Canvas.color(color))
                c.ctx.addPath(CGPath(roundedRect: CGRect(x: gridX + Double(col) * pitch, y: y, width: dotSize, height: dotSize),
                                     cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
                c.ctx.fillPath()
            }
        }

        // Header: the deck letter in red, the pad mode, a hairline.
        let mode = modeName(p.mode)
        c.text(["A", "B", "C", "D"][p.deck - 1], 12, 156, 11, accent, weight: .medium)
        c.text(mode, 28, 157, 10, t.muted, weight: .medium, kern: 1.8)
        let ruleX = 28 + c.width(mode, 10, kern: 1.8) + 10
        c.ctx.setFillColor(Canvas.color(RGB(46, 46, 46)))
        c.ctx.fill(CGRect(x: ruleX, y: 162, width: 472 - ruleX, height: 1))

        // Keycaps: tinted by their cue when set; latched ones get the red ring.
        let latching = ![.hotcue, .sections].contains(p.mode)
        for row in 0..<2 {
            let tray = CGRect(x: 8, y: 174 + Double(row) * 50, width: 464, height: 34)
            c.gradientBox(tray, top: RGB(30, 30, 30), bottom: RGB(18, 18, 18), border: nil, radius: 8, highlight: false)
            let w = (tray.width - 6 - 6) / 4
            for k in 0..<4 {
                let pad = p.pads[row * 4 + k]
                let key = CGRect(x: tray.minX + 3 + Double(k) * (w + 2), y: tray.minY + 3, width: w, height: tray.height - 6)
                c.keycap(key, tint: pad.on ? pad.color : nil, ring: latching && pad.on ? accent : nil)
                let caption = c.label(pad, 8, w - 4, kern: 1.2).uppercased()
                c.text(caption, key.midX, tray.maxY + 4, c.fit(caption, 8, w - 4), latching && pad.on ? t.text : t.muted,
                       .center, weight: .medium, kern: 1.2)
            }
        }
    }
}

// MARK: - Radio

extension PageRenderer {
    static let cream = RGB(236, 224, 190)
    static let ink = RGB(44, 34, 24)
    static let dialRed = RGB(214, 52, 38)
    static let amber = RGB(255, 172, 60)

    /// An old radio-cassette: VU meter top left, a front panel of lamps and
    /// windows top right, the tuning dial across the middle, piano keys below.
    fileprivate static func drawRadio(_ p: Page, _ c: Canvas) {
        vuMeter(p, c, CGRect(x: 6, y: 6, width: 222, height: 122))
        frontPanel(p, c, CGRect(x: 234, y: 6, width: 240, height: 122))
        tuningDial(p, c, CGRect(x: 6, y: 134, width: 468, height: 62))
        // Silver trim between the dial and the keys.
        c.gradientBox(CGRect(x: 0, y: 200, width: 480, height: 3), top: RGB(200, 200, 196), bottom: RGB(110, 110, 106),
                      border: nil, radius: 0, highlight: false)
        pianoKeys(p, c, y: 206)
    }

    /// Backlit cream face, arc scale from 20 to +3 with the red zone, a
    /// needle on the deck level, the deck letter where the channel goes.
    private static func vuMeter(_ p: Page, _ c: Canvas, _ r: CGRect) {
        let ctx = c.ctx
        // Bezel and face.
        c.gradientBox(r, top: RGB(60, 58, 54), bottom: RGB(20, 19, 18), border: RGB(90, 86, 80), radius: 6, highlight: true)
        let face = r.insetBy(dx: 5, dy: 5)
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: face, cornerWidth: 4, cornerHeight: 4, transform: nil))
        ctx.clip()
        let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: [Canvas.color(RGB(252, 240, 204)), Canvas.color(RGB(226, 206, 156)),
                                       Canvas.color(RGB(176, 150, 98))] as CFArray, locations: [0, 0.6, 1])!
        ctx.drawRadialGradient(glow, startCenter: CGPoint(x: face.midX, y: face.minY + 30), startRadius: 0,
                               endCenter: CGPoint(x: face.midX, y: face.minY + 30), endRadius: face.width * 0.75,
                               options: [.drawsAfterEndLocation])

        let pivot = CGPoint(x: face.midX, y: face.maxY + 56)
        let radius = 118.0
        // VU positions: 0 at -20 dB, 1 at +3 dB, linear in voltage.
        func position(_ db: Double) -> Double { (pow(10, db / 20) - 0.1) / (pow(10, 3.0 / 20) - 0.1) }
        func angle(_ pos: Double) -> Double { (-41 + pos * 82) * .pi / 180 - .pi / 2 }
        func point(_ pos: Double, _ rr: Double) -> CGPoint {
            let a = angle(pos)
            return CGPoint(x: pivot.x + cos(a) * rr, y: pivot.y + sin(a) * rr)
        }
        // Scale arc, the red part from 0 to +3.
        ctx.setLineCap(.butt)
        ctx.setStrokeColor(Canvas.color(ink))
        ctx.setLineWidth(1.2)
        ctx.addArc(center: pivot, radius: radius, startAngle: angle(0), endAngle: angle(position(0)), clockwise: false)
        ctx.strokePath()
        ctx.setStrokeColor(Canvas.color(dialRed))
        ctx.setLineWidth(5)
        ctx.addArc(center: pivot, radius: radius + 2, startAngle: angle(position(0)), endAngle: angle(1), clockwise: false)
        ctx.strokePath()
        // Ticks and figures.
        for db in [-20.0, -10, -7, -5, -3, -2, -1, 0, 1, 2, 3] {
            let pos = position(db)
            let major = [-20.0, -10, -7, -5, -3, 0, 3].contains(db)
            ctx.setStrokeColor(Canvas.color(db > 0 ? dialRed : ink))
            ctx.setLineWidth(major ? 1.6 : 1)
            ctx.move(to: point(pos, radius))
            ctx.addLine(to: point(pos, radius + (major ? 9 : 6)))
            ctx.strokePath()
            if major {
                let label = db > 0 ? "+\(Int(db))" : "\(Int(abs(db)))"
                let at = point(pos, radius + 19)
                c.text(label, at.x, at.y - 5, 11, db > 0 ? dialRed : ink, .center, weight: .bold)
            }
        }
        c.text("VU", face.midX, face.minY + 66, 17, ink, .center, weight: .bold)
        c.text(["A", "B", "C", "D"][p.deck - 1], face.minX + 9, face.maxY - 20, 14, ink, weight: .bold)
        // Needle, with a soft shadow on the face.
        let level = Double(p.meter) / 127
        let tip = point(level, radius + 6)
        ctx.setLineCap(.round)
        ctx.setShadow(offset: CGSize(width: 2, height: -3), blur: 3, color: CGColor(gray: 0, alpha: 0.35))
        ctx.setStrokeColor(Canvas.color(RGB(20, 16, 12)))
        ctx.setLineWidth(1.8)
        ctx.move(to: pivot)
        ctx.addLine(to: tip)
        ctx.strokePath()
        ctx.restoreGState()
        // Glass: a faint highlight across the top.
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: face, cornerWidth: 4, cornerHeight: 4, transform: nil))
        ctx.clip()
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.12))
        ctx.fill(CGRect(x: face.minX, y: face.minY, width: face.width, height: face.height * 0.18))
        ctx.restoreGState()
    }

    /// Lamps, the key and loop windows, and the pad mode as a band selector.
    private static func frontPanel(_ p: Page, _ c: Canvas, _ r: CGRect) {
        let t = c.theme
        c.gradientBox(r, top: RGB(30, 29, 28), bottom: RGB(12, 12, 12), border: RGB(70, 66, 60), radius: 6, highlight: true)

        // Lamps.
        let lamps: [(String, Bool, RGB)] = [
            (p.loaded == false ? "NO TRACK" : "PLAY", p.playing, t.positive),
            ("SYNC", p.synced && !p.master, t.positive),
            ("MASTER", p.master, amber),
            ("SHIFT", p.shift, dialRed),
        ]
        let step = r.width / Double(lamps.count)
        for (k, (label, on, color)) in lamps.enumerated() {
            let x = r.minX + step * (Double(k) + 0.5)
            c.lamp(x, r.minY + 16, on: on, color)
            c.text(label, x, r.minY + 27, 8.5, on ? t.text : t.muted, .center, weight: .semibold)
        }

        // Key and loop windows, and the FX lamps.
        let windowY = r.minY + 44
        let windowW = (r.width - 32) / 3
        c.window(CGRect(x: r.minX + 8, y: windowY, width: windowW, height: 42), label: "KEY", value: p.key ?? "--", lit: p.key != nil)
        c.window(CGRect(x: r.minX + 16 + windowW, y: windowY, width: windowW, height: 42), label: "LOOP",
                 value: p.loopSize ?? "--", lit: p.looping)
        let fxBox = CGRect(x: r.minX + 24 + windowW * 2, y: windowY, width: windowW, height: 42)
        c.gradientBox(fxBox, top: RGB(8, 7, 6), bottom: RGB(20, 18, 15), border: RGB(78, 74, 66), radius: 3, highlight: false)
        c.text("FX", fxBox.minX + 7, fxBox.minY + 6, 8, p.fx ? t.text : t.muted, weight: .semibold)
        // Slots 1-3, left to right.
        for k in 0..<3 {
            let x = fxBox.midX + Double(k - 1) * 18
            c.lamp(x, fxBox.minY + 28, on: p.fxSlots[k], p.fx ? amber : Canvas.shade(amber, -0.45))
            if let v = p.fxParameters[k] {
                c.ctx.setFillColor(Canvas.color(RGB(60, 54, 44)))
                c.ctx.fill(CGRect(x: x - 6, y: fxBox.minY + 36, width: 12, height: 2))
                c.ctx.setFillColor(Canvas.color(amber))
                c.ctx.fill(CGRect(x: x - 6, y: fxBox.minY + 36, width: 12 * v, height: 2))
            }
        }

        // Band selector: the pad mode.
        let modes: [(PadMode, String)] = [(.hotcue, "HOTCUE"), (.sections, "PHRASE"), (.loop, "LOOP"),
                                          (.stems, "STEMS"), (.sampler, "SAMPLER")]
        let band = r.width / Double(modes.count)
        for (k, (mode, label)) in modes.enumerated() {
            let x = r.minX + band * (Double(k) + 0.5)
            let on = p.mode == mode
            let tab = CGRect(x: x - 9, y: r.maxY - 30, width: 18, height: 5)
            c.gradientBox(tab, top: on ? Canvas.shade(dialRed, 0.15) : RGB(64, 62, 58), bottom: on ? Canvas.shade(dialRed, -0.25) : RGB(34, 33, 31),
                          border: nil, radius: 1.5, highlight: on)
            c.text(label, x, r.maxY - 19, 8.5, on ? t.text : t.muted, .center, weight: .semibold)
        }
    }

    /// Black glass with two scales: tempo on top (amber marker), track
    /// position below (the red tuning needle).
    private static func tuningDial(_ p: Page, _ c: Canvas, _ r: CGRect) {
        let ctx = c.ctx
        c.gradientBox(r, top: RGB(22, 22, 22), bottom: RGB(6, 6, 6), border: RGB(80, 76, 70), radius: 4, highlight: true)
        let x0 = r.minX + 62, x1 = r.maxX - 16
        let scaleColor = RGB(224, 214, 186)

        // Tempo: ±range, ticks every 1/16.
        let range = p.tempo?.range ?? 8
        let topY = r.minY + 20
        c.text("TEMPO", r.minX + 10, topY - 8, 9, scaleColor, weight: .semibold)
        for k in 0...16 {
            let x = x0 + (x1 - x0) * Double(k) / 16
            let major = k % 4 == 0
            ctx.setFillColor(Canvas.color(scaleColor, major ? 1 : 0.6))
            ctx.fill(CGRect(x: x - 0.5, y: topY, width: 1, height: major ? 7 : 4))
            if major {
                let v = range * (k - 8) / 8
                c.text(v > 0 ? "+\(v)" : "\(v)", x, topY - 10, 9, scaleColor, .center, weight: .medium)
            }
        }
        if let tempo = p.tempo {
            let f = max(-1, min(1, tempo.percent / Double(tempo.range)))
            let x = (x0 + x1) / 2 + f * (x1 - x0) / 2
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 6, color: Canvas.color(amber, 0.9))
            ctx.setFillColor(Canvas.color(amber))
            ctx.move(to: CGPoint(x: x, y: topY + 6))
            ctx.addLine(to: CGPoint(x: x - 5, y: topY + 14))
            ctx.addLine(to: CGPoint(x: x + 5, y: topY + 14))
            ctx.closePath()
            ctx.fillPath()
            ctx.restoreGState()
            c.text(String(format: "%+.1f", tempo.percent), r.minX + 10, topY + 5, 11, amber, weight: .bold)
        }

        // Track position: 0-100, like a frequency band.
        let lowY = r.minY + 46
        c.text("TRACK", r.minX + 10, lowY - 2, 9, scaleColor, weight: .semibold)
        for k in 0...20 {
            let x = x0 + (x1 - x0) * Double(k) / 20
            let major = k % 4 == 0
            ctx.setFillColor(Canvas.color(scaleColor, major ? 1 : 0.6))
            ctx.fill(CGRect(x: x - 0.5, y: lowY - (major ? 7 : 4), width: 1, height: major ? 7 : 4))
            if major { c.text("\(k * 5)", x, lowY + 3, 9, scaleColor, .center, weight: .medium) }
        }
        // The tuning needle runs the full height of the glass.
        let progress = p.progress ?? 0
        let nx = x0 + (x1 - x0) * progress
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 6, color: Canvas.color(dialRed, 0.9))
        ctx.setFillColor(Canvas.color(dialRed))
        ctx.fill(CGRect(x: nx - 1.25, y: r.minY + 4, width: 2.5, height: r.height - 8))
        ctx.restoreGState()
        // Glass sheen.
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.05))
        ctx.fill(CGRect(x: r.minX + 1, y: r.minY + 1, width: r.width - 2, height: r.height * 0.4))
    }

    /// Eight chrome piano keys, each with a round cap in the pad's colour;
    /// active keys glow and sit lower.
    private static func pianoKeys(_ p: Page, _ c: Canvas, y: Double) {
        let gap = 4.0, left = 6.0
        let w = (468 - gap * 7) / 8
        for (k, pad) in p.pads.enumerated() {
            let x = left + Double(k) * (w + gap)
            let label = c.label(pad, 9, w - 4, weight: .semibold)
            c.text(label, x + w / 2, y + 1, c.fit(label, 9, w - 4), c.theme.text, .center, weight: .semibold)
            // Cues and sections light up when set; loops, stems and samples
            // are engaged, so their keys go down.
            let latched = pad.on && ![.hotcue, .sections].contains(p.mode)
            c.pianoKey(CGRect(x: x, y: y + 13, width: w, height: 268 - (y + 13)), pad, pressed: latched)
        }
    }
}

/// Backgrounds are slow to generate, so each theme's is made once.
final class Backgrounds: @unchecked Sendable {
    static let shared = Backgrounds()
    private let lock = NSLock()
    private var cache: [String: [UInt8]] = [:]

    /// A background drawn with CoreGraphics rather than per pixel.
    fileprivate static func painted(_ theme: Theme, _ paint: (Canvas) -> Void) -> [UInt8] {
        let w = Pixels.width, h = Pixels.height
        var px = [UInt8](repeating: 255, count: w * h * 4)
        px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
            paint(Canvas(ctx: ctx, theme: theme))
        }
        return px
    }

    func pixels(for theme: Theme) -> [UInt8] {
        if let px = lock.withLock({ cache[theme.id] }) { return px }
        let px = theme.layout == .drummer ? Self.painted(theme, PageRenderer.drawStudioWall)
            : theme.backgroundPixels(width: Pixels.width, height: Pixels.height)
        lock.withLock { cache[theme.id] = px }
        return px
    }

}

private struct Canvas {
    let ctx: CGContext
    let theme: Theme
    /// Seconds, for animated themes.
    var time = 0.0

    enum Align { case left, center, right }

    static func color(_ c: RGB, _ alpha: Double = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: alpha)
    }

    static func shade(_ c: RGB, _ f: Double) -> RGB {
        f >= 0 ? Theme.mix(c, RGB(255, 255, 255), f) : Theme.mix(c, RGB(0, 0, 0), -f)
    }

    private func path(_ r: CGRect, _ radius: Double) -> CGPath {
        CGPath(roundedRect: r, cornerWidth: min(radius, r.width / 2), cornerHeight: min(radius, r.height / 2), transform: nil)
    }

    /// A rounded rectangle filled top to bottom, with an optional border and a
    /// faint highlight along its top edge.
    func gradientBox(_ r: CGRect, top: RGB, bottom: RGB, border: RGB?, radius: Double, highlight: Bool, alpha: Double = 1) {
        let shape = path(r, radius)
        ctx.saveGState()
        ctx.addPath(shape)
        ctx.clip()
        ctx.setAlpha(alpha)
        if top == bottom {
            ctx.setFillColor(Self.color(top))
            ctx.fill(r)
        } else {
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [Self.color(top), Self.color(bottom)] as CFArray,
                               locations: [0, 1])!
            ctx.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.minX, y: r.maxY), options: [])
        }
        if highlight {
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.10))
            ctx.fill(CGRect(x: r.minX, y: r.minY, width: r.width, height: 1))
        }
        ctx.restoreGState()
        if let border {
            ctx.saveGState()
            ctx.setAlpha(alpha)
            defer { ctx.restoreGState() }
            ctx.addPath(path(r.insetBy(dx: 0.5, dy: 0.5), radius))
            ctx.setStrokeColor(Self.color(border))
            ctx.setLineWidth(1)
            ctx.strokePath()
        }
    }

    func box(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: RGB, radius: Double, solid: Bool) {
        let r = CGRect(x: x, y: y, width: w, height: h)
        if theme.padStyle == .flat {
            gradientBox(r, top: c, bottom: c, border: nil, radius: radius, highlight: false)
        } else {
            gradientBox(r, top: Self.shade(c, 0.15), bottom: Self.shade(c, -0.25), border: nil, radius: radius, highlight: true)
        }
    }

    /// Panels let a little of the background texture through.
    var panelAlpha: Double { theme.texture == .none ? 1 : 0.8 }

    func panel(_ x: Int, _ y: Int, _ w: Int, _ h: Int, active: Bool, dim: Bool = false) {
        let (top, bottom) = active ? theme.activePanel : theme.panel
        gradientBox(CGRect(x: x, y: y, width: w, height: h), top: top, bottom: bottom, border: theme.panelBorder,
                    radius: theme.radius, highlight: theme.panelBorder != nil, alpha: dim ? panelAlpha * 0.6 : panelAlpha)
    }

    func pad(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ pad: Page.Pad) {
        let r = CGRect(x: x, y: y, width: w, height: h)
        let c = pad.color
        let off = RGB(c.r / 5, c.g / 5, c.b / 5)
        let empty = !pad.on && c == Palette.panel
        switch theme.padStyle {
        case _ where empty && theme.padStyle != .flat:
            panel(x, y, w, h, active: false, dim: true)
        case .flat:
            gradientBox(r, top: pad.on ? c : off, bottom: pad.on ? c : off, border: nil, radius: theme.radius, highlight: false)
        case .bevel:
            let base = pad.on ? c : off
            gradientBox(r, top: Self.shade(base, pad.on ? 0.22 : 0.06), bottom: Self.shade(base, -0.3),
                        border: Self.shade(base, pad.on ? 0.35 : 0.12), radius: theme.radius, highlight: true)
        case .glow:
            if pad.on {
                ctx.saveGState()
                ctx.setShadow(offset: .zero, blur: 10, color: Self.color(c, 0.9))
                gradientBox(r, top: Self.shade(c, 0.15), bottom: Self.shade(c, -0.2), border: nil, radius: theme.radius, highlight: false)
                ctx.restoreGState()
                gradientBox(r, top: Self.shade(c, 0.15), bottom: Self.shade(c, -0.2), border: Self.shade(c, 0.5),
                            radius: theme.radius, highlight: true)
            } else {
                gradientBox(r, top: Self.shade(off, 0.04), bottom: Self.shade(off, -0.3), border: Self.shade(c, -0.45),
                            radius: theme.radius, highlight: false)
            }
        }
        let bright = Int(c.r) + Int(c.g) + Int(c.b) > 400
        let dark = pad.on && bright
        let label = self.label(pad, 18, Double(w) - 10, weight: .semibold)
        text(label, Double(x) + Double(w) / 2, Double(y) + 12, fit(label, 18, Double(w) - 10),
             dark ? Palette.background : theme.text, .center, weight: .semibold, shadow: !dark)
    }

    func meter(_ x: Int, _ y: Int, _ w: Int, _ h: Int, level: UInt8) {
        let red = RGB(240, 40, 40)
        switch theme.meter {
        case .bar:
            gradientBox(CGRect(x: x, y: y, width: w, height: h), top: theme.panel.top, bottom: theme.panel.top,
                        border: nil, radius: 0, highlight: false)
            let lit = Int(level) * w / 127
            let c = level > 115 ? red : theme.positive
            gradientBox(CGRect(x: x, y: y, width: lit, height: h), top: c, bottom: c, border: nil, radius: 0, highlight: false)
        case .segments:
            let count = 40, gap = 2
            let seg = (w - gap * (count - 1)) / count
            let lit = (Int(level) * count + 63) / 127
            for i in 0..<count {
                let f = Double(i) / Double(count - 1)
                let c = f > 0.9 ? red : f > 0.72 ? theme.warning : theme.positive
                let sx = x + i * (seg + gap)
                let r = CGRect(x: sx, y: y, width: seg, height: h)
                if i < lit {
                    gradientBox(r, top: Self.shade(c, 0.2), bottom: Self.shade(c, -0.15), border: nil, radius: 1, highlight: false)
                } else {
                    gradientBox(r, top: Self.shade(c, -0.82), bottom: Self.shade(c, -0.88), border: nil, radius: 1, highlight: false)
                }
            }
        }
    }

    // MARK: Round things (angles are turns: 0 is the top, clockwise)

    private static func angle(_ turns: Double) -> CGFloat { CGFloat((turns - 0.25) * 2 * .pi) }

    func disc(_ cx: Double, _ cy: Double, _ r: Double, inner: RGB, outer: RGB, border: RGB?) {
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r))
        ctx.clip()
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [Self.color(Self.shade(inner, 0.06)), Self.color(outer)] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: cx - r * 0.3, y: cy - r * 0.35), startRadius: 0,
                               endCenter: CGPoint(x: cx, y: cy), endRadius: r, options: [])
        ctx.restoreGState()
        if let border {
            ctx.setStrokeColor(Self.color(border))
            ctx.setLineWidth(1)
            ctx.strokeEllipse(in: CGRect(x: cx - r + 0.5, y: cy - r + 0.5, width: 2 * r - 1, height: 2 * r - 1))
        }
    }

    func ring(_ cx: Double, _ cy: Double, _ r: Double, width: Double, from: Double, to: Double, _ c: RGB,
              alpha: Double = 1, glow: Bool = false) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        if glow { ctx.setShadow(offset: .zero, blur: 8, color: Self.color(c, 0.9)) }
        ctx.setStrokeColor(Self.color(c, alpha))
        ctx.setLineWidth(width)
        ctx.setLineCap(to - from < 1 ? .round : .butt)
        ctx.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: Self.angle(from), endAngle: Self.angle(to),
                   clockwise: false)
        ctx.strokePath()
    }

    func dot(_ cx: Double, _ cy: Double, _ r: Double, at turns: Double, radius: Double, _ c: RGB) {
        let a = Double(Self.angle(turns))
        let x = cx + cos(a) * r, y = cy + sin(a) * r
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 6, color: Self.color(c, 0.8))
        ctx.setFillColor(Self.color(c))
        ctx.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
        ctx.restoreGState()
    }

    func tick(_ cx: Double, _ cy: Double, from r0: Double, to r1: Double, at turns: Double, width: Double, _ c: RGB,
              glow: Bool = false) {
        let a = Double(Self.angle(turns))
        ctx.saveGState()
        if glow { ctx.setShadow(offset: .zero, blur: 5, color: Self.color(c, 0.9)) }
        ctx.setStrokeColor(Self.color(c))
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: cx + cos(a) * r0, y: cy + sin(a) * r0))
        ctx.addLine(to: CGPoint(x: cx + cos(a) * r1, y: cy + sin(a) * r1))
        ctx.strokePath()
        ctx.restoreGState()
    }

    func line(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ c: RGB, width: Double) {
        ctx.setStrokeColor(Self.color(c))
        ctx.setLineWidth(width)
        ctx.setLineCap(.butt)
        ctx.move(to: CGPoint(x: x0, y: y0))
        ctx.addLine(to: CGPoint(x: x1, y: y1))
        ctx.strokePath()
    }

    /// A fader cap on a scale: a rounded bar with a glow.
    func marker(_ x: Double, _ y: Double, _ c: RGB) {
        let r = CGRect(x: x - 5, y: y - 13, width: 10, height: 26)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 8, color: Self.color(c, 0.9))
        gradientBox(r, top: Self.shade(c, 0.25), bottom: Self.shade(c, -0.2), border: nil, radius: 3, highlight: false)
        ctx.restoreGState()
        ctx.setFillColor(Self.color(Self.shade(c, 0.6)))
        ctx.fill(CGRect(x: x - 4, y: y - 0.5, width: 8, height: 1))
    }

    /// An outlined tag; returns its width.
    func pill(_ s: String, _ x: Double, _ y: Double, _ c: RGB) -> Double {
        let w = width(s, 11, weight: .bold) + 14
        let r = CGRect(x: x, y: y, width: w, height: 18)
        gradientBox(r, top: Self.shade(c, -0.7), bottom: Self.shade(c, -0.8), border: c, radius: 9, highlight: false)
        text(s, x + w / 2, y + 4, 11, c, .center, weight: .bold, shadow: false)
        return w
    }

    // MARK: Drums

    /// A pad as a drum seen from the front: a coated head with the label,
    /// chrome hoops and lugs, the shell wrapped in the cue colour when set.
    /// Engaged (latched) pads glow on the head.
    func drum(_ r: CGRect, _ pad: Page.Pad, latched: Bool) {
        let headH = 16.0
        let shell = CGRect(x: r.minX, y: r.minY + headH / 2, width: r.width, height: r.height - headH / 2)
        let wrap = pad.on ? pad.color : RGB(46, 44, 48)
        gradientBox(shell, top: Self.shade(wrap, 0.25), bottom: Self.shade(wrap, -0.45), border: nil, radius: 4, highlight: false)
        // Sparkle shine across the wrap.
        ctx.saveGState()
        ctx.clip(to: shell)
        ctx.setFillColor(CGColor(gray: 1, alpha: pad.on ? 0.22 : 0.08))
        ctx.fill(CGRect(x: shell.minX + shell.width * 0.18, y: shell.minY, width: 10, height: shell.height))
        ctx.fill(CGRect(x: shell.minX + shell.width * 0.18 + 14, y: shell.minY, width: 3, height: shell.height))
        ctx.restoreGState()
        // Lugs.
        for k in 0..<4 {
            let x = shell.minX + shell.width * (Double(k) + 0.5) / 4 - 3
            gradientBox(CGRect(x: x, y: shell.minY + 12, width: 6, height: shell.height - 18), top: PageRenderer.chrome.top,
                        bottom: PageRenderer.chrome.bottom, border: nil, radius: 2, highlight: false)
        }
        // Bottom hoop.
        gradientBox(CGRect(x: shell.minX, y: shell.maxY - 4, width: shell.width, height: 4), top: PageRenderer.chrome.top,
                    bottom: PageRenderer.chrome.bottom, border: nil, radius: 2, highlight: false)
        // Head and top hoop.
        let head = CGRect(x: r.minX, y: r.minY, width: r.width, height: headH)
        ctx.setFillColor(Self.color(PageRenderer.chrome.bottom))
        ctx.fillEllipse(in: head)
        ctx.saveGState()
        if latched && pad.on { ctx.setShadow(offset: .zero, blur: 10, color: Self.color(pad.color, 1)) }
        ctx.setFillColor(Self.color(latched && pad.on ? Theme.mix(RGB(248, 236, 210), pad.color, 0.35) : RGB(240, 230, 208)))
        ctx.fillEllipse(in: head.insetBy(dx: 2, dy: 1.5))
        ctx.restoreGState()
        let label = self.label(pad, 10, r.width - 24, weight: .bold)
        text(label, r.midX, head.minY + 4, fit(label, 10, r.width - 24), RGB(60, 40, 28), .center, weight: .bold, shadow: false)
    }

    // MARK: FX

    /// FX slots 1-3 as numbered squares: filled when the slot is on, dimmed
    /// while the deck's FX section is off.
    func fxSlots(_ r: CGRect, _ p: Page, on: RGB, radius: Double) {
        let gap = 6.0, w = (r.width - gap * 2) / 3
        for k in 0..<3 {
            let box = CGRect(x: r.minX + Double(k) * (w + gap), y: r.minY, width: w, height: r.height)
            let lit = p.fxSlots[k]
            let fill = lit ? (p.fx ? on : Self.shade(on, -0.55)) : Self.shade(theme.panel.1, 0.15)
            ctx.setFillColor(Self.color(fill))
            ctx.addPath(CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.fillPath()
            if !lit, let border = theme.panelBorder {
                ctx.setStrokeColor(Self.color(border))
                ctx.setLineWidth(1)
                ctx.addPath(CGPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), cornerWidth: radius, cornerHeight: radius, transform: nil))
                ctx.strokePath()
            }
            let ink = lit ? Self.ink(on: fill) : theme.muted
            // Where the S5's knob put the slot's parameter, along the bottom.
            let level = p.fxParameters[k]
            let size = min(18, r.height * (level == nil ? 0.55 : 0.5))
            text("\(k + 1)", box.midX, box.midY - size * (level == nil ? 0.36 : 0.5), size, ink, .center, weight: .bold, shadow: false)
            if let level {
                let track = CGRect(x: box.minX + 4, y: box.maxY - 6, width: box.width - 8, height: 2.5)
                ctx.setFillColor(Self.color(ink, 0.25))
                ctx.fill(track)
                ctx.setFillColor(Self.color(ink, 0.9))
                ctx.fill(CGRect(x: track.minX, y: track.minY, width: track.width * level, height: track.height))
            }
        }
    }

    /// Black or white, whichever reads on `c`.
    static func ink(on c: RGB) -> RGB {
        0.299 * Double(c.r) + 0.587 * Double(c.g) + 0.114 * Double(c.b) > 150 ? RGB(16, 16, 16) : RGB(250, 250, 250)
    }

    // MARK: Spec parts

    /// An off-white keycap, tinted when `tint` is set, with a dash in the
    /// middle; `ring` draws the selected outline round it.
    func keycap(_ r: CGRect, tint: RGB?, ring: RGB?) {
        func mix(_ a: RGB, _ b: RGB, _ f: Double) -> RGB {
            RGB(UInt8(Double(a.r) + (Double(b.r) - Double(a.r)) * f), UInt8(Double(a.g) + (Double(b.g) - Double(a.g)) * f),
                UInt8(Double(a.b) + (Double(b.b) - Double(a.b)) * f))
        }
        let top = tint.map { mix(RGB(246, 246, 242), $0, 0.38) } ?? RGB(246, 246, 242)
        let bottom = tint.map { mix(RGB(222, 222, 218), $0, 0.5) } ?? RGB(222, 222, 218)
        // The lip, then the face over it.
        gradientBox(r, top: Self.shade(bottom, -0.2), bottom: Self.shade(bottom, -0.35), border: nil, radius: 5, highlight: false)
        gradientBox(CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height - 4), top: top, bottom: bottom,
                    border: nil, radius: 5, highlight: true)
        let dash = tint.map { Self.shade($0, -0.15) } ?? RGB(170, 170, 166)
        ctx.setFillColor(Self.color(dash))
        ctx.fill(CGRect(x: r.midX - 8, y: r.midY - 3, width: 16, height: 2))
        if let ring {
            ctx.setStrokeColor(Self.color(ring))
            ctx.setLineWidth(2)
            ctx.addPath(CGPath(roundedRect: r.insetBy(dx: -1, dy: -1), cornerWidth: 6, cornerHeight: 6, transform: nil))
            ctx.strokePath()
        }
    }

    // MARK: Radio parts

    /// A round indicator lamp: lit with a glow, or dark glass.
    func lamp(_ x: Double, _ y: Double, on: Bool, _ c: RGB) {
        let r = CGRect(x: x - 5, y: y - 5, width: 10, height: 10)
        ctx.saveGState()
        if on { ctx.setShadow(offset: .zero, blur: 9, color: Self.color(c, 1)) }
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [Self.color(on ? Self.shade(c, 0.6) : RGB(70, 66, 60)),
                                    Self.color(on ? c : RGB(24, 22, 20))] as CFArray, locations: [0, 1])!
        ctx.addEllipse(in: r)
        ctx.clip()
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: x - 1.5, y: y - 1.5), startRadius: 0,
                               endCenter: CGPoint(x: x, y: y), endRadius: 5, options: [])
        ctx.restoreGState()
        ctx.setStrokeColor(Self.color(RGB(90, 86, 80)))
        ctx.setLineWidth(1)
        ctx.strokeEllipse(in: r.insetBy(dx: -0.5, dy: -0.5))
    }

    /// A small recessed window with an amber readout.
    func window(_ r: CGRect, label: String, value: String, lit: Bool) {
        gradientBox(r, top: RGB(8, 7, 6), bottom: RGB(20, 18, 15), border: RGB(78, 74, 66), radius: 3, highlight: false)
        let amber = RGB(255, 172, 60)
        text(label, r.minX + 7, r.minY + 6, 8, theme.muted, weight: .semibold)
        ctx.saveGState()
        if lit { ctx.setShadow(offset: .zero, blur: 6, color: Self.color(amber, 0.8)) }
        text(value, r.maxX - 8, r.minY + 16, fit(value, 22, r.width - 16), lit ? amber : Self.shade(amber, -0.6), .right, weight: .bold)
        ctx.restoreGState()
    }

    /// A chrome piano key seen from above: top face, a darker front lip,
    /// and a round coloured cap. Pressed keys sit lower and the cap glows.
    func pianoKey(_ r: CGRect, _ pad: Page.Pad, pressed: Bool) {
        let drop = pressed ? 3.0 : 0
        let lip = pressed ? 4.0 : 8.0
        let top = CGRect(x: r.minX, y: r.minY + drop, width: r.width, height: r.height - lip - drop)
        let front = CGRect(x: r.minX + 1, y: top.maxY - 2, width: r.width - 2, height: lip + 2)
        // Front lip, then the top face over it.
        gradientBox(front, top: RGB(120, 120, 118), bottom: RGB(52, 52, 50), border: nil, radius: 3, highlight: false)
        gradientBox(top, top: pressed ? RGB(196, 196, 192) : RGB(238, 238, 234),
                    bottom: pressed ? RGB(120, 120, 116) : RGB(150, 150, 146),
                    border: RGB(84, 84, 80), radius: 3, highlight: true)
        // Brushed streaks across the chrome.
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: top.insetBy(dx: 1, dy: 1), cornerWidth: 2, cornerHeight: 2, transform: nil))
        ctx.clip()
        for k in stride(from: 0.0, to: top.height, by: 3) {
            ctx.setFillColor(CGColor(gray: 1, alpha: k.truncatingRemainder(dividingBy: 6) == 0 ? 0.10 : 0.0))
            ctx.fill(CGRect(x: top.minX, y: top.minY + k, width: top.width, height: 1))
        }
        ctx.restoreGState()
        // The cap.
        let empty = !pad.on && pad.color == Palette.panel
        let cap = CGRect(x: top.midX - 8, y: top.midY - 8, width: 16, height: 16)
        ctx.saveGState()
        if pad.on { ctx.setShadow(offset: .zero, blur: 10, color: Self.color(pad.color, 1)) }
        let base = empty ? RGB(96, 96, 92) : pad.on ? pad.color : Self.shade(pad.color, -0.5)
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [Self.color(Self.shade(base, 0.45)), Self.color(base), Self.color(Self.shade(base, -0.35))] as CFArray,
                           locations: [0, 0.55, 1])!
        ctx.addEllipse(in: cap)
        ctx.clip()
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: cap.midX - 2.5, y: cap.midY - 3), startRadius: 0,
                               endCenter: CGPoint(x: cap.midX, y: cap.midY), endRadius: 8, options: [])
        ctx.restoreGState()
        ctx.setStrokeColor(Self.color(RGB(70, 70, 66)))
        ctx.setLineWidth(1)
        ctx.strokeEllipse(in: cap.insetBy(dx: -0.5, dy: -0.5))
    }

    // MARK: Text

    enum Weight { case light, regular, medium, semibold, bold }

    private func font(_ size: Double, _ weight: Weight) -> CTFont {
        let w: NSFont.Weight = switch weight {
        case .light: .light
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        }
        if theme.font == .futura {
            let name = switch weight {
            case .light, .regular, .medium: "Futura-Medium"
            case .semibold, .bold: "Futura-Bold"
            }
            if let f = NSFont(name: name, size: size) { return f as CTFont }
        }
        let base = NSFont.systemFont(ofSize: size, weight: w)
        let design: NSFontDescriptor.SystemDesign? = switch theme.font {
        case .standard, .futura: nil
        case .rounded: .rounded
        case .monospaced: .monospaced
        }
        if let design, let d = base.fontDescriptor.withDesign(design), let f = NSFont(descriptor: d, size: size) {
            return f as CTFont
        }
        return base as CTFont
    }

    private func line(_ s: String, _ size: Double, _ color: RGB, _ weight: Weight, kern: Double = 0) -> CTLine {
        let attrs = [kCTFontAttributeName: font(size, weight), kCTForegroundColorAttributeName: Self.color(color),
                     kCTKernAttributeName: kern as CFNumber] as CFDictionary
        return CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, s as CFString, attrs)!)
    }

    func width(_ s: String, _ size: Double, weight: Weight = .medium, kern: Double = 0) -> Double {
        CTLineGetTypographicBounds(line(s, size, theme.text, weight, kern: kern), nil, nil, nil)
    }

    /// The pad's label, or its short one when the label won't fit `width` at `size`.
    func label(_ pad: Page.Pad, _ size: Double, _ width: Double, weight: Weight = .medium, kern: Double = 0) -> String {
        guard let short = pad.short, self.width(pad.label, size, weight: weight, kern: kern) > width else { return pad.label }
        return short
    }

    /// Largest size up to `max` at which `s` fits in `width`.
    func fit(_ s: String, _ max: Double, _ width: Double) -> Double {
        let w = self.width(s, max)
        return w <= width ? max : Swift.max(8, max * width / w)
    }

    /// Draws `s` with its cap-height box starting at `top`.
    func text(_ s: String, _ x: Double, _ top: Double, _ size: Double, _ color: RGB, _ align: Align = .left,
              weight: Weight = .medium, shadow: Bool = true, kern: Double = 0) {
        let l = line(s, size, color, weight, kern: kern)
        let w = CTLineGetTypographicBounds(l, nil, nil, nil)
        let left = switch align {
        case .left: x
        case .center: x - w / 2
        case .right: x - w
        }
        ctx.saveGState()
        if shadow, theme.textShadow {
            // Shadow offsets ignore the flip: negative y is down on screen.
            ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 2, color: CGColor(gray: 0, alpha: 0.8))
        }
        // The context is flipped to a top-left origin; flip glyphs back upright.
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = CGPoint(x: left, y: top + size * 0.72)
        CTLineDraw(l, ctx)
        ctx.restoreGState()
    }
}
