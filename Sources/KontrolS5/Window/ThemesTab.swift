import S5Kit
import SwiftUI

/// Every theme as a screen: click one to use it. The one in use and the one
/// under the pointer show the S5's deck live (a sample deck without the S5).
struct ThemesTab: View {
    let engine: Engine

    var body: some View {
        ScrollView {
            Text("The left deck's top-left screen button steps through the themes on the S5 too.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.horizontal, .top], 16)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 16)], spacing: 16) {
                ForEach(Theme.all) { ThemeTile(engine: engine, theme: $0) }
            }
            .padding(16)
        }
    }
}

/// The screens' and LEDs' brightness, in the toolbar with the themes.
struct BrightnessPicker: View {
    let engine: Engine

    var body: some View {
        Picker("Brightness", selection: Binding(get: { engine.brightness }, set: { engine.brightness = $0 })) {
            ForEach(Engine.brightnessLevels.indices, id: \.self) {
                Text("\(Int(Engine.brightnessLevels[$0] * 100))%").tag($0)
            }
        }
        .pickerStyle(.menu)
        .fixedSize()
        .help("The screens' and LEDs' brightness. The right deck's top-left screen button changes it too.")
    }
}

private struct ThemeTile: View {
    let engine: Engine
    let theme: Theme
    @State private var hovering = false
    @State private var still: CGImage?
    @Environment(\.displayScale) private var displayScale

    private var scale: Int { max(1, Int(displayScale.rounded())) }
    private var selected: Bool { engine.theme == theme }
    private var live: Bool { hovering || selected }

    var body: some View {
        VStack(spacing: 6) {
            screen
                .aspectRatio(CGFloat(Pixels.width) / CGFloat(Pixels.height), contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.white.opacity(0.1)) }
            HStack(spacing: 6) {
                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint) }
                Text(theme.name).fontWeight(selected ? .semibold : .regular)
                if live, engine.livePage != nil { LiveBadge() }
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
        .task(id: scale) { still = await ScreenPreviews.still(theme, scale: scale) }
    }

    @ViewBuilder private var screen: some View {
        if live {
            let page = engine.livePage ?? ScreenPreviews.sample
            if let rate = theme.frameRate {
                TimelineView(.animation(minimumInterval: 1 / rate)) { t in
                    ScreenImage(PageRenderer.image(page, theme: theme, time: ScreenPreviews.time(t.date), scale: scale), scale: scale)
                }
            } else {
                ScreenImage(PageRenderer.image(page, theme: theme, scale: scale), scale: scale)
            }
        } else {
            ScreenImage(still, scale: scale)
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
    private static var cache: [String: CGImage] = [:]

    /// Deck A playing with hotcues, for when the S5 isn't there.
    static let sample: Page = {
        let s = SampleDecks.states()[0]
        return Page(s.state, s.side)
    }()

    /// Seconds since the app started, for animated previews.
    static func time(_ date: Date) -> Double { date.timeIntervalSince(epoch) }

    static func still(_ theme: Theme, scale: Int) async -> CGImage? {
        let key = "\(theme.id)@\(scale)"
        if let image = cache[key] { return image }
        let page = sample
        // Animated themes a few seconds in, so the rain has fallen.
        let image = await Task.detached(priority: .userInitiated) {
            PageRenderer.image(page, theme: theme, time: 3, scale: scale)
        }.value
        cache[key] = image
        return image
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
