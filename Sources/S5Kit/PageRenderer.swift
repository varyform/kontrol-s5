import CoreGraphics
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

    static func draw(_ p: Page, _ c: Canvas) {
        if p.themePicker { return drawThemePicker(c) }
        if let browser = p.browser { return drawBrowser(p, browser, c) }
        if let skin = c.theme.skin {
            switch skin {
            case .departures: return drawDepartures(p, c)
            case .receipt: return drawReceipt(p, c)
            case .transit: return drawTransit(p, c)
            case .poster: return drawPoster(p, c)
            case .notebook: return drawNotebook(p, c)
            case .cassette: return drawCassette(p, c)
            }
        }
        switch c.theme.layout {
        case .orbit: return drawOrbit(p, c)
        case .radio: return drawRadio(p, c)
        case .spec: return drawSpec(p, c)
        case .commander: return drawCommander(p, c)
        case .matrix: return drawMatrix(p, c)
        case .drummer: return drawDrummerLayout(p, c)
        case .waveform:
            if let track = p.track, let wave = track.wave { return drawWaveformLayout(p, track, wave, c) }
        case .bulldozer: return drawBulldozer(p, c)
        case .tiles: break
        }
        let t = c.theme
        let W = Pixels.width

        // Header: the track from djay's feed when there is one; otherwise the
        // deck letter, transport state, sync tags and key.
        if let track = p.track {
            drawTrackHeader(p, track, c)
        } else {
            c.box(0, 0, 64, 64, Palette.deck(p.deck), radius: t.radius > 0 ? t.radius : 0, solid: true)
            c.text(["A", "B", "C", "D"][p.deck - 1], 32, 8, 56, Palette.background, .center, weight: .bold, shadow: false)
            let state: (String, RGB) = p.loaded == false ? ("NO TRACK", t.muted)
                : p.playing ? ("PLAYING", t.positive) : ("PAUSED", t.text)
            c.text(state.0, 78, 10, 26, state.1, weight: .semibold)
            var tags: [(String, RGB)] = []
            if p.master { tags.append(("MASTER", t.warning)) } else if p.synced { tags.append(("SYNC", t.positive)) }
            if p.neuralMix { tags.append(("NM", t.positive)) }
            if p.shift { tags.append(("SHIFT", t.warning)) }
            var x = 78.0
            for (tag, color) in tags {
                c.text(tag, x, 42, 16, color)
                x += c.width(tag, 16) + 14
            }
            c.text(p.key ?? "--", 470, 8, 44, p.keyColor ?? t.text, .right, weight: .semibold)
            c.text("KEY", 470, 52, 11, t.muted, .right)
        }

        // djay's overview waveform when the feed sends one, else the level
        // meter; flush themes run everything below edge to edge.
        let flush = t.flush
        let overview = p.track?.overview != nil
        if let track = p.track, overview {
            drawOverview(track, c, CGRect(x: flush ? 0 : 4, y: 67, width: flush ? Double(W) : Double(W) - 8, height: 20))
        } else {
            c.meter(0, flush ? 64 : 68, W, 6, level: p.meter)
        }
        let tileY = overview ? (flush ? 90 : 92) : flush ? 71 : 82, tileH = 158 - tileY - (flush ? 0 : 2)
        func tileX(_ k: Int) -> Int { flush ? k * 160 : 4 + k * 159 }
        let tileW = flush ? 159 : 154

        // Tiles: tempo, loop, FX.
        let tiles: [(String, String, RGB, Bool)] = [
            (p.tempo.map { "TEMPO  ±\($0.range)%" } ?? "TEMPO",
             p.tempo.map { String(format: "%+.1f%%", $0.percent) } ?? "--", t.text, false),
            ("LOOP", p.loopSize ?? "--", t.positive, p.looping),
        ]
        for (k, (label, value, color, active)) in tiles.enumerated() {
            let x = tileX(k)
            c.panel(x, tileY, tileW, tileH, active: active)
            c.text(label, Double(x) + 10, Double(tileY) + 8, 13, t.muted)
            let size = c.fit(value, 40, Double(tileW) - 18)
            c.text(value, Double(x) + Double(tileW) / 2, Double(tileY + 17 + (tileH - 17) / 2) - size * 0.37, size, color,
                   .center, weight: .semibold)
        }
        let fx = tileX(2)
        c.panel(fx, tileY, flush ? W - fx : tileW, tileH, active: false)
        c.text("FX", Double(fx) + 10, Double(tileY) + 8, 13, p.fx ? t.text : t.muted)
        if let mix = p.wetDry { c.text("D/W \(mix)", Double(fx + tileW) - 10, Double(tileY) + 8, 13, t.muted, .right) }
        // Shorter tiles under the waveform take shorter slot buttons.
        c.fxSlots(flush ? CGRect(x: Double(fx) + 14, y: Double(tileY) + (overview ? 26 : 34), width: 132, height: overview ? 34 : 42)
                        : CGRect(x: 334, y: overview ? Double(tileY) + 26 : 110, width: 130, height: overview ? 30 : 36),
                  p, on: t.positive, radius: Double(t.radius) / 2)

        // Pads: two rows of four, as on the hardware.
        c.text(modeName(p), flush ? 10 : 6, flush ? 163 : 162, 13, t.muted)
        if let track = p.track { drawSections(track, c, y: flush ? 163 : 162, right: flush ? 470 : 474) }
        drawPads(p, c)
    }

    /// The pads' mode as the screens name it; Shift in sampler mode shows the Instant FX pads.
    static func modeName(_ p: Page) -> String {
        p.instantFX ? (p.fxHold ? "FX PADS · HOLD" : "FX PADS") : modeName(p.mode)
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
    static func drawPads(_ p: Page, _ c: Canvas) {
        for (k, pad) in p.pads.enumerated() {
            if c.theme.flush {
                c.pad((k % 4) * 120, 177 + (k / 4) * 48, k % 4 == 3 ? 120 : 119, 47, pad)
            } else {
                c.pad(4 + (k % 4) * 119, 180 + (k / 4) * 46, 114, 42, pad)
            }
        }
    }
}
