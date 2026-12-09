import S5Kit
import SwiftUI

/// One control: drawn in its S5 colours, lit while it's in use, its legend
/// on it when it fits. Clicking it opens its editor.
struct PartView: View {
    let model: EditorModel
    let part: Part
    var scale: CGFloat = 1

    private var live: Bool { model.isLive(part) }
    private var lit: Bool { live || model.isLit(part.name) }
    private var focused: Bool { model.hovered == part.id || model.selected == part.id }

    var body: some View {
        control
            .frame(width: part.size.width, height: part.size.height)
            .overlay {
                RoundedRectangle(cornerRadius: round ? part.size.width / 2 : 5)
                    .strokeBorder(Color.white.opacity(focused ? 0.9 : 0), lineWidth: 1.5)
                    .padding(-3)
            }
            .overlay(alignment: .topTrailing) {
                if model.isEdited(part) {
                    Circle().fill(Color.yellow).frame(width: 6, height: 6).offset(x: 4, y: -4)
                }
            }
            .scaleEffect(live ? 0.95 : 1)
            .scaleEffect(scale)
            .frame(width: part.size.width * scale, height: part.size.height * scale)
            .contentShape(Rectangle())
            .onTapGesture { tap() }
            .onHover { inside in
                if inside { model.hovered = part.id } else if model.hovered == part.id { model.hovered = nil }
            }
            .help(model.label(part.name))
            .contextMenu { menu }
            .popover(isPresented: Binding(get: { model.selected == part.id }, set: { if !$0 { model.selected = nil } }),
                     arrowEdge: .bottom) {
                ActionPicker(model: model, part: part)
            }
            .position(x: part.center.x * scale, y: part.center.y * scale)
            .animation(.easeOut(duration: 0.08), value: live)
    }

    @ViewBuilder private var menu: some View {
        Button("Edit…") { model.selected = part.id }
        let edits = model.edits(part)
        if edits.isEmpty {
            Button("Reset to Default") {}.disabled(true)
        } else if edits.count == 1 {
            Button("Reset to Default") { model.set(nil, for: edits[0].slot) }
        } else {
            ForEach(edits, id: \.slot) { edit in
                Button("Reset \(edit.label) to Default") { model.set(nil, for: edit.slot) }
            }
            Button("Reset All of These") {
                model.change("Reset Control") { m in for e in edits { m.actions[e.slot.id] = nil } }
            }
        }
    }

    private var round: Bool {
        switch part.kind {
        case .knob, .filterKnob, .encoder, .tempo: true
        default: false
        }
    }

    private func tap() {
        if case .fixed = model.binding(part.name), ["shift", "deck", "hotcue", "perf_mode_1", "perf_mode_2", "freeze", "remix"]
            .contains(where: { part.name.hasSuffix("_" + $0) }) {
            model.tapFixed(part.name)
        } else {
            model.selected = part.id
        }
    }

    @ViewBuilder private var control: some View {
        switch part.kind {
        case .button: cap(filled: false)
        case .transport: cap(filled: true)
        case .pad: pad
        case .small: small
        case .knob, .filterKnob: knob
        case .encoder, .tempo: encoder
        case .fader: fader
        case .crossfader: crossfader
        case .strip: strip
        }
    }

    /// Edits show in yellow, except on lit caps, which have the yellow dot only.
    private func legend(_ colour: Color, size: CGFloat = 9.5, marksEdits: Bool = true) -> some View {
        LegendText(text: model.text(part.name), colour: colour, size: size, marksEdits: marksEdits)
    }

    private func cap(filled: Bool) -> some View {
        let on = filled || lit
        return RoundedRectangle(cornerRadius: 4)
            .fill(on ? part.tint.opacity(lit ? 0.95 : 0.7) : Color(white: 0.07))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(part.tint.opacity(on ? 0.9 : 0.6), lineWidth: 1.2))
            .shadow(color: lit ? part.tint.opacity(0.8) : .clear, radius: 6)
            .overlay(legend(on ? .black : part.tint, size: filled ? 10.5 : 9, marksEdits: !on).padding(.horizontal, 3))
    }

    private var padColour: Color {
        let i = model.side(part.name)?.rawValue ?? 0
        let n = Int(part.name.last?.wholeNumberValue ?? 1)
        return switch model.padMode[i] {
        case .hotcue: S5Parts.blue
        case .sections: S5Parts.orange
        case .loop: S5Parts.green
        case .stems: n <= 4 ? Color(red: 1, green: 0.3, blue: 0.1) : S5Parts.blue
        case .sampler: Color(red: 0.65, green: 0.35, blue: 1)
        }
    }

    private var pad: some View {
        RoundedRectangle(cornerRadius: 5)
            .fill(RadialGradient(colors: [padColour.opacity(lit ? 1 : 0.75), padColour.opacity(lit ? 0.8 : 0.35)],
                                 center: .center, startRadius: 2, endRadius: 44))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.white.opacity(0.12)))
            .shadow(color: lit ? padColour : .clear, radius: 8)
            .overlay(legend(.white, size: 10.5).shadow(color: .black.opacity(0.8), radius: 2).padding(4))
    }

    private var small: some View {
        let glyph = part.name.hasSuffix("settings") ? "⚙︎" : part.name.hasSuffix("perf_mode_1") || part.name.hasSuffix("_left")
            || part.name.hasSuffix("back") ? "◀" : part.name.hasSuffix("perf_mode_2") || part.name.hasSuffix("_right") ? "▶"
            : part.name == "mixer_snap" ? "S" : part.name == "mixer_quantize" ? "Q" : ""
        return RoundedRectangle(cornerRadius: 3)
            .fill(lit ? part.tint : Color(white: 0.06))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(part.tint.opacity(0.7), lineWidth: 1))
            .shadow(color: lit ? part.tint : .clear, radius: 5)
            .overlay(Text(glyph).font(.system(size: 9, weight: .bold)).foregroundStyle(lit ? .black : part.tint))
    }

    private var knob: some View {
        ZStack {
            if part.kind == .filterKnob {
                Circle().trim(from: 0.12, to: 0.88).rotation(.degrees(90))
                    .stroke(part.tint.opacity(lit ? 1 : 0.6), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .padding(-5)
            }
            Circle().fill(RadialGradient(colors: [Color(white: 0.3), Color(white: 0.1)], center: .init(x: 0.4, y: 0.3),
                                         startRadius: 1, endRadius: part.size.width * 0.7))
            Circle().strokeBorder(lit ? part.tint : Color.white.opacity(0.2), lineWidth: lit ? 2 : 1)
            Capsule().fill(Color.white).frame(width: 2.5, height: part.size.height * 0.32)
                .offset(y: -part.size.height * 0.26)
        }
        .shadow(color: lit ? part.tint.opacity(0.8) : .black.opacity(0.6), radius: lit ? 6 : 2, y: lit ? 0 : 1)
    }

    private var encoder: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(white: 0.75), Color(white: 0.3)], startPoint: .top, endPoint: .bottom))
            Circle().fill(RadialGradient(colors: [Color(white: 0.22), Color(white: 0.08)], center: .init(x: 0.4, y: 0.35),
                                         startRadius: 1, endRadius: part.size.width * 0.6))
                .padding(4)
            Circle().strokeBorder(part.kind == .tempo ? S5Parts.cyan.opacity(lit ? 1 : 0.6) : Color.clear, lineWidth: 2)
                .padding(-4)
            // The push, on the knob.
            LegendText(text: model.text(part.names[1]), colour: .white.opacity(0.85), size: 7.5)
                .frame(width: part.size.width - 12)
        }
        .shadow(color: lit ? part.tint.opacity(0.9) : .black.opacity(0.6), radius: lit ? 8 : 2)
    }

    private var fader: some View {
        ZStack {
            VStack(spacing: 9) {
                ForEach(0..<15, id: \.self) { _ in Rectangle().fill(Color.white.opacity(0.25)).frame(width: 34, height: 1) }
            }
            RoundedRectangle(cornerRadius: 2).fill(Color.black).frame(width: 6)
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.45)], startPoint: .top, endPoint: .bottom))
                .overlay(Rectangle().fill(Color.black.opacity(0.7)).frame(height: 2))
                .frame(width: part.size.width, height: 16)
                .shadow(color: lit ? .white : .black.opacity(0.7), radius: lit ? 6 : 3, y: 2)
        }
    }

    private var crossfader: some View {
        ZStack {
            HStack(spacing: 8) {
                ForEach(0..<14, id: \.self) { _ in Rectangle().fill(Color.white.opacity(0.25)).frame(width: 1, height: 22) }
            }
            RoundedRectangle(cornerRadius: 2).fill(Color.black).frame(height: 6)
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.45)], startPoint: .leading, endPoint: .trailing))
                .overlay(Rectangle().fill(Color.black.opacity(0.7)).frame(width: 2))
                .frame(width: 16, height: part.size.height)
                .shadow(color: lit ? .white : .black.opacity(0.7), radius: lit ? 6 : 3)
        }
    }

    private var strip: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(LinearGradient(colors: [Color(white: 0.2), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(lit ? part.tint : Color.white.opacity(0.15), lineWidth: 1.2))
            .shadow(color: lit ? part.tint : .clear, radius: 6)
            .overlay(legend(.white.opacity(0.85), size: 10.5))
    }
}

/// A legend printed beside its control (knobs, faders, the screen buttons).
struct LegendView: View {
    let model: EditorModel
    let part: Part
    var scale: CGFloat = 1

    var body: some View {
        if case let .at(point, width, align) = part.legend {
            let x = align == .leading ? point.x + width / 2 : align == .trailing ? point.x - width / 2 : point.x
            LegendText(text: model.text(part.name), colour: .white.opacity(0.85), size: 9,
                       align: align == .leading ? .leading : align == .trailing ? .trailing : .center)
                .frame(width: width, height: 30, alignment: align == .leading ? .leading : align == .trailing ? .trailing : .center)
                .scaleEffect(scale)
                .frame(width: width * scale, height: 30 * scale)
                .position(x: x * scale, y: point.y * scale)
                .allowsHitTesting(false)
        }
    }
}

struct LegendText: View {
    let text: EditorModel.Text
    let colour: Color
    var size: CGFloat = 9.5
    var align: TextAlignment = .center
    var marksEdits = true

    var body: some View {
        Text(text.text)
            .font(.system(size: size, weight: .semibold))
            .italic(text.style == .fixed)
            .foregroundStyle(text.style == .edited && marksEdits ? Color.yellow : colour.opacity(text.style == .inherited || text.style == .unmapped ? 0.45 : 1))
            .multilineTextAlignment(align)
            .lineLimit(2)
            .minimumScaleFactor(0.6)
    }
}
