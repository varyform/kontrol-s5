import S5Kit
import SwiftUI

/// One control drawn on the editor's S5, in points on a 1200 × 770 top
/// panel (measured off a photo of the real unit).
struct Part: Identifiable {
    enum Kind { case button, transport, pad, small, knob, filterKnob, encoder, tempo, fader, crossfader, strip }

    let kind: Kind
    /// The S5 inputs it carries: a turn and a push for encoders.
    let names: [String]
    let center: CGPoint
    let size: CGSize
    let tint: Color
    /// What the editor calls it, e.g. "Left PLAY".
    let title: String
    /// Where the legend goes when it doesn't fit on the control.
    var legend: Legend.Spot = .inside

    var id: String { names[0] }
    var name: String { names[0] }
    var frame: CGRect { CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height) }
}

enum Legend {
    enum Spot { case inside, at(CGPoint, width: CGFloat, align: HorizontalAlignment) }
}

enum S5Parts {
    static let size = CGSize(width: 1200, height: 770)
    static let orange = Color(red: 1, green: 0.55, blue: 0.15)
    static let blue = Color(red: 0.25, green: 0.62, blue: 1)
    static let green = Color(red: 0.25, green: 0.85, blue: 0.4)
    static let white = Color(white: 0.9)
    static let cyan = Color(red: 0.2, green: 0.8, blue: 0.9)

    /// Mixer column centres, in the S5's C A B D order.
    static let columns: [(deck: String, x: CGFloat)] = [("c", 405), ("a", 505), ("b", 695), ("d", 795)]
    static let deckOrigin: [Side: CGFloat] = [.left: 0, .right: 840]
    static let screen = CGRect(x: 66, y: 176, width: 234, height: 132)

    static let all: [Part] = deck(.left) + deck(.right) + mixer

    static func part(_ name: String) -> Part? { all.first { $0.names.contains(name) } }

    private static func deck(_ side: Side) -> [Part] {
        let ox = deckOrigin[side]!
        let p = side == .left ? "left_" : "right_"
        let who = side == .left ? "Left " : "Right "
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x, y: y) }
        func part(_ kind: Part.Kind, _ names: [String], _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat,
                  _ tint: Color, _ title: String, _ legend: Legend.Spot = .inside) -> Part {
            Part(kind: kind, names: names.map { p + $0 }, center: at(x, y), size: CGSize(width: w, height: h),
                 tint: tint, title: who + title, legend: legend)
        }
        var v: [Part] = []
        let xs: [CGFloat] = [60, 139, 219, 298]
        for i in 0..<4 {
            v.append(part(.knob, ["fx_dial_\(i + 1)"], xs[i], 60, 42, 42, orange, "FX knob \(i + 1)",
                          .at(at(xs[i], 92), width: 76, align: .center)))
            v.append(part(.button, ["fx_\(i + 1)"], xs[i], 122, 60, 22, orange, "FX button \(i + 1)"))
        }
        // Screen buttons, legends on the screen beside them.
        let rows: [CGFloat] = [190, 225, 260, 295]
        for (i, n) in ["settings", "display_1", "display_2", "perf_mode_1"].enumerated() {
            v.append(part(.small, [n], 33, rows[i], 22, 22, orange, "screen button \(i + 1) (left)",
                          .at(at(screen.minX + 6, rows[i]), width: 104, align: .leading)))
        }
        for (i, n) in ["view", "display_3", "display_4", "perf_mode_2"].enumerated() {
            v.append(part(.small, [n], 327, rows[i], 22, 22, orange, "screen button \(i + 1) (right)",
                          .at(at(screen.maxX - 6, rows[i]), width: 104, align: .trailing)))
        }
        v.append(part(.encoder, ["browse", "browse_push"], 62, 372, 54, 54, white, "BROWSE",
                      .at(at(62, 336), width: 100, align: .center)))
        v.append(part(.small, ["back"], 113, 372, 22, 22, blue, "◀ (back)", .at(at(113, 397), width: 70, align: .center)))
        v.append(part(.button, ["deck"], 180, 372, 66, 22, blue, "DECK"))
        v.append(part(.encoder, ["loop_encoder", "loop_push"], 298, 372, 54, 54, white, "LOOP",
                      .at(at(298, 336), width: 100, align: .center)))
        for (i, (n, title, tint)) in [("hotcue", "HOTCUE", blue), ("freeze", "FREEZE", blue), ("remix", "REMIX", white),
                                      ("flux", "FLUX", orange)].enumerated() {
            v.append(part(.button, [n], xs[i], 422, 60, 22, tint, title))
        }
        for k in 0..<8 {
            v.append(part(.pad, ["pad_\(k + 1)"], xs[k % 4], k < 4 ? 478 : 556, 68, 68, blue, "pad \(k + 1)"))
        }
        v.append(part(.strip, ["touchstrip"], 180, 640, 288, 34, blue, "touchstrip"))
        for (i, (n, title, tint)) in [("shift", "SHIFT", white), ("sync", "SYNC", green), ("cue", "CUE", blue),
                                      ("play", "PLAY", green)].enumerated() {
            v.append(part(.transport, [n], xs[i], 712, 64, 38, tint, title))
        }
        return v
    }

    private static var mixer: [Part] {
        var v: [Part] = []
        func legend(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat = 92) -> Legend.Spot { .at(CGPoint(x: x, y: y), width: w, align: .center) }
        for (deck, x) in columns {
            let D = deck.uppercased()
            func part(_ kind: Part.Kind, _ name: String, _ cx: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ tint: Color,
                      _ title: String, _ spot: Legend.Spot = .inside) -> Part {
                Part(kind: kind, names: [name], center: CGPoint(x: cx, y: y), size: CGSize(width: w, height: h), tint: tint,
                     title: "\(D) \(title)", legend: spot)
            }
            v.append(part(.knob, "mixer_gain_\(deck)", x, 58, 36, 36, white, "GAIN", legend(x, 86)))
            v.append(part(.small, "mixer_fx_\(deck)_left", x - 15, 112, 22, 18, orange, "◀ under GAIN", legend(x - 22, 129, 46)))
            v.append(part(.small, "mixer_fx_\(deck)_right", x + 15, 112, 22, 18, orange, "▶ under GAIN", legend(x + 22, 129, 46)))
            for (n, title, y) in [("hi", "HI", 160.0), ("mid", "MID", 222.0), ("low", "LOW", 284.0)] {
                v.append(part(.knob, "mixer_eq_\(n)_\(deck)", x, y, 36, 36, white, title, legend(x, y + 28)))
            }
            v.append(part(.filterKnob, "mixer_filter_\(deck)", x, 362, 46, 46, orange, "FILTER knob", legend(x, 396)))
            let left = deck == "c" || deck == "a"
            v.append(part(.small, "mixer_filter_on_\(deck)", x + (left ? -22 : 22), 422, 18, 18, orange, "FILTER ON",
                          .at(CGPoint(x: x + (left ? -10 : 10), y: 422), width: 60, align: left ? .leading : .trailing)))
            v.append(part(.button, "mixer_cue_\(deck)", x, 456, 58, 20, blue, "CUE"))
            v.append(part(.fader, "mixer_fader_\(deck)", x, 570, 50, 150, white, "fader", legend(x, 660)))
        }
        func center(_ kind: Part.Kind, _ name: String, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ tint: Color, _ title: String,
                    _ spot: Legend.Spot = .inside, names: [String]? = nil, x: CGFloat = 600) -> Part {
            Part(kind: kind, names: names ?? [name], center: CGPoint(x: x, y: y), size: CGSize(width: w, height: h),
                 tint: tint, title: title, legend: spot)
        }
        v.append(center(.knob, "master_volume", 58, 36, 36, cyan, "MAIN", legend(600, 86)))
        v.append(center(.small, "mixer_snap", 112, 22, 18, blue, "SNAP (S)", legend(578, 129, 50), x: 585))
        v.append(center(.small, "mixer_quantize", 112, 22, 18, blue, "QUANTIZE (Q)", legend(622, 129, 50), x: 615))
        v.append(center(.knob, "booth_volume", 172, 36, 36, cyan, "BOOTH", legend(600, 200)))
        v.append(center(.tempo, "tempo_encoder", 252, 52, 52, cyan, "TEMPO", legend(600, 288), names: ["tempo_encoder", "tempo_push"]))
        v.append(center(.knob, "phones_mix", 322, 36, 36, cyan, "CUE MIX", legend(600, 350)))
        v.append(center(.knob, "phones_volume", 392, 36, 36, cyan, "CUE VOL", legend(600, 420)))
        v.append(center(.button, "mixer_aux_toggle", 456, 58, 20, green, "AUX"))
        v.append(center(.crossfader, "crossfader", 712, 130, 40, white, "crossfader", legend(600, 748, 140)))
        return v
    }
}
