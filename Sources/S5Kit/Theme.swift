/// How the deck screens look. The screens show 16-bit colour, so themes
/// work with gradients and fine textures rather than many colours; themes
/// with gradients are dithered so they don't band.
public struct Theme: Identifiable, Equatable, Sendable {
    public enum Texture: Equatable, Sendable {
        case none
        /// Random per-pixel brightness, like film grain.
        case grain(Double)
        /// Long horizontal streaks, like brushed aluminium.
        case brushed(Double)
        /// A twill weave of small diagonal cells.
        case carbon(Double)
        /// Darker every third row, like a CRT.
        case scanlines(Double)
        /// A faint dot grid.
        case dots(spacing: Int, Double)
    }

    /// Where things go: `tiles` is the original grid, `orbit` puts the deck in
    /// a round platter with progress and level around it.
    /// `radio` is an old receiver: VU meter, tuning dial, piano keys.
    /// `spec` is a black instrument panel: thin numerals, a dot grid, keycaps.
    /// `commander` is a Norton/Volkov Commander or Far Manager text screen.
    /// `matrix` is green code raining down a black screen.
    /// `drummer` is a drummer's studio: wood-slat wall, drums for pads, and a
    /// tiny bearded drummer playing as hard as the deck is loud.
    /// `bulldozer` is after Traktor's own S5 screen (`Bulldozer.swift`).
    /// The rest are in `Skins.swift`: a departures board, a till receipt, a
    /// metro line, a poster, a notebook and a cassette.
    public enum Layout: Sendable { case tiles, orbit, radio, spec, commander, matrix, drummer, waveform, bulldozer }
    public enum SkinLayout: Sendable { case departures, receipt, transit, poster, notebook, cassette }
    public enum PadStyle: Sendable { case flat, bevel, glow }
    public enum MeterStyle: Sendable { case bar, segments }
    public enum FontDesign: Sendable, Equatable {
        case standard, rounded, monospaced, futura
        /// Fonts by PostScript name, for regular and for semibold or bold.
        case named(String, bold: String)
    }

    public let id: String
    public let name: String
    var layout: Layout = .tiles
    var skin: SkinLayout? = nil
    /// Tiles and pads run to the screen's edges with hairline seams.
    var flush = false
    /// Background gradient, top to bottom.
    let background: [RGB]
    let texture: Texture
    /// Darkening towards the corners, 0...1.
    let vignette: Double
    let panel: (top: RGB, bottom: RGB)
    let panelBorder: RGB?
    let activePanel: (top: RGB, bottom: RGB)
    let radius: Double
    let text: RGB
    let muted: RGB
    let positive: RGB
    let warning: RGB
    let padStyle: PadStyle
    let meter: MeterStyle
    let font: FontDesign
    /// A soft shadow under text, for legibility on textures.
    let textShadow: Bool
    public let dither: Bool

    public static func == (a: Theme, b: Theme) -> Bool { a.id == b.id }

    /// Whether a playing track's waveform scrolls, so its screen redraws every frame.
    public var scrolls: Bool { layout == .waveform || layout == .bulldozer }

    public static let classic = Theme(
        id: "classic", name: "Classic", flush: true,
        background: [RGB(8, 8, 12)], texture: .none, vignette: 0,
        panel: (RGB(28, 28, 36), RGB(28, 28, 36)), panelBorder: nil,
        activePanel: (RGB(20, 70, 35), RGB(20, 70, 35)), radius: 0,
        text: RGB(235, 235, 240), muted: RGB(120, 120, 135),
        positive: RGB(40, 210, 90), warning: RGB(255, 140, 20),
        padStyle: .flat, meter: .bar, font: .standard, textShadow: false, dither: false)

    public static let graphite = Theme(
        id: "graphite", name: "Graphite",
        background: [RGB(46, 48, 54), RGB(22, 23, 27)], texture: .brushed(0.11), vignette: 0.35,
        panel: (RGB(58, 61, 69), RGB(34, 36, 41)), panelBorder: RGB(78, 82, 92),
        activePanel: (RGB(40, 96, 60), RGB(22, 58, 36)), radius: 6,
        text: RGB(240, 241, 244), muted: RGB(150, 154, 165),
        positive: RGB(90, 225, 130), warning: RGB(255, 160, 60),
        padStyle: .bevel, meter: .segments, font: .standard, textShadow: true, dither: true)

    public static let carbon = Theme(
        id: "carbon", name: "Carbon",
        background: [RGB(26, 26, 28), RGB(10, 10, 11)], texture: .carbon(0.24), vignette: 0.45,
        panel: (RGB(40, 40, 44), RGB(18, 18, 20)), panelBorder: RGB(64, 64, 70),
        activePanel: (RGB(110, 52, 10), RGB(60, 26, 4)), radius: 3,
        text: RGB(245, 245, 245), muted: RGB(140, 140, 146),
        positive: RGB(255, 150, 40), warning: RGB(255, 70, 50),
        padStyle: .bevel, meter: .segments, font: .standard, textShadow: true, dither: true)

    public static let midnight = Theme(
        id: "midnight", name: "Midnight",
        background: [RGB(16, 30, 62), RGB(4, 7, 18)], texture: .dots(spacing: 6, 0.12), vignette: 0.4,
        panel: (RGB(26, 44, 86), RGB(12, 20, 44)), panelBorder: RGB(46, 76, 140),
        activePanel: (RGB(16, 96, 120), RGB(8, 46, 66)), radius: 10,
        text: RGB(230, 240, 255), muted: RGB(120, 145, 190),
        positive: RGB(70, 220, 255), warning: RGB(255, 120, 200),
        padStyle: .glow, meter: .segments, font: .rounded, textShadow: true, dither: true)

    public static let studio = Theme(
        id: "studio", name: "Studio",
        background: [RGB(52, 38, 28), RGB(20, 14, 10)], texture: .grain(0.12), vignette: 0.5,
        panel: (RGB(70, 54, 42), RGB(38, 28, 21)), panelBorder: RGB(98, 78, 60),
        activePanel: (RGB(86, 92, 40), RGB(46, 50, 20)), radius: 5,
        text: RGB(250, 238, 214), muted: RGB(176, 150, 122),
        positive: RGB(200, 230, 110), warning: RGB(255, 176, 70),
        padStyle: .bevel, meter: .segments, font: .standard, textShadow: true, dither: true)

    public static let arcade = Theme(
        id: "arcade", name: "Arcade",
        background: [RGB(34, 10, 48), RGB(6, 2, 14)], texture: .scanlines(0.22), vignette: 0.55,
        panel: (RGB(48, 18, 70), RGB(20, 6, 32)), panelBorder: RGB(150, 50, 200),
        activePanel: (RGB(10, 100, 90), RGB(4, 50, 46)), radius: 2,
        text: RGB(255, 240, 255), muted: RGB(190, 130, 220),
        positive: RGB(60, 255, 210), warning: RGB(255, 60, 170),
        padStyle: .glow, meter: .segments, font: .monospaced, textShadow: true, dither: true)

    /// A different layout: a platter dial for the deck, a pitch-fader scale
    /// for tempo, slim chips for loop and jump. Ink and copper.
    public static let orbit = Theme(
        id: "orbit", name: "Orbit", layout: .orbit,
        background: [RGB(20, 22, 30), RGB(6, 7, 10)], texture: .grain(0.05), vignette: 0.5,
        panel: (RGB(32, 35, 46), RGB(18, 20, 27)), panelBorder: RGB(52, 57, 74),
        activePanel: (RGB(120, 66, 30), RGB(66, 34, 14)), radius: 14,
        text: RGB(244, 238, 230), muted: RGB(132, 138, 158),
        positive: RGB(255, 156, 74), warning: RGB(120, 200, 255),
        padStyle: .glow, meter: .segments, font: .rounded, textShadow: true, dither: true)

    /// An old radio-cassette: a backlit VU meter for the level, a tuning dial
    /// for tempo and track position, chrome piano keys for the pads.
    public static let radio = Theme(
        id: "radio", name: "Radio", layout: .radio,
        background: [RGB(38, 36, 34), RGB(14, 13, 12)], texture: .grain(0.08), vignette: 0.35,
        panel: (RGB(26, 25, 24), RGB(10, 10, 10)), panelBorder: RGB(70, 66, 60),
        activePanel: (RGB(26, 25, 24), RGB(10, 10, 10)), radius: 4,
        text: RGB(236, 226, 200), muted: RGB(150, 140, 120),
        positive: RGB(110, 230, 120), warning: RGB(255, 172, 60),
        padStyle: .bevel, meter: .bar, font: .futura, textShadow: false, dither: true)

    /// A black instrument panel after spec-01: thin monospaced numerals, a dot
    /// grid for position and level, off-white keycaps tinted by their cue.
    public static let spec = Theme(
        id: "spec", name: "Spec", layout: .spec,
        background: [RGB(4, 4, 4), RGB(0, 0, 0)], texture: .none, vignette: 0,
        panel: (RGB(20, 20, 20), RGB(11, 11, 11)), panelBorder: RGB(46, 46, 46),
        activePanel: (RGB(20, 20, 20), RGB(11, 11, 11)), radius: 12,
        text: RGB(236, 236, 232), muted: RGB(128, 128, 124),
        positive: RGB(255, 70, 24), warning: RGB(255, 70, 24),
        padStyle: .bevel, meter: .segments, font: .monospaced, textShadow: false, dither: true)

    /// A DOS file manager in 80s text mode: VGA blue, double-line panels, the
    /// pads as a file listing, a function-key bar of the S5's screen buttons.
    public static let commander = Theme(
        id: "commander", name: "Commander", layout: .commander,
        background: [RGB(0, 0, 170)], texture: .none, vignette: 0,
        panel: (RGB(0, 0, 170), RGB(0, 0, 170)), panelBorder: RGB(85, 255, 255),
        activePanel: (RGB(0, 170, 170), RGB(0, 170, 170)), radius: 0,
        text: RGB(85, 255, 255), muted: RGB(0, 170, 170),
        positive: RGB(255, 255, 85), warning: RGB(255, 85, 85),
        padStyle: .flat, meter: .segments, font: .monospaced, textShadow: false, dither: false)

    /// Green code raining down a black screen, the deck as a terminal readout.
    public static let matrix = Theme(
        id: "matrix", name: "Matrix", layout: .matrix,
        background: [RGB(0, 0, 0)], texture: .none, vignette: 0,
        panel: (RGB(0, 10, 2), RGB(0, 10, 2)), panelBorder: RGB(0, 120, 40),
        activePanel: (RGB(0, 40, 12), RGB(0, 40, 12)), radius: 2,
        text: RGB(140, 255, 160), muted: RGB(0, 150, 50),
        positive: RGB(0, 255, 65), warning: RGB(200, 255, 200),
        padStyle: .flat, meter: .segments, font: .monospaced, textShadow: false, dither: true)

    /// Whether the screens keep redrawing for this theme, and how often.
    public var frameRate: Double? {
        switch layout {
        case .matrix: MatrixRain.fps
        case .drummer: 20
        default: skin == .cassette ? 20 : nil
        }
    }

    /// A drummer's studio: wood-slat wall, drums for pads, and a tiny bearded
    /// drummer playing along.
    public static let drummer = Theme(
        id: "drummer", name: "Drummer", layout: .drummer,
        background: [RGB(190, 124, 64)], texture: .none, vignette: 0,
        panel: (RGB(24, 18, 14), RGB(12, 9, 7)), panelBorder: RGB(70, 52, 38),
        activePanel: (RGB(80, 20, 24), RGB(50, 12, 14)), radius: 10,
        text: RGB(250, 244, 236), muted: RGB(176, 156, 136),
        positive: RGB(255, 48, 64), warning: RGB(255, 196, 80),
        padStyle: .bevel, meter: .bar, font: .standard, textShadow: true, dither: true)

    /// Graphite with djay's scrolling waveform, from its SYSTEM ONE feed;
    /// Graphite itself until a track sends one. Not dithered: the pattern
    /// stays put while the waveform moves through it, which crawls.
    public static let waveform = Theme(
        id: "waveform", name: "Waveform", layout: .waveform,
        background: [RGB(46, 48, 54), RGB(22, 23, 27)], texture: .brushed(0.11), vignette: 0.35,
        panel: (RGB(58, 61, 69), RGB(34, 36, 41)), panelBorder: RGB(78, 82, 92),
        activePanel: (RGB(40, 96, 60), RGB(22, 58, 36)), radius: 6,
        text: RGB(240, 241, 244), muted: RGB(150, 154, 165),
        positive: RGB(90, 225, 130), warning: RGB(255, 160, 60),
        padStyle: .bevel, meter: .segments, font: .standard, textShadow: true, dither: false)

    public static let all: [Theme] = [.classic, .graphite, .waveform, .carbon, .midnight, .studio, .arcade, .orbit, .radio, .spec,
                                      .commander, .matrix, .drummer, .bulldozer, .departures, .receipt, .transit, .poster,
                                      .notebook, .cassette]

    /// Ids themes were saved under before they were renamed.
    static let renamed = ["estepario": "drummer"]

    public static func named(_ id: String?) -> Theme {
        let id = id.map { renamed[$0] ?? $0 }
        return all.first { $0.id == id } ?? .graphite
    }
}

// MARK: - Background generation

extension Theme {
    /// The background with its texture and vignette, RGBA8. Deterministic, so
    /// the screens don't shimmer between frames.
    func backgroundPixels(width w: Int, height h: Int) -> [UInt8] {
        var px = [UInt8](repeating: 255, count: w * h * 4)
        let stops = background.count > 1 ? background : [background[0], background[0]]
        // One smooth random value per row for brushed streaks.
        let rowNoise = (0..<h).map { Self.noise($0, 7, seed: 11) }
        for y in 0..<h {
            let t = Double(y) / Double(max(1, h - 1))
            let base = Self.mix(stops[0], stops[1], t)
            for x in 0..<w {
                var shade = 1.0
                switch texture {
                case .none: break
                case let .grain(a):
                    shade += (Self.noise(x, y, seed: 3) - 0.5) * 2 * a
                case let .brushed(a):
                    // Streaks: the row's own value, stretched along x by sampling coarse noise.
                    let streak = Self.smoothNoise(Double(x) / 90, Double(y), seed: 5)
                    shade += ((rowNoise[y] - 0.5) * 0.6 + (streak - 0.5) * 1.4) * a
                    shade += (Self.noise(x, y, seed: 9) - 0.5) * a * 0.5
                case let .carbon(a):
                    let cell = 4
                    let cx = x / cell, cy = y / cell
                    let horizontal = (cx + cy) % 2 == 0
                    let f = horizontal ? Double(y % cell) / Double(cell - 1) : Double(x % cell) / Double(cell - 1)
                    shade += (sin(f * .pi) - 0.6) * a + ((cx / 2 + cy / 2) % 2 == 0 ? a * 0.3 : -a * 0.3)
                case let .scanlines(a):
                    if y % 3 == 2 { shade -= a }
                case let .dots(spacing, a):
                    if x % spacing == spacing / 2, y % spacing == spacing / 2 { shade += a * 3 }
                }
                if vignette > 0 {
                    let dx = Double(x) / Double(w) - 0.5, dy = Double(y) / Double(h) - 0.5
                    shade *= 1 - vignette * min(1, (dx * dx * 1.4 + dy * dy * 2.2))
                }
                let i = (y * w + x) * 4
                px[i] = Self.clamp(Double(base.r) * shade)
                px[i + 1] = Self.clamp(Double(base.g) * shade)
                px[i + 2] = Self.clamp(Double(base.b) * shade)
            }
        }
        return px
    }

    static func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB {
        func m(_ x: UInt8, _ y: UInt8) -> UInt8 { UInt8((Double(x) + (Double(y) - Double(x)) * t).rounded()) }
        return RGB(m(a.r, b.r), m(a.g, b.g), m(a.b, b.b))
    }

    static func clamp(_ v: Double) -> UInt8 { UInt8(max(0, min(255, v.rounded()))) }

    /// 0...1, the same for the same inputs.
    static func noise(_ x: Int, _ y: Int, seed: UInt32) -> Double {
        var h = UInt32(truncatingIfNeeded: x) &* 374_761_393 &+ UInt32(truncatingIfNeeded: y) &* 668_265_263 &+ seed &* 2_246_822_519
        h = (h ^ (h >> 13)) &* 1_274_126_177
        h ^= h >> 16
        return Double(h & 0xFFFF) / 65535
    }

    /// Value noise interpolated along x.
    static func smoothNoise(_ x: Double, _ y: Double, seed: UInt32) -> Double {
        let x0 = Int(x.rounded(.down))
        let f = x - Double(x0)
        let s = f * f * (3 - 2 * f)
        let a = noise(x0, Int(y), seed: seed), b = noise(x0 + 1, Int(y), seed: seed)
        return a + (b - a) * s
    }
}

import Foundation
