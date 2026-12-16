import CoreGraphics
import Foundation

extension Theme {
    /// After the S5's own screen in Traktor: black, the title in blue, a big
    /// waveform in blue, white and red over the beat grid, a row of numbers,
    /// the overview and the FX knobs. No pads, as there. Not dithered, like
    /// Waveform, as its waveform scrolls.
    public static let bulldozer = Theme(
        id: "bulldozer", name: "Bulldozer", layout: .bulldozer,
        background: [RGB(0, 0, 0)], texture: .none, vignette: 0,
        panel: (RGB(24, 24, 26), RGB(24, 24, 26)), panelBorder: nil,
        activePanel: (RGB(40, 40, 44), RGB(40, 40, 44)), radius: 0,
        text: RGB(240, 240, 240), muted: RGB(96, 96, 100),
        positive: RGB(120, 200, 60), warning: RGB(245, 150, 40),
        padStyle: .flat, meter: .bar, font: .standard, textShadow: false, dither: false)
}

extension PageRenderer {
    enum Dozer {
        static let title = RGB(64, 166, 232), cyan = RGB(60, 196, 238), yellow = RGB(246, 206, 58)
        static let red = RGB(232, 58, 40), orange = RGB(245, 150, 40), green = RGB(120, 200, 60)
        static let white = RGB(240, 240, 240), off = RGB(70, 70, 74), grid = RGB(64, 64, 70)
        /// The waveform's layers: red at the edge, blue, a white core.
        static let edge = RGB(226, 72, 40), body = RGB(44, 96, 232), core = RGB(214, 226, 255)
    }

    static func drawBulldozer(_ p: Page, _ c: Canvas) {
        let D = Dozer.self, track = p.track, wave = track?.wave
        let letter = ["A", "B", "C", "D"][p.deck - 1]

        // Top line: the title; the key and the deck letter on the right.
        c.text(letter, 474, 4, 13, D.cyan, .right, weight: .bold, shadow: false)
        var right = 474 - c.width(letter, 13, weight: .bold) - 12
        let key = "♪" + (p.key ?? "--")
        c.text(key, right, 4, 13, D.yellow, .right, weight: .bold, shadow: false)
        right -= c.width(key, 13, weight: .bold) + 14
        let title = track?.title ?? (p.loaded == false ? "No track loaded" : "")
        c.text(c.clip(title, 14, right - 6, weight: .semibold), 6, 3, 14, D.title, weight: .semibold, shadow: false)

        // The beat in the bar as four boxes over the playhead, the first red;
        // then bars and beats to the next cue.
        let point = Double(track?.wavePoint ?? 0)
        let beat = wave?.beat(at: point).map { (Int($0.rounded(.down)) % 4 + 4) % 4 }
        for k in 0..<4 {
            let r = CGRect(x: 170 + Double(k) * 36, y: 22, width: 32, height: 11), color = k == 0 ? D.red : D.yellow
            if beat == k { c.fill(r, color, alpha: 0.9) }
            c.stroke(r.insetBy(dx: 0.75, dy: 0.75), color, width: 1.5)
        }
        let toNext = track?.beatsToNext.map { "\(($0 - 1) / 4).\(($0 - 1) % 4 + 1)" } ?? "--.-"
        c.text(toNext, 318, 22, 12, D.yellow, weight: .bold, shadow: false)

        // The waveform over the beat grid, cues flagged with their pad numbers.
        let area = CGRect(x: 0, y: 38, width: 480, height: 118)
        if let wave { drawDozerWave(wave, at: track?.wavePoint ?? 0, c, area) }
        c.fill(CGRect(x: 239, y: area.minY, width: 1.5, height: area.height), D.white)

        // The numbers: cover, loop, time left, tempo, BPM.
        if let art = track?.art { c.image(art.image, CGRect(x: 4, y: 160, width: 42, height: 42), radius: 0) }
        func label(_ s: String, _ x: Double, _ color: RGB, _ align: Canvas.Align = .left) -> Double {
            c.text(s, x, 160, 10, color, align, weight: .bold, shadow: false)
            return x + c.width(s, 10, weight: .bold) + 5
        }
        _ = label("LOOP", 118, D.white, .center)
        let loopBox = CGRect(x: 101, y: 174, width: 34, height: 16)
        if p.looping { c.fill(loopBox, D.green) }
        c.stroke(loopBox.insetBy(dx: 0.75, dy: 0.75), p.looping ? D.green : D.white, width: 1.5)
        c.text(p.loopSize ?? "-", 118, 177.5, 11, p.looping ? RGB(0, 0, 0) : D.white, .center, weight: .bold, shadow: false)

        _ = label("QUANTIZE", label("REMAIN", 156, D.white), track?.quantize == true ? D.red : D.off)
        let remain = track?.left.map { s in
            String(format: "%02d:%02d.%03d", Int(s) / 60, Int(s) % 60, Int((s - s.rounded(.down)) * 1000))
        } ?? "--:--.---"
        let lateColor = (track?.remaining).map { $0 <= 15 ? D.red : $0 <= 30 ? D.orange : D.white } ?? D.white
        c.text(remain, 155, 173, 21, lateColor, weight: .bold, shadow: false)

        _ = label("LOCK", label("TEMPO", 300, D.white), track?.keyLock == true ? D.red : D.off)
        let percent = track?.speed.map { $0 * 100 } ?? p.tempo?.percent
        c.text(percent.map { String(format: "%.2f%%", $0) } ?? "--", 299, 173, 21, D.white, weight: .bold, shadow: false)

        _ = label(p.master ? "MASTER" : p.synced ? "SYNC" : "", label("BPM", 396, D.white), p.master ? D.orange : D.green)
        let bpm = track?.bpm.map { String(format: "%.2f", $0) } ?? "--"
        c.text(bpm, 476, 173, 21, D.yellow, .right, weight: .bold, shadow: false)

        // The overview: cue flags, the part played dimmed, a box round what the waveform shows.
        if let track { drawDozerOverview(track, c, CGRect(x: 4, y: 212, width: 472, height: 26)) }

        // FX: the dry/wet and each slot's parameter as a bar.
        c.text("FX", 240, 243, 10, p.fx ? D.yellow : D.off, .center, weight: .bold, shadow: false)
        let values = [p.fxWetDry] + p.fxParameters, on = [p.fx] + p.fxSlots
        for k in 0..<4 {
            let r = CGRect(x: 8 + Double(k) * 118, y: 258, width: 110, height: 6)
            c.fill(r, RGB(30, 30, 32))
            guard let v = values[k] else { continue }
            c.fill(CGRect(x: r.minX, y: r.minY, width: r.width * v, height: r.height), on[k] && p.fx ? D.yellow : D.off)
        }
    }

    /// Five points to a column as in `drawWave`, each drawn in three layers:
    /// red to its full height, more of it where djay's colour is red (the
    /// lows), then blue, then a white core.
    static func drawDozerWave(_ wave: Wave, at centre: Int, _ c: Canvas, _ r: CGRect) {
        let ctx = c.ctx, mid = r.minY + 60, half = 52.0, w = Int(r.width), ppp = pointsPerPixel
        func x(_ point: Double) -> Double { r.minX + Double(w / 2) + ((point - Double(centre)) / Double(ppp)).rounded() }
        for (a, b) in zip(wave.beats, wave.beats.dropFirst()) where b.beat > a.beat {
            let step = (b.point - a.point) / Double(b.beat - a.beat)
            for k in 0..<(b.beat - a.beat) {
                let bx = x(a.point + Double(k) * step)
                guard bx >= r.minX, bx < r.maxX else { continue }
                c.fill(CGRect(x: bx.rounded(), y: r.minY + 12, width: 1, height: r.height - 12), Dozer.grid)
            }
        }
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
            guard n > 0, tallest > 0 else { continue }
            let h = half * Double(tallest) / 255
            let red = Double(sum.0) / Double(max(1, sum.0 + sum.1 + sum.2))
            for (f, color) in [(1.0, Dozer.edge), (0.92 - 0.45 * red, Dozer.body), ((0.92 - 0.45 * red) * 0.55, Dozer.core)] {
                ctx.setFillColor(Canvas.color(color))
                ctx.fill(CGRect(x: r.minX + Double(col), y: mid - h * f, width: 1, height: max(1, 2 * h * f)))
            }
        }
        for cue in wave.cues {
            let cx = x(cue.point).rounded()
            guard cx >= r.minX, cx < r.maxX else { continue }
            c.fill(CGRect(x: cx, y: r.minY, width: 1.5, height: r.height), cue.color)
            cueFlag(cue.pad, cue.color, cx, r.minY, c)
        }
    }

    /// A cue's flag: its pad number on its colour, with a point to the right.
    static func cueFlag(_ pad: Int, _ color: RGB, _ x: Double, _ y: Double, _ c: Canvas, size: Double = 12) {
        let ctx = c.ctx, w = size + 2
        ctx.setFillColor(Canvas.color(color))
        ctx.move(to: CGPoint(x: x, y: y))
        ctx.addLine(to: CGPoint(x: x + w, y: y))
        ctx.addLine(to: CGPoint(x: x + w + size * 0.4, y: y + size / 2))
        ctx.addLine(to: CGPoint(x: x + w, y: y + size))
        ctx.addLine(to: CGPoint(x: x, y: y + size))
        ctx.closePath()
        ctx.fillPath()
        c.text("\(pad + 1)", x + w / 2, y + size * 0.18, size * 0.8, Canvas.ink(on: color), .center, weight: .bold, shadow: false)
    }

    /// djay's overview redrawn in the waveform's colours from its outline,
    /// with cue flags above it.
    static func drawDozerOverview(_ track: Track, _ c: Canvas, _ r: CGRect) {
        let progress = track.progress ?? 0, mid = r.midY
        if let image = track.overview, let outline = Outline.shared.heights(image) {
            for col in 0..<Int(r.width) {
                let a = col * outline.count / Int(r.width), b = max(a + 1, (col + 1) * outline.count / Int(r.width))
                let h = (r.height / 2) * (outline[a..<min(b, outline.count)].max() ?? 0)
                guard h > 0 else { continue }
                let played = Double(col) / r.width < progress
                c.fill(CGRect(x: r.minX + Double(col), y: mid - h, width: 1, height: 2 * h), played ? RGB(120, 70, 60) : Dozer.edge)
                c.fill(CGRect(x: r.minX + Double(col), y: mid - h * 0.4, width: 1, height: max(1, h * 0.8)),
                       played ? RGB(150, 150, 156) : Dozer.core)
            }
        }
        for mark in track.marks {
            guard let pad = mark.pad else { continue }
            cueFlag(pad, mark.color, (r.minX + r.width * mark.at).rounded(), r.minY - 12, c, size: 10)
        }
        // What the waveform above shows: 480 columns of five points.
        let shown = Double(Pixels.width * pointsPerPixel) / Wave.pointsPerSecond
        let bw = max(6, r.width * shown / max(shown, track.length ?? 0))
        c.stroke(CGRect(x: r.minX + r.width * progress - bw / 2, y: r.minY - 1, width: bw, height: r.height + 2), Dozer.white, width: 1.5)
    }
}

/// The outline of djay's overview pictures, column by column (0...1 of the
/// half height), worked out once per picture.
final class Outline: @unchecked Sendable {
    static let shared = Outline()
    private let lock = NSLock()
    private var cache: [Int: [Double]] = [:]

    func heights(_ art: Art) -> [Double]? {
        lock.lock()
        defer { lock.unlock() }
        if let known = cache[art.id] { return known }
        let w = art.image.width, h = art.image.height
        guard w > 0, h > 1, let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data else { return nil }
        ctx.draw(art.image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let px = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        let heights = (0..<w).map { x -> Double in
            // The first row from the top with some ink in it.
            let top = (0..<h / 2).first { y in px[(y * w + x) * 4 + 3] > 40 } ?? h / 2
            return Double(h / 2 - top) / Double(h / 2)
        }
        if cache.count > 16 { cache.removeAll() }
        cache[art.id] = heights
        return heights
    }
}
