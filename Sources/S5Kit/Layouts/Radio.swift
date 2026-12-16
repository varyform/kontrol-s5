import CoreGraphics
import Foundation

extension PageRenderer {
    static let cream = RGB(236, 224, 190)
    static let ink = RGB(44, 34, 24)
    static let dialRed = RGB(214, 52, 38)
    static let amber = RGB(255, 172, 60)

    /// An old radio-cassette: VU meter top left, a front panel of lamps and
    /// windows top right, the tuning dial across the middle, piano keys below.
    static func drawRadio(_ p: Page, _ c: Canvas) {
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
        // djay's track printed on the face, where a maker's name would be.
        if let track = p.track {
            let room = face.width - 60
            c.text(c.clip(track.title, 11, room, weight: .bold), face.midX, face.maxY - 30, 11, ink, .center, weight: .bold)
            c.text(c.clip(track.artist, 9, room), face.midX, face.maxY - 15, 9, Canvas.shade(ink, 0.35), .center)
        }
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
            ("NM", p.neuralMix, t.positive),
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
        if let (left, color) = timeLeft(p.track, amber, warning: amber, red: dialRed) {
            c.text(left, r.minX + 10, lowY - 4, 11, color, weight: .bold)
        } else {
            c.text("TRACK", r.minX + 10, lowY - 2, 9, scaleColor, weight: .semibold)
        }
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
            let latched = pad.on && !p.colourPads
            c.pianoKey(CGRect(x: x, y: y + 13, width: w, height: 268 - (y + 13)), pad, pressed: latched)
        }
    }
}
