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
        if p.neuralMix { tags.append(("NM", t.positive)) }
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
    static func drawPads(_ p: Page, _ c: Canvas) {
        for (k, pad) in p.pads.enumerated() {
            c.pad(4 + (k % 4) * 119, 180 + (k / 4) * 46, 114, 42, pad)
        }
    }
}
