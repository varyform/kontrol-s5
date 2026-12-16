import AppKit
import S5Kit

/// How the visualizer and the screensaver behave, set in the app's window
/// and remembered between launches.
struct ScreenOptions: Codable, Equatable {
    /// The visualizer's effects it changes between (indices into `Visualizer.effects`).
    var visualizers = Array(Visualizer.effects.indices)
    /// How many effects there were when these were saved, so ones added
    /// since join the rotation; nil from before it was kept (five).
    var visualizersKnown: Int? = Visualizer.effects.count
    /// Seconds on each effect; nil: it changes only with Shift+AUX.
    var visualizerSeconds: Double? = Visualizer.effectDuration
    /// The screensaver's modes it picks from (indices into `Screensaver.modeNames`).
    var screensavers = Array(Screensaver.modeNames.indices)
    /// Idle seconds before the screensaver starts; nil: never.
    var screensaverAfter: Double? = 60

    var idleSeconds: Double { screensaverAfter ?? .infinity }

    private static let key = "screenOptions"

    static func load() -> ScreenOptions {
        guard let data = UserDefaults.standard.data(forKey: key),
              var o = try? JSONDecoder().decode(ScreenOptions.self, from: data) else { return ScreenOptions() }
        o.visualizers += Array((o.visualizersKnown ?? 5)..<max(o.visualizersKnown ?? 5, Visualizer.effects.count))
        o.visualizersKnown = Visualizer.effects.count
        return o
    }

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }
}

extension Engine {
    static let djayBundleID = "com.algoriddim.djay-iphone-free"

    static func isDjayRunning() -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == djayBundleID }
    }
}
