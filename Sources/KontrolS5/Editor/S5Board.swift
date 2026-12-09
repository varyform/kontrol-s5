import S5Kit
import SwiftUI

/// The S5's top panel, drawn after a photo of the unit, with every control
/// labelled by what it does, like the Keyboard Viewer.
///
/// It's laid out at 1200 × 770 and drawn at `scale`. Each control is scaled
/// inside a frame of its drawn size, so popovers anchor to where it shows.
struct S5Board: View {
    let model: EditorModel
    var scale: CGFloat = 1

    var body: some View {
        ZStack(alignment: .topLeading) {
            Panel(model: model)
                .scaleEffect(scale, anchor: .topLeading)
            ForEach(S5Parts.all) { part in
                PartView(model: model, part: part, scale: scale)
            }
            ForEach(S5Parts.all.filter { if case .at = $0.legend { true } else { false } }) { part in
                LegendView(model: model, part: part, scale: scale)
            }
        }
        .frame(width: S5Parts.size.width * scale, height: S5Parts.size.height * scale, alignment: .topLeading)
    }
}

/// Everything that isn't a control: the metal, the screens, meters and printing.
private struct Panel: View {
    let model: EditorModel
    private let line = Color.white.opacity(0.14)

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 10)
                .fill(LinearGradient(colors: [Color(white: 0.15), Color(white: 0.1)], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.08)))
            ForEach([Side.left, .right], id: \.self) { side in deck(side) }
            mixer
        }
        .frame(width: S5Parts.size.width, height: S5Parts.size.height)
        .allowsHitTesting(false)
    }

    private func deck(_ side: Side) -> some View {
        let ox = S5Parts.deckOrigin[side]!
        let screen = S5Parts.screen.offsetBy(dx: ox, dy: 0)
        let letter = ["", "A", "B", "C", "D"][model.layer[side.rawValue]]
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(Color.black.opacity(0.35))
                .frame(width: 360, height: 186).offset(x: ox, y: 150)
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color(white: 0.07), Color(white: 0.02)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white.opacity(0.12)))
                .overlay(
                    Text(letter).font(.system(size: 84, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.06))
                )
                .frame(width: screen.width, height: screen.height).offset(x: screen.minX, y: screen.minY)
            // LOOP's LED between DECK and the encoder.
            RoundedRectangle(cornerRadius: 2).fill(Color.black)
                .overlay(Capsule().fill(S5Parts.blue.opacity(0.7)).frame(width: 18, height: 3))
                .frame(width: 36, height: 16).offset(x: ox + 234, y: 364)
            Rectangle().fill(line).frame(width: 1, height: 22).offset(x: ox + 140, y: 361)
            Rectangle().fill(line).frame(width: 1, height: 22).offset(x: ox + 220, y: 361)
            // Touchstrip LEDs.
            HStack(spacing: 7) {
                ForEach(0..<25, id: \.self) { _ in Capsule().fill(S5Parts.blue.opacity(0.35)).frame(width: 4.5, height: 3) }
            }
            .offset(x: ox + 44, y: 614)
            Rectangle().fill(line).frame(width: 300, height: 1).offset(x: ox + 30, y: 683)
            print("TRANSPORT").background(Color(white: 0.11)).position(x: ox + 180, y: 683)
            if side == .right { Rectangle().fill(line).frame(width: 1, height: 770).offset(x: 840) }
            else { Rectangle().fill(line).frame(width: 1, height: 770).offset(x: 360) }
        }
    }

    private var mixer: some View {
        ZStack(alignment: .topLeading) {
            ForEach(S5Parts.columns, id: \.deck) { column in
                let left = column.deck == "c" || column.deck == "a"
                print(column.deck.uppercased(), size: 13).position(x: column.x + (left ? -30 : 30), y: 44)
                print(column.deck.uppercased()).position(x: column.x, y: 490)
                meter(x: column.x + (left ? -34 : 34), y: 146, count: 11, height: 176)
            }
            ForEach([457.0, 743.0], id: \.self) { x in
                Rectangle().fill(line).frame(width: 1, height: 440).offset(x: x, y: 36)
            }
            meter(x: 556, y: 44, count: 5, height: 34)
            meter(x: 644, y: 44, count: 5, height: 34)
            // The cyan brackets round BOOTH/TEMPO and CUE MIX/CUE VOL.
            ForEach(Array([(560.0, 146.0, 150.0), (640.0, 146.0, 150.0), (560.0, 306.0, 126.0), (640.0, 306.0, 126.0)].enumerated()),
                    id: \.offset) { _, b in
                Rectangle().fill(S5Parts.cyan.opacity(0.5)).frame(width: 1.5, height: b.2).offset(x: b.0, y: b.1)
            }
            print("◀", size: 10).position(x: 518, y: 712)
            print("▶", size: 10).position(x: 682, y: 712)
        }
    }

    private func meter(x: CGFloat, y: CGFloat, count: Int, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                let colour: Color = i == 0 ? .red : i < count / 3 ? S5Parts.orange : S5Parts.blue
                RoundedRectangle(cornerRadius: 1).fill(colour.opacity(0.4)).frame(width: 4, height: height / CGFloat(count) - 4)
                    .frame(height: height / CGFloat(count))
            }
        }
        .padding(2)
        .background(Color.black.opacity(0.6))
        .offset(x: x - 4, y: y)
    }

    private func print(_ s: String, size: CGFloat = 8) -> some View {
        Text(s).font(.system(size: size, weight: .bold)).foregroundStyle(Color.white.opacity(0.55)).padding(.horizontal, 5)
    }
}
