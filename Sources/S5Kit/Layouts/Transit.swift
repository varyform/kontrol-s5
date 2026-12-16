import CoreGraphics
import Foundation

extension PageRenderer {
    /// A metro line on a light sign: the track as the line with a "you are
    /// here" marker, the loop as a circular service, the pads as route bullets.
    static func drawTransit(_ p: Page, _ c: Canvas) {
        let t = c.theme
        let ink = t.text, grey = t.muted, line = t.positive, rail = RGB(201, 198, 189), paper = RGB(247, 246, 242)
        let rule = t.panelBorder ?? rail

        // Route bullet, where we're headed, the key as the fare zone.
        c.circle(29, 30, 17, ink)
        c.text(["A", "B", "C", "D"][p.deck - 1], 29, 30 - 20 * 0.36, 20, paper, .center, weight: .bold, shadow: false)
        let progress = p.progress ?? 0
        let track = p.track
        let title = track.map { c.clip($0.title, 15, 360, weight: .bold) } ?? (p.loaded == false ? "No track loaded"
            : p.playing ? "Playing, towards the end of the track" : "Paused at \(Int(progress * 100))% of the track")
        c.text(title, 56, 16, c.fit(title, 15, 360), ink, weight: .bold, shadow: false)
        let tags = [p.master ? "MASTER" : p.synced ? "SYNC" : nil, p.neuralMix ? "NM" : nil, p.shift ? "SHIFT" : nil].compactMap { $0 }
        var parts: [(String, RGB, Canvas.Weight)] = []
        // With djay's track: the artist and the time to the end of the line,
        // before the changes; the line's name makes way.
        if let track {
            parts.append((c.clip(track.artist, 9, 150) + " · ", grey, .regular))
            if let (left, color) = timeLeft(track, ink, warning: t.warning, format: { Track.clock($0) }) {
                parts += [("End of the line in ", grey, .regular), (left, color, .bold), (" · ", grey, .regular)]
            }
        }
        if !tags.isEmpty {
            parts.append(("Change here for ", grey, .regular))
            for (k, tag) in tags.enumerated() {
                if k > 0 { parts.append((k == tags.count - 1 ? " and " : ", ", grey, .regular)) }
                parts.append((tag, ink, .bold))
            }
            parts.append((" · ", grey, .regular))
        }
        if track == nil { parts.append((modeName(p).capitalized + " line", grey, .regular)) }
        if parts.last?.0.hasSuffix(" · ") == true, let last = parts.popLast() {
            parts.append((c.clip(String(last.0.dropLast(3)), 9, 400), last.1, last.2))
        }
        c.runs(parts, 56, 36, 9)
        let key = p.key ?? "--", zone = p.keyColor ?? RGB(120, 120, 120)
        let kw = c.width(key, 16, weight: .bold) + 14
        c.text("ZONE", 448, 13, 7, grey, .center, weight: .semibold, shadow: false, kern: 1.5)
        c.fill(CGRect(x: 448 - kw / 2, y: 22, width: kw, height: 21), zone, radius: 4)
        c.text(key, 448, 32.5 - 16 * 0.36, 16, Canvas.ink(on: zone), .center, weight: .bold, shadow: false)

        // The line: travelled in colour, to go in grey. Its stops are djay's
        // cues, as interchanges in their colours, or else every quarter;
        // a name that would run into the one before is left off.
        let x0 = 20.0, length = 440.0, y = 98.0
        c.fill(CGRect(x: x0, y: y - 4, width: length, height: 8), rail, radius: 4)
        c.fill(CGRect(x: x0, y: y - 4, width: max(8, length * progress), height: 8), line, radius: 4)
        let marks = track?.marks.filter { $0.at > 0.01 && $0.at < 0.99 } ?? []
        typealias Stop = (at: Double, name: String, color: RGB?)
        var stops: [Stop] = [(0, "Start", nil)]
        if marks.isEmpty {
            stops += [0.25, 0.5, 0.75].map { f -> Stop in (f, "\(Int(f * 100))%", nil) }
        } else {
            stops += marks.map { m -> Stop in (m.at, m.name.isEmpty ? "Cue" : m.name, m.color) }
        }
        stops.append((1, "End", nil))
        var labelEnd = -Double.infinity
        for (f, label, color) in stops {
            let x = x0 + length * f
            c.circle(x, y, 7, color ?? (f <= progress ? line : RGB(161, 157, 146)))
            c.circle(x, y, 4, paper)
            let w = c.width(label, 8)
            guard x - w / 2 > labelEnd + 4 else { continue }
            c.text(label, x, 110, 8, f <= progress && color != nil ? grey : color == nil ? grey : ink, .center, shadow: false)
            labelEnd = x + w / 2
        }
        let mx = x0 + length * progress
        if p.looping || p.loopSize != nil {
            let looping = p.looping, label = "LOOP \(p.loopSize ?? "--")" + (looping ? " · circular service" : "")
            if looping {
                c.ctx.setStrokeColor(Canvas.color(line))
                c.ctx.setLineWidth(2)
                c.ctx.addArc(center: CGPoint(x: mx, y: 85), radius: 25, startAngle: .pi, endAngle: 0, clockwise: false)
                c.ctx.strokePath()
            }
            let lw = c.width(label, 9, weight: .bold)
            let lx = mx + 32 + lw > 468 ? mx - 32 - lw : mx + 32
            c.text(label, lx, 61, 9, looping ? line : grey, weight: .bold, shadow: false)
        }
        c.circle(mx, y, 13, ink)
        c.circle(mx, y, 11, paper)
        c.circle(mx, y, 7, ink)

        // Running fast or slow, which FX lines run, how crowded it is.
        c.fill(CGRect(x: 12, y: 130, width: 456, height: 1), rule)
        c.fill(CGRect(x: 12, y: 151, width: 456, height: 1), rule)
        let pct = p.tempo?.percent ?? 0
        let pace = p.tempo == nil ? "--" : abs(pct) < 0.05 ? "on time" : String(format: "%.1f%% %@", abs(pct), pct > 0 ? "fast" : "slow")
        var x = c.runs([("Running ", grey, .regular), (pace, ink, .bold), (p.tempo.map { " (±\($0.range))" } ?? "", grey, .regular)],
                       12, 137, 9) + 14
        let fx: [(String, RGB, Canvas.Weight)] = p.fx ? [("FX lines ", grey, .regular), (fxList(p) ?? "none", ink, .bold)]
            + (p.wetDry.map { [(" · mix ", grey, .regular), ($0, ink, .bold)] } ?? []) : [("FX lines closed", grey, .regular)]
        x = c.runs(fx, x, 137, 9)
        let lit = Int((Double(p.meter) / 127 * 5).rounded())
        for k in 0..<5 {
            let h = 5 + Double(k) * 2
            c.fill(CGRect(x: 444 + Double(k) * 5, y: 147 - h, width: 4, height: h), k < lit ? (k >= 3 ? t.warning : line) : rail)
        }
        c.text("Crowding", 439, 137, 9, grey, .right, shadow: false)

        // Pads as route bullets, two rows of four.
        let w = (456 - 18) / 4.0
        for (k, pad) in p.pads.enumerated() {
            let r = CGRect(x: 12 + Double(k % 4) * (w + 6), y: 160 + Double(k / 4) * 42, width: w, height: 36)
            c.fill(r, RGB(255, 255, 255), radius: 18)
            c.stroke(r, pad.on ? pad.color : rail, width: 2, radius: 18, dash: pad.on ? [] : [4, 3])
            let bullet = pad.on ? pad.color : RGB(231, 228, 220)
            c.circle(r.minX + 18, r.midY, 13, bullet)
            c.text("\(k + 1)", r.minX + 18, r.midY - 12 * 0.36, 12, pad.on ? Canvas.ink(on: bullet) : grey, .center,
                   weight: .bold, shadow: false)
            let name = pad.on || !cueMode(p) ? (p.mode == .hotcue && Int(pad.label) != nil ? "Hotcue \(k + 1)" : pad.label.capitalized) : "No service"
            c.text(name, r.minX + 36, r.midY - 9 * 0.36, c.fit(name, 9, w - 42), pad.on ? ink : grey, weight: .semibold,
                   shadow: false)
        }
    }
}
