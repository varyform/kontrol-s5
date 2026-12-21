import S5Kit
import SwiftUI

/// Every theme on both screens: click one to use it. The one in use and the
/// one under the pointer show the S5's decks live (sample decks without it).
struct ThemesTab: View {
    let engine: Engine

    var body: some View {
        ScrollView {
            Text("The left deck's top-left screen button steps through the themes on the S5 too; hold it and turn BROWSE to pick one.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.horizontal, .top], 16)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 16)], spacing: 16) {
                ForEach(Theme.all) { ThemeTile(engine: engine, theme: $0) }
            }
            .padding(16)
        }
    }
}

/// The screens' and LEDs' brightness, in the toolbar with the themes.
struct BrightnessPicker: View {
    let engine: Engine

    private func percent(_ level: Int) -> String { "\(Int(Engine.brightnessLevels[level] * 100))%" }

    var body: some View {
        // A sun with the level says what the number is; a bare picker showed only "100%".
        Menu {
            Picker("Brightness", selection: Binding(get: { engine.brightness }, set: { engine.brightness = $0 })) {
                ForEach(Engine.brightnessLevels.indices, id: \.self) { Text(percent($0)).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Label(percent(engine.brightness), systemImage: "sun.max").labelStyle(.titleAndIcon)
        }
        .fixedSize()
        .help("The screens' and LEDs' brightness. The right deck's top-left screen button changes it too.")
    }
}

private struct ThemeTile: View {
    let engine: Engine
    let theme: Theme
    @State private var hovering = false
    @State private var stills: [CGImage] = []
    @Environment(\.displayScale) private var displayScale

    private var scale: Int { max(1, Int(displayScale.rounded())) }
    private var selected: Bool { engine.theme == theme }
    private var live: Bool { hovering || selected }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                ForEach(0..<2, id: \.self) { s in
                    screen(s)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Color.white.opacity(0.1)) }
                }
            }
            .aspectRatio(CGFloat(Pixels.width * 2 + 4) / CGFloat(Pixels.height), contentMode: .fit)
            HStack(spacing: 6) {
                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint) }
                Text(theme.name).fontWeight(selected ? .semibold : .regular)
                if live, !engine.livePages.isEmpty { LiveBadge() }
            }
            .frame(height: 18)
        }
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.primary.opacity(hovering ? 0.09 : 0.05))
        }
        .overlay {
            if selected { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: 2.5) }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { engine.theme = theme }
        .task(id: scale) { stills = await ScreenPreviews.stills(theme, scale: scale) }
    }

    @ViewBuilder private func screen(_ s: Int) -> some View {
        if live {
            let page = engine.livePages.count == 2 ? engine.livePages[s] : ScreenPreviews.samples[s]
            if let rate = theme.frameRate {
                TimelineView(.animation(minimumInterval: 1 / rate)) { t in
                    ScreenImage(PageRenderer.image(page, theme: theme, time: ScreenPreviews.time(t.date), scale: scale), scale: scale)
                }
            } else {
                ScreenImage(PageRenderer.image(page, theme: theme, scale: scale), scale: scale)
            }
        } else {
            ScreenImage(s < stills.count ? stills[s] : nil, scale: scale)
        }
    }
}

/// One screen's picture, black until it's drawn.
struct ScreenImage: View {
    let image: CGImage?
    var scale = 1

    init(_ image: CGImage?, scale: Int = 1) {
        self.image = image
        self.scale = scale
    }

    var body: some View {
        if let image {
            Image(decorative: image, scale: CGFloat(scale)).resizable()
        } else {
            Color.black
        }
    }
}

/// Marks a preview that follows the S5.
struct LiveBadge: View {
    var body: some View {
        Text("LIVE")
            .font(.system(size: 9, weight: .bold))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.red))
            .foregroundStyle(.white)
    }
}

/// Pictures for the window's previews, drawn off the main thread once.
@MainActor
enum ScreenPreviews {
    private static let epoch = Date()

    /// Deck A playing with hotcues on the left, deck B paused in SECTIONS on
    /// the right, with tracks as djay's feed tells them, for when the S5 isn't there.
    static let samples: [Page] = zip(SampleDecks.states(), SampleDecks.tracks()).map { sample, track in
        var page = Page(sample.state, sample.side)
        page.show(track)
        return page
    }

    /// Seconds since the app started, for animated previews.
    static func time(_ date: Date) -> Double { date.timeIntervalSince(epoch) }

    /// Both sample decks in `theme`; animated themes a few seconds in, so the rain has fallen.
    static func stills(_ theme: Theme, scale: Int) async -> [CGImage] {
        let pages = samples
        return await cached("theme-\(theme.id)@\(scale)") {
            pages.compactMap { PageRenderer.image($0, theme: theme, time: 3, scale: scale) }
        }
    }

    private static var sets: [String: [CGImage]] = [:]

    /// Pictures made by `make` off the main thread, once per key.
    static func cached(_ key: String, _ make: @escaping @Sendable () -> [CGImage]) async -> [CGImage] {
        if let images = sets[key] { return images }
        let images = await Task.detached(priority: .userInitiated, operation: make).value
        sets[key] = images
        return images
    }
}
