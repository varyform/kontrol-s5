/// The left deck's top-left screen button: a tap steps the screens' theme,
/// holding it opens the theme picker (every theme on the left screen, the
/// right deck live in the one picked), which BROWSE turns through until the
/// button is let go. djay hears nothing of BROWSE meanwhile.
extension Bridge {
    /// Seconds the button is held before the picker opens by itself; turning BROWSE opens it at once.
    public static let themeHold = 0.35

    func themeButton(_ pressed: Bool) {
        if pressed {
            state.themeHeld = true
        } else if state.themeHeld {
            if !state.themePicker { state.themeSteps += state.shift[Side.left.rawValue] ? -1 : 1 }
            closeThemePicker()
        }
    }

    public func openThemePicker() {
        if state.themeHeld { state.themePicker = true }
    }

    /// Also when the S5 goes away with the button down.
    public func closeThemePicker() {
        // A finger still on BROWSE shouldn't bring the library up now.
        if state.themePicker {
            for i in 0..<2 where state.browseTouched[i] { state.browseLoads[i] += 1 }
        }
        (state.themeHeld, state.themePicker) = (false, false)
    }

    /// Takes BROWSE's push, and the release of one it took, while the button is held.
    func pickerTakes(_ name: String, _ pressed: Bool) -> Bool {
        guard name.hasSuffix("_browse_push") else { return false }
        if !pressed { return pickerPushes.remove(name) != nil }
        if state.themeHeld { pickerPushes.insert(name) }
        return state.themeHeld
    }

    /// Takes BROWSE's turns while the button is held.
    func pickerTurns(_ delta: Int) -> Bool {
        guard state.themeHeld else { return false }
        state.themePicker = true
        state.themeSteps += delta
        return true
    }
}
