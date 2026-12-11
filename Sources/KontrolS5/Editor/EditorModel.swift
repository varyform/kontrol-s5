import AppKit
import Observation
import S5Kit

/// What the mapping editor shows: the S5 with Shift up or down and a pad
/// mode per side, following the hardware; the mapping lives in the engine.
@MainActor
@Observable
final class EditorModel {
    let engine: Engine
    let actions: DjayActions
    /// Shift as clicked on the drawn S5, and as held on the Mac's keyboard.
    var latchedShift = false
    var keyShift = false
    var padMode: [PadMode]
    var layer: [Int]
    /// The part whose editor is open.
    var selected: String?
    /// Which of its inputs the editor starts on: an encoder's turn (0) or push (1).
    var selectedInput = 0
    /// Touching a control on the S5 opens its editor, like MIDI learn.
    var learning = false
    var hovered: String?
    /// The editor window's, so Edit ▸ Undo and ⌘Z undo mapping changes.
    @ObservationIgnored var undoManager: UndoManager?
    /// Bumped on every change, undo and redo, so the Undo and Redo buttons update.
    private(set) var history = 0

    init(engine: Engine) {
        self.engine = engine
        actions = .load(app: Engine.djayURL)
        padMode = engine.live.padMode
        layer = engine.live.layer
        // `-editorShift YES` on the command line opens it on the Shift layer, for the README's pictures.
        latchedShift = UserDefaults.standard.bool(forKey: "editorShift")
    }

    var shift: Bool { latchedShift || keyShift || engine.live.shift.contains(true) }

    struct Text: Equatable {
        enum Style { case normal, edited, inherited, fixed, unmapped }
        var text: String
        var style: Style
    }

    func side(_ name: String) -> Side? {
        name.hasPrefix("left_") ? .left : name.hasPrefix("right_") ? .right : nil
    }

    /// The deck a control works on now: its side's layer or its mixer column.
    func deck(_ name: String) -> Int {
        if let side = side(name) { return layer[side.rawValue] }
        for (letter, d) in [("a", 1), ("b", 2), ("c", 3), ("d", 4)]
        where name.hasSuffix("_\(letter)") || name.contains("_\(letter)_") {
            return d
        }
        return layer[0]
    }

    func binding(_ name: String) -> ControlBinding? {
        S5Controls.binding(name, shift: shift, padMode: padMode[side(name)?.rawValue ?? 0])
    }

    func text(_ name: String) -> Text {
        switch binding(name) {
        case nil: return Text(text: "", style: .fixed)
        case let .fixed(s), let .hardware(s): return Text(text: s, style: .fixed)
        case let .slot(slot, step):
            let deck = deck(name)
            let (key, edited) = engine.mapping.keyPath(slot, deck: deck)
            guard let key else { return Text(text: "—", style: .unmapped) }
            let sign = step < 0 ? " −" : step > 0 ? " +" : ""
            let style: Text.Style = edited ? .edited : engine.mapping.inherits(slot, deck: deck) ? .inherited : .normal
            return Text(text: actions.short(key) + sign, style: style)
        }
    }

    func isEdited(_ part: Part) -> Bool {
        part.names.contains { if case let .slot(slot, _) = binding($0) { engine.mapping.actions[slot.id] != nil } else { false } }
    }

    func isLive(_ part: Part) -> Bool { part.names.contains { engine.live.pressed.contains($0) } }

    /// Other controls that send to the same slot as `name`, with Shift and pad modes as shown.
    func sharing(_ name: String) -> [String] {
        guard case let .slot(slot, _) = binding(name) else { return [] }
        return S5Parts.all.flatMap { part in
            part.names.compactMap { n -> String? in
                guard n != name, case let .slot(s, _) = binding(n), s == slot else { return nil }
                return label(n)
            }
        }
    }

    /// e.g. "Left BROWSE (push)" or "Shift + Right PLAY".
    func label(_ name: String) -> String {
        guard let part = S5Parts.part(name) else { return name }
        var s = part.title
        if part.names.count > 1 { s += name == part.names[0] ? " (turn)" : " (push)" }
        if case let .slot(slot, _) = binding(name), slot.role == .shift, name != "tempo_push" { s = "Shift + " + s }
        return s
    }

    func set(_ action: String?, for slot: Slot) {
        change(action == nil ? "Reset Control" : "Change Control") { $0.actions[slot.id] = action }
    }

    /// Changes the mapping so it can be undone.
    func change(_ name: String, _ edit: (inout Mapping) -> Void) {
        var next = engine.mapping
        edit(&next)
        apply(next, name)
    }

    private func apply(_ next: Mapping, _ name: String) {
        let before = engine.mapping
        guard next != before else { return }
        engine.mapping = next
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated { model.apply(before, name) }
        }
        undoManager?.setActionName(name)
        history += 1
    }

    /// After switching presets: undo would carry changes from one into another.
    func forgetHistory() {
        undoManager?.removeAllActions()
        history += 1
    }

    /// The part's changes, with and without Shift, as the context menu offers them.
    func edits(_ part: Part) -> [(label: String, slot: Slot)] {
        var seen = Set<Slot>()
        let mode = padMode[side(part.name)?.rawValue ?? 0]
        return [false, true].flatMap { shift in
            part.names.compactMap { name -> (String, Slot)? in
                guard case let .slot(slot, _) = S5Controls.binding(name, shift: shift, padMode: mode),
                      engine.mapping.actions[slot.id] != nil, seen.insert(slot).inserted else { return nil }
                var label = part.title
                if part.names.count > 1 { label += name == part.names[0] ? " (turn)" : " (push)" }
                if slot.role == .shift, name != "tempo_push" { label = "Shift + " + label }
                return (label, slot)
            }
        }
    }

    /// Clicking the drawn SHIFT, DECK and pad mode buttons changes what's shown.
    func tapFixed(_ name: String) {
        guard let side = side(name) else { return }
        let i = side.rawValue
        switch name.dropFirst(side == .left ? 5 : 6) {
        case "shift": latchedShift.toggle()
        case "deck": layer[i] = layer[i] == side.decks.0 ? side.decks.1 : side.decks.0
        case "hotcue": padMode[i] = .hotcue
        case "perf_mode_1": padMode[i] = .sections
        case "perf_mode_2": padMode[i] = .loop
        case "freeze": padMode[i] = .stems
        case "remix": padMode[i] = .sampler
        default: break
        }
    }

    /// Whether a mode or DECK button is lit in the drawing.
    func isLit(_ name: String) -> Bool {
        guard let side = side(name) else { return false }
        let i = side.rawValue
        switch name.dropFirst(side == .left ? 5 : 6) {
        case "shift": return shift
        case "deck": return layer[i] == side.decks.1
        case "hotcue": return padMode[i] == .hotcue
        case "perf_mode_1": return padMode[i] == .sections
        case "perf_mode_2": return padMode[i] == .loop
        case "freeze": return padMode[i] == .stems
        case "remix": return padMode[i] == .sampler
        default: return false
        }
    }
}
