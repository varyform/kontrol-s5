/// A place in the Djay mapping that the editor can rebind, the same on every
/// deck: a deck slot is one address per deck (a `shift` slot its Shift
/// channel twin), a mixer slot a single address.
public struct Slot: Hashable, Sendable {
    public enum Role: String, Sendable { case deck, shift, mixer }
    public let role: Role
    public let kind: MessageKind
    public let number: UInt8

    public init(_ role: Role, _ kind: MessageKind, _ number: UInt8) {
        self.role = role
        self.kind = kind
        self.number = number
    }

    public init?(_ a: Address) {
        switch a.channel {
        case 0...3: role = .deck
        case 8...11: role = .shift
        case Catalog.mixerChannel: role = .mixer
        default: return nil
        }
        kind = a.kind
        number = a.number
    }

    /// The key a `Mapping` stores, e.g. `shift.note.0`.
    public var id: String { "\(role.rawValue).\(kind == .note ? "note" : "cc").\(number)" }

    public func address(deck: Int) -> Address {
        switch role {
        case .deck: Address(Catalog.deckChannel(deck), kind, number)
        case .shift: Address(Catalog.shiftChannel(deck), kind, number)
        case .mixer: Address(Catalog.mixerChannel, kind, number)
        }
    }

    /// The same control without Shift, for a `shift` slot.
    public var unshifted: Slot? { role == .shift ? Slot(.deck, kind, number) : nil }
}

/// The user's changes to the Djay mapping: a Djay action per slot.
///
/// An action is a Djay key path. One that starts `turntable.` follows the
/// slot's deck (`turntable.reverse` is `turntable3.reverse` on deck C); any
/// other is used as it is. An empty action leaves the slot unmapped.
public struct Mapping: Codable, Equatable, Sendable {
    public var actions: [String: String]

    public init(actions: [String: String] = [:]) { self.actions = actions }

    public static let deckRelative = "turntable."

    /// `action` as a key path on `deck`; nil when it has none or needs a deck it hasn't got.
    public static func resolve(_ action: String, deck: Int?) -> String? {
        guard !action.isEmpty else { return nil }
        guard action.hasPrefix(deckRelative) else { return action }
        guard let deck else { return nil }
        return "turntable\(deck)." + action.dropFirst(deckRelative.count)
    }

    /// A key path as an action: `turntable2.playPause` is `turntable.playPause`.
    public static func action(_ keyPath: String) -> String {
        guard keyPath.hasPrefix("turntable"), let dot = keyPath.firstIndex(of: "."),
              keyPath[keyPath.index(keyPath.startIndex, offsetBy: 9)..<dot].allSatisfy(\.isNumber)
        else { return keyPath }
        return deckRelative + keyPath[keyPath.index(after: dot)...]
    }

    /// What `slot` does on `deck`, and whether that's the user's change.
    public func keyPath(_ slot: Slot, deck: Int) -> (key: String?, edited: Bool) {
        let a = slot.address(deck: deck)
        let base = Catalog.byAddress[a]
        if let action = actions[slot.id] { return (Self.resolve(action, deck: base?.deck ?? deck), true) }
        if let base { return (base.key, false) }
        // A Shift twin without its own entry does what the control does without Shift.
        if let plain = slot.unshifted, Catalog.byAddress[plain.address(deck: deck)] != nil {
            return (keyPath(plain, deck: deck).key, false)
        }
        return (nil, false)
    }

    /// Whether a `shift` slot just repeats the control without Shift.
    public func inherits(_ slot: Slot, deck: Int) -> Bool {
        slot.role == .shift && actions[slot.id] == nil && Catalog.byAddress[slot.address(deck: deck)] == nil
    }
}

extension Catalog {
    static let byAddress: [Address: Entry] = Dictionary(uniqueKeysWithValues: entries.map { ($0.address, $0) })

    /// The default entry at `address`, if there is one.
    public static func entry(_ address: Address) -> Entry? { byAddress[address] }

    /// The entries Djay gets: the defaults with `mapping`'s changes, plus a
    /// Shift twin for each deck button without one, so Shift with any button
    /// does what the button does unless the user gives it something else.
    public static func entries(_ mapping: Mapping) -> [Entry] {
        let twins: [Entry] = entries.compactMap { e in
            guard e.address.kind == .note, Slot(e.address)?.role == .deck, let deck = e.deck else { return nil }
            let a = Address(shiftChannel(deck), .note, e.address.number)
            guard byAddress[a] == nil else { return nil }
            return Entry(address: a, key: e.key, control: e.control, feedback: .none, deck: deck)
        }
        return (entries + twins).compactMap { e in
            guard let slot = Slot(e.address) else { return e }
            let key = e.deck.map { mapping.keyPath(slot, deck: $0).key }
                ?? mapping.actions[slot.id].map { Mapping.resolve($0, deck: nil) }
                ?? e.key
            guard let key else { return nil }
            return Entry(address: e.address, key: key, control: e.control, feedback: e.feedback, deck: e.deck)
        }
    }
}
