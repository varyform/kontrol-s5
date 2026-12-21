import Foundation

/// Djay's own list of mappable actions and their names, read from the
/// installed app (its MIDI-learn menu and strings), for the mapping editor.
/// Without Djay it's empty and names fall back to the key path.
public struct DjayActions: Sendable {
    public struct Section: Sendable, Identifiable {
        public var id: String { group + "/" + title + "/" + (actions.first ?? "") }
        public let group: String
        public let title: String
        /// Actions as `Mapping` stores them, e.g. `turntable.playPause`.
        public let actions: [String]

        public init(group: String, title: String, actions: [String]) {
            self.group = group
            self.title = title
            self.actions = actions
        }
    }

    /// For buttons (notes) and for knobs, faders and encoders (CCs).
    public let buttons: [Section]
    public let controls: [Section]
    private let names: [String: String]
    private let details: [String: String]

    public static let empty = DjayActions(buttons: [], controls: [], names: [:], details: [:])

    public static func load(app: URL?) -> DjayActions {
        guard let res = app?.appendingPathComponent("Contents/Resources") else { return .empty }
        func plist(_ name: String) -> Any? {
            for dir in ["en.lproj/", ""] {
                let url = res.appendingPathComponent(dir + name)
                if let data = try? Data(contentsOf: url),
                   let v = try? PropertyListSerialization.propertyList(from: data, format: nil) { return v }
            }
            return nil
        }
        let menu = plist("MidiMappingMenu.plist") as? [String: [String: [String]]] ?? [:]
        // Actions that need a value set in djay's own MIDI learn (an effect's
        // name, a view mode…) do nothing from a mapping, so they're left out.
        let meta = plist("MidiModelMetadata.plist") as? [String: Any] ?? [:]
        func usable(_ action: String) -> Bool {
            (meta[action] as? [String: Any])?["hasActionParameter"] as? Bool != true
        }
        // The menu's groups in the order the editor lists them; targetKeys isn't an action group.
        let order = ["turntable", "mixer", "musicLibrary", "sampler", "application", "looper", "microphone"]
        func sections(_ kind: String) -> [Section] {
            order.flatMap { group -> [Section] in
                var out: [Section] = []
                var title = "", items: [String] = []
                func flush() {
                    if !items.isEmpty { out.append(Section(group: group, title: title, actions: items)) }
                    items = []
                }
                for item in menu[kind]?[group] ?? [] {
                    if item == "-" { continue }
                    if item.hasPrefix("# ") {
                        flush()
                        title = String(item.dropFirst(2))
                    } else if usable(group + "." + item) {
                        items.append(group + "." + item)
                    }
                }
                flush()
                return out
            }
        }
        return DjayActions(buttons: sections("button"), controls: sections("control"),
                           names: plist("MidiModelKeyPath.strings") as? [String: String] ?? [:],
                           details: plist("MidiMappedControlDetail.strings") as? [String: String] ?? [:])
    }

    /// Djay's name for an action or key path, e.g. "Play / Pause".
    public func name(_ action: String) -> String {
        let a = Mapping.action(action)
        return names[a] ?? details[a] ?? Self.fallback[a] ?? Self.humanized(a)
    }

    /// A short name for a control's legend, e.g. "Play/Pause": the column's
    /// deck and "(Rotary)" go without saying on the drawn S5.
    public func short(_ action: String) -> String {
        let a = Mapping.action(action)
        var s = Self.legends[a] ?? details[a] ?? names[a] ?? Self.fallback[a] ?? Self.humanized(a)
        if let r = s.range(of: #"^Deck \d: "#, options: .regularExpression) { s.removeSubrange(r) }
        if s.hasSuffix(" (Rotary)") { s.removeLast(9) }
        return s
    }

    /// Names Djay's strings leave out.
    static let fallback = ["turntable.fxWetDryValue": "FX Dry/Wet", "turntable.deckSlip": "Slip (hold)"]

    /// Legends clearer than Djay's names ("Cue 1 / 9 (Secondary)" deletes the cue)
    /// or short enough for a pad ("Neural Mix Pre-Trigger Solo (4ch: Drums)").
    static let legends = Dictionary(uniqueKeysWithValues:
        (1...8).map { ("turntable.clearCuePoint\($0)", "Delete Cue \($0)") }
            + (1...3).flatMap { [("turntable.fx\($0)SelectNext", "Next FX \($0)"),
                                 ("turntable.fx\($0)SelectPrev", "Previous FX \($0)")] }
            + ["Drums", "Bass", "Inst", "Vocal"].enumerated().flatMap {
                [("turntable.unmixerFourTrackChannel\($0 + 1)ScheduleActive", "Queue Mute \($1)"),
                 ("turntable.unmixerFourTrackChannel\($0 + 1)ScheduleSolo", "Queue Solo \($1)")]
            })

    public static func groupName(_ group: String) -> String {
        switch group {
        case "turntable": "Deck"
        case "musicLibrary": "Library"
        case "application": "App"
        default: group.prefix(1).uppercased() + group.dropFirst()
        }
    }

    /// `turntable.autoLoopOnOff` → "Auto Loop On Off".
    static func humanized(_ action: String) -> String {
        let last = action.split(separator: ".").last.map(String.init) ?? action
        var out = ""
        for c in last {
            if c.isUppercase, let p = out.last, p.isLowercase || p.isNumber { out.append(" ") }
            out.append(c)
        }
        return out.prefix(1).uppercased() + out.dropFirst()
    }
}
