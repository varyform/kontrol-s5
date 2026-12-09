import S5Kit
import SwiftUI

/// The AUX visualizer's effects and the screensaver's modes, each across both
/// screens; ticked ones take turns. Previews play under the pointer.
struct VisualsTab: View {
    let engine: Engine

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header("Visualizer", "AUX turns both screens into the visualizer, following what the Mac plays (or djay's levels); Shift+AUX skips to the next effect. Ticked effects take turns.")
                Picker("Change effect", selection: option(\.visualizerSeconds)) {
                    Text("Every 20 seconds").tag(Double?.some(20))
                    Text("Every minute").tag(Double?.some(60))
                    Text("Every 5 minutes").tag(Double?.some(300))
                    Text("Only with Shift+AUX").tag(Double?.none)
                }
                .fixedSize()
                grid(Visualizer.effects, \.visualizers) { .visualizer($0) }
                Divider().padding(.vertical, 8)
                header("Screensaver", "When no deck has played and the S5 sat untouched for a while, the screens go dark with one of the ticked modes. Any touch brings the decks back.")
                Picker("Start after", selection: option(\.screensaverAfter)) {
                    Text("1 minute").tag(Double?.some(60))
                    Text("5 minutes").tag(Double?.some(300))
                    Text("15 minutes").tag(Double?.some(900))
                    Text("30 minutes").tag(Double?.some(1800))
                    Text("Never").tag(Double?.none)
                }
                .fixedSize()
                grid(Screensaver.modeNames, \.screensavers) { .screensaver($0) }
                    .disabled(engine.screenOptions.screensaverAfter == nil)
            }
            .padding(16)
        }
    }

    private func header(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.weight(.semibold))
            Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func option<T>(_ key: WritableKeyPath<ScreenOptions, T>) -> Binding<T> {
        Binding(get: { engine.screenOptions[keyPath: key] }, set: { engine.screenOptions[keyPath: key] = $0 })
    }

    private func grid(_ names: [String], _ key: WritableKeyPath<ScreenOptions, [Int]>,
                      kind: @escaping (Int) -> EffectPlayer.Kind) -> some View {
        let list = engine.screenOptions[keyPath: key]
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: 16)], spacing: 16) {
            ForEach(names.indices, id: \.self) { i in
                EffectTile(kind: kind(i), name: names[i], last: list == [i], included: Binding(
                    get: { list.contains(i) },
                    set: { on in
                        var next = list.filter { $0 != i }
                        if on { next.append(i) }
                        engine.screenOptions[keyPath: key] = next.sorted()
                    }))
            }
        }
    }
}

private struct EffectTile: View {
    let kind: EffectPlayer.Kind
    let name: String
    /// The only one ticked, which can't be unticked.
    let last: Bool
    @Binding var included: Bool
    @State private var player: EffectPlayer?
    @State private var stills: [CGImage] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Group {
                if let player {
                    TimelineView(.animation(minimumInterval: 1.0 / 30)) { t in pair(player.frames(t.date)) }
                } else {
                    pair(stills)
                }
            }
            .aspectRatio(CGFloat(Pixels.width * 2 + 4) / CGFloat(Pixels.height), contentMode: .fit)
            .opacity(included ? 1 : 0.45)
            .onHover { player = $0 ? EffectPlayer(kind) : nil }
            HStack {
                Toggle(name, isOn: $included)
                    .toggleStyle(.checkbox)
                    .disabled(last)
                if kind == .visualizer(Visualizer.effects.firstIndex(of: "Spectrum") ?? -1) {
                    Text("needs the Mac's audio").foregroundStyle(.secondary)
                }
            }
        }
        .task { stills = await ScreenPreviews.cached(kind.key) { EffectPlayer.stills(kind) } }
    }

    private func pair(_ images: [CGImage]) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<2, id: \.self) { s in
                ScreenImage(s < images.count ? images[s] : nil)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
        }
    }
}

/// Plays one visualizer effect or screensaver mode on its own, to made-up music.
final class EffectPlayer {
    enum Kind: Hashable, Sendable {
        case visualizer(Int), screensaver(Int)

        var key: String {
            switch self {
            case let .visualizer(i): "visualizer-\(i)"
            case let .screensaver(i): "screensaver-\(i)"
            }
        }
    }

    private let visualizer: Visualizer?
    private let screensaver: Screensaver?
    private let start = Date()

    init(_ kind: Kind) {
        switch kind {
        case let .visualizer(i):
            let v = Visualizer(effect: i)
            v.rotation = [i]
            v.duration = nil
            (visualizer, screensaver) = (v, nil)
        case let .screensaver(i):
            (visualizer, screensaver) = (nil, Screensaver(seed: 5, mode: i))
        }
    }

    func frames(_ date: Date) -> [CGImage] {
        frames(at: date.timeIntervalSince(start))
    }

    private func frames(at t: Double) -> [CGImage] {
        pixels(at: t).compactMap(\.cgImage)
    }

    private func pixels(at t: Double) -> [Pixels] {
        visualizer?.frame(time: t, audio: SampleDecks.audio(time: t), skips: 0) ?? screensaver?.frame(time: t) ?? []
    }

    /// A frame six seconds in, once trails, shapes and the spectrogram have built up.
    static func stills(_ kind: Kind) -> [CGImage] {
        let player = EffectPlayer(kind)
        for f in 0..<180 { _ = player.pixels(at: Double(f) / 30) }
        return player.frames(at: 6)
    }
}
