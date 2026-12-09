import CoreGraphics
import Foundation

/// Themes that each draw the deck as something else entirely.
extension Theme {
    /// A split-flap departures board: the pads are departures, set cues on
    /// time, empty ones cancelled; the key is the gate.
    public static let departures = Theme(
        id: "departures", name: "Departures", skin: .departures,
        background: [RGB(11, 11, 12)], texture: .none, vignette: 0,
        panel: (RGB(29, 29, 31), RGB(29, 29, 31)), panelBorder: RGB(42, 42, 46),
        activePanel: (RGB(29, 29, 31), RGB(29, 29, 31)), radius: 2,
        text: RGB(245, 196, 49), muted: RGB(154, 154, 160),
        positive: RGB(95, 224, 122), warning: RGB(255, 107, 94),
        padStyle: .flat, meter: .segments, font: .monospaced, textShadow: false, dither: false)

    /// A till receipt printing out of a slot and running off the screen.
    public static let receipt = Theme(
        id: "receipt", name: "Receipt", skin: .receipt,
        background: [RGB(30, 29, 27), RGB(18, 17, 16)], texture: .grain(0.05), vignette: 0.3,
        panel: (RGB(244, 239, 227), RGB(244, 239, 227)), panelBorder: nil,
        activePanel: (RGB(244, 239, 227), RGB(244, 239, 227)), radius: 0,
        text: RGB(35, 33, 29), muted: RGB(107, 102, 92),
        positive: RGB(95, 224, 122), warning: RGB(208, 47, 181),
        padStyle: .flat, meter: .bar, font: .named("CourierNewPSMT", bold: "CourierNewPS-BoldMT"),
        textShadow: false, dither: true)

    /// The track as a metro line, light as a station sign.
    public static let transit = Theme(
        id: "transit", name: "Transit", skin: .transit,
        background: [RGB(247, 246, 242)], texture: .none, vignette: 0,
        panel: (RGB(255, 255, 255), RGB(255, 255, 255)), panelBorder: RGB(217, 214, 205),
        activePanel: (RGB(255, 255, 255), RGB(255, 255, 255)), radius: 17,
        text: RGB(20, 20, 20), muted: RGB(85, 83, 77),
        positive: RGB(0, 133, 90), warning: RGB(224, 160, 0),
        padStyle: .flat, meter: .segments, font: .standard, textShadow: false, dither: false)

    /// A Swiss poster in the key's colour, the key itself too big to fit.
    public static let poster = Theme(
        id: "poster", name: "Poster", skin: .poster,
        background: [RGB(224, 75, 192)], texture: .none, vignette: 0,
        panel: (RGB(17, 17, 17), RGB(17, 17, 17)), panelBorder: nil,
        activePanel: (RGB(17, 17, 17), RGB(17, 17, 17)), radius: 0,
        text: RGB(17, 17, 17), muted: RGB(17, 17, 17),
        positive: RGB(255, 255, 255), warning: RGB(255, 255, 255),
        padStyle: .flat, meter: .bar, font: .named("HelveticaNeue-Medium", bold: "HelveticaNeue-CondensedBlack"),
        textShadow: false, dither: false)

    /// Ruled paper and a ballpoint: nothing straight.
    public static let notebook = Theme(
        id: "notebook", name: "Notebook", skin: .notebook,
        background: [RGB(251, 248, 238)], texture: .none, vignette: 0,
        panel: (RGB(251, 248, 238), RGB(251, 248, 238)), panelBorder: nil,
        activePanel: (RGB(251, 248, 238), RGB(251, 248, 238)), radius: 0,
        text: RGB(43, 58, 103), muted: RGB(140, 148, 178),
        positive: RGB(43, 58, 103), warning: RGB(217, 74, 58),
        padStyle: .flat, meter: .bar, font: .named("Noteworthy-Light", bold: "Noteworthy-Bold"),
        textShadow: false, dither: false)

    /// The deck as a cassette: the reels hold what's left of the track and
    /// turn while it plays.
    public static let cassette = Theme(
        id: "cassette", name: "Cassette", skin: .cassette,
        background: [RGB(24, 22, 20), RGB(14, 13, 12)], texture: .grain(0.05), vignette: 0.3,
        panel: (RGB(52, 48, 43), RGB(36, 33, 30)), panelBorder: RGB(74, 69, 62),
        activePanel: (RGB(52, 48, 43), RGB(36, 33, 30)), radius: 10,
        text: RGB(233, 226, 208), muted: RGB(139, 130, 115),
        positive: RGB(95, 224, 122), warning: RGB(245, 196, 49),
        padStyle: .bevel, meter: .segments, font: .monospaced, textShadow: false, dither: true)
}

// MARK: - Shared by the skins

extension PageRenderer {
    static func stateWord(_ p: Page) -> String { p.loaded == false ? "NO TRACK" : p.playing ? "PLAYING" : "PAUSED" }

    /// The pad's name: hotcues are only numbered, so they get a word.
    static func padName(_ p: Page, _ k: Int) -> String { p.mode == .hotcue ? "CUE \(p.pads[k].label)" : p.pads[k].label }

    /// Whether the pad mode's pads are set (cues, phrases) rather than switched on.
    static func cueMode(_ p: Page) -> Bool { p.mode == .hotcue || p.mode == .sections }

    static func tempoText(_ p: Page) -> String { p.tempo.map { String(format: "%+.1f%%", $0.percent) } ?? "--" }

    /// The FX slots that are on, as "1 · 3", or nil.
    static func fxList(_ p: Page, _ separator: String = " · ") -> String? {
        let on = (0..<3).filter { p.fxSlots[$0] }.map { "\($0 + 1)" }
        return on.isEmpty ? nil : on.joined(separator: separator)
    }
}

extension Canvas {
    func fill(_ r: CGRect, _ c: RGB, alpha: Double = 1, radius: Double = 0) {
        ctx.setFillColor(Self.color(c, alpha))
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: min(radius, r.width / 2), cornerHeight: min(radius, r.height / 2),
                           transform: nil))
        ctx.fillPath()
    }

    func stroke(_ r: CGRect, _ c: RGB, width: Double, radius: Double = 0, dash: [CGFloat] = []) {
        ctx.saveGState()
        ctx.setStrokeColor(Self.color(c))
        ctx.setLineWidth(width)
        ctx.setLineDash(phase: 0, lengths: dash)
        let i = r.insetBy(dx: width / 2, dy: width / 2)
        ctx.addPath(CGPath(roundedRect: i, cornerWidth: min(radius, i.width / 2), cornerHeight: min(radius, i.height / 2),
                           transform: nil))
        ctx.strokePath()
        ctx.restoreGState()
    }

    func circle(_ cx: Double, _ cy: Double, _ r: Double, _ c: RGB) {
        ctx.setFillColor(Self.color(c))
        ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r))
    }

    /// Text in runs of differing colour or weight, left to right; returns where it ends.
    @discardableResult
    func runs(_ parts: [(String, RGB, Weight)], _ x: Double, _ top: Double, _ size: Double, face: String? = nil) -> Double {
        var x = x
        for (s, color, weight) in parts {
            text(s, x, top, size, color, weight: weight, shadow: false, face: face)
            x += width(s, size, weight: weight, face: face)
        }
        return x
    }

    /// Draws `body` rotated by `degrees` about (`x`, `y`).
    func rotated(_ degrees: Double, about x: Double, _ y: Double, _ body: () -> Void) {
        ctx.saveGState()
        ctx.translateBy(x: x, y: y)
        ctx.rotate(by: degrees * .pi / 180)
        ctx.translateBy(x: -x, y: -y)
        body()
        ctx.restoreGState()
    }
}
