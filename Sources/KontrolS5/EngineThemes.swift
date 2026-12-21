import Foundation
import S5Kit

extension Engine {
    /// Applies the theme steps asked for on the S5, and opens the theme
    /// picker once its button has been held for a moment.
    func followThemes(_ bridge: Bridge) {
        let now = ProcessInfo.processInfo.systemUptime
        if !bridge.state.themeHeld {
            themeHeldSince = nil
        } else if let since = themeHeldSince {
            if now - since >= Bridge.themeHold { bridge.openThemePicker() }
        } else {
            themeHeldSince = now
        }
        guard bridge.state.themeSteps != themeSteps else { return }
        let all = Theme.all, at = all.firstIndex(of: theme) ?? 0
        theme = all[((at + bridge.state.themeSteps - themeSteps) % all.count + all.count) % all.count]
        themeSteps = bridge.state.themeSteps
    }
}
