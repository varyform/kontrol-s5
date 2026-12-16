import CoreGraphics
import Foundation

extension PageRenderer {
    static let skin = RGB(214, 160, 124), shirt = RGB(22, 22, 24), brass = RGB(206, 160, 70)
    static let chrome = (top: RGB(236, 236, 240), bottom: RGB(120, 120, 128))

    /// The studio wall: warm wooden boards with staggered black slats, lit
    /// from the middle. Drawn once (`Backgrounds.painted`).
    static func drawStudioWall(_ c: Canvas) {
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
    static func drawDrummerLayout(_ p: Page, _ c: Canvas) {
        let t = c.theme
        let ctx = c.ctx
        let level = Double(p.meter) / 127

        // Info panel.
        let panel = CGRect(x: 8, y: 8, width: 236, height: 158)
        ctx.saveGState()
        ctx.setAlpha(0.82)
        c.gradientBox(panel, top: t.panel.top, bottom: t.panel.bottom, border: t.panelBorder, radius: 10, highlight: true)
        ctx.restoreGState()
        let letter = ["A", "B", "C", "D"][p.deck - 1], key = p.key ?? "--"
        let tags = [p.master ? "MASTER" : p.synced ? "SYNC" : nil, p.neuralMix ? "NM" : nil].compactMap { $0 }
            .joined(separator: " · ")
        c.text(key, 232, 16, 34, p.keyColor ?? t.text, .right, weight: .bold)
        c.text("KEY", 232, 54, 9, t.muted, .right, weight: .semibold)
        if let track = p.track {
            // Like a video's page: the cover as the thumbnail, the title, and who made it.
            if let art = track.art {
                c.image(art.image, CGRect(x: 18, y: 16, width: 40, height: 40), radius: 6)
                c.box(44, 42, 16, 16, t.text, radius: 4, solid: true)
                c.text(letter, 52, 45, 11, t.panel.bottom, .center, weight: .bold, shadow: false)
            } else {
                c.text(letter, 20, 18, 40, t.text, weight: .bold)
            }
            let room = 232 - max(c.width(key, 34, weight: .bold), 30) - 10 - 66
            c.text(c.clip(track.title, 14, room, weight: .bold), 66, 18, 14, t.text, weight: .bold)
            c.text(c.clip(track.artist, 11, room, weight: .semibold), 66, 36, 11, t.muted, weight: .semibold)
            playState(p.playing, 66, 52, 8, p.playing ? t.positive : t.muted, c)
            c.text(tags, 80, 51, 10, t.warning, weight: .semibold)
        } else {
            c.text(letter, 20, 18, 40, t.text, weight: .bold)
            let state = p.loaded == false ? "NO TRACK" : p.playing ? "PLAYING" : "PAUSED"
            c.text(state, 58, 20, 15, p.playing ? t.positive : t.muted, weight: .bold)
            c.text(tags, 58, 42, 11, t.warning, weight: .semibold)
        }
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
        let times = p.track.flatMap { t in t.elapsed.flatMap { e in t.remaining.map { (e, e + $0) } } }
        let bar = CGRect(x: 20, y: times == nil ? 150 : 145, width: 212, height: 4)
        if let (played, length) = times {
            c.text("\(Track.clock(played)) / \(Track.clock(length))", 20, 155, 9, t.text, weight: .semibold)
        }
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
                   latched: !p.colourPads)
        }
    }

    /// A tiny bearded drummer behind two toms, between two cymbals. How hard
    /// and fast he plays follows `level` (0...1); at rest he only breathes.
    static func drummer(_ c: Canvas, cx: Double, level: Double, time: Double) {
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

extension Canvas {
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
}
