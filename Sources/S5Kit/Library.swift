import Foundation

/// djay's music library as its SYSTEM ONE feed describes it, in its single
/// library view: the folder open, its rows and the one selected. djay moves
/// the selection itself (the S5's BROWSE knob goes to it as MIDI) and says so.
public struct Library: Sendable {
    public struct Row: Equatable, Sendable {
        public enum Kind: Sendable { case track, folder, label, button }
        public var kind: Kind
        public var title: String
        public var artist = ""
        /// Camelot, e.g. "8A"; nil when djay hasn't analysed it.
        public var key: String?
        public var bpm: Int?
        public var seconds: Int?
        public var played = false
        public var missing = false
        public var hasChildren = false
        var artIndex: Int?
        /// The cover in `artIndex` when the row came: djay reuses its slots.
        var art: Art?
    }

    public var title = ""
    public var hasParent = false
    public var count = 0
    public var current = 0
    var rows: [Int: Row] = [:]

    public init() {}

    /// djay's KeyType: 8B, 8A, 9B, 9A … 7B, 7A, then none.
    static func camelot(_ type: Int) -> String? {
        guard (0..<24).contains(type) else { return nil }
        return "\((8 + type / 2 - 1) % 12 + 1)\(type % 2 == 0 ? "B" : "A")"
    }

    /// Takes in one message; true when it was about the library.
    /// `art` is djay's covers by slot as they are now.
    public mutating func apply(_ kind: UInt64, _ fields: [(UInt64, SystemOne.Value)], art: [Int: Art] = [:]) -> Bool {
        func value(_ n: UInt64) -> SystemOne.Value? { fields.last { $0.0 == n }?.1 }
        func int(_ n: UInt64) -> Int { Int(value(n)?.int ?? 0) }
        switch kind {
        case 10:  // SetPlaylistsHeader: the folder open; its rows follow.
            let title = (value(1)?.text ?? "").unescaped
            if title != self.title { rows = [:] }
            self.title = title
        case 19: hasParent = int(1) != 0  // SetPlaylistsHeaderHasParent
        case 80:  // SetLibraryRowCount
            count = int(1)
            rows = rows.filter { $0.key < count }
        case 82: current = int(1)  // SetLibraryCurrentRow
        case 85:  // SetLibraryItemData: one row, as a track, playlist, label or button.
            guard let (field, data) = fields.first(where: { [2, 3, 4, 5].contains($0.0) }),
                  case let .bytes(bytes) = data, let row = SystemOne.fields(bytes) else { return false }
            func v(_ n: UInt64) -> SystemOne.Value? { row.last { $0.0 == n }?.1 }
            func s(_ n: UInt64) -> String { (v(n)?.text ?? "").unescaped }
            func n(_ k: UInt64) -> Int? { v(k)?.int.map { Int($0) } }
            let index = n(1) ?? 0
            let old = rows[index]
            switch field {
            case 4:
                rows[index] = Row(kind: .track, title: s(2), artist: s(3),
                                  key: Self.camelot(n(5) ?? 24), bpm: n(6).flatMap { $0 > 0 ? $0 : nil },
                                  seconds: n(7), played: n(10) == 1, missing: n(10) == 2, artIndex: n(11))
            case 3:
                rows[index] = Row(kind: .folder, title: s(2), artist: s(5),
                                  hasChildren: n(4) == 1, artIndex: n(6))
            case 2: rows[index] = Row(kind: .label, title: s(2), hasChildren: n(3) == 1)
            default: rows[index] = Row(kind: .button, title: s(2))
            }
            // The cover in its slot now; the one it had if the slot is empty
            // and it's the same row. Slot 0 is djay's "no cover".
            if var row = rows[index], let slot = row.artIndex, slot > 0 {
                row.art = art[slot] ?? (old?.title == row.title ? old?.art : nil)
                rows[index] = row
            }
        default: return false
        }
        return true
    }

    /// A cover came into `slot`: rows pointing there without one take it.
    mutating func cover(_ slot: Int, _ image: Art) {
        for (i, row) in rows where row.artIndex == slot && row.art == nil { rows[i]?.art = image }
    }

    /// The first of rows `first..<first + size` djay hasn't sent.
    func missing(_ range: Range<Int>) -> Int? {
        range.clamped(to: 0..<count).first { rows[$0] == nil }
    }
}

extension String {
    /// djay passes some tags through with HTML entities ("Lissat &amp; Voltaxx").
    var unescaped: String {
        guard contains("&") else { return self }
        var s = self
        for (entity, char) in [("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")] {
            s = s.replacingOccurrences(of: entity, with: char)
        }
        return s
    }
}

/// What a screen shows of the library: up to `size` rows around the selected one.
public struct Browser: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        public var index: Int
        public var row: Library.Row?
        public var art: Art?
    }

    public var title: String
    public var hasParent: Bool
    public var count: Int
    public var current: Int
    public var lines: [Line]
    /// The other side's deck: its letter, track and key, to mark the track
    /// and the keys that mix with it.
    public var other: Other?

    public struct Other: Equatable, Sendable {
        public var deck: Int
        public var title: String?
        public var artist: String?
        public var key: String?

        public init(deck: Int, title: String?, artist: String?, key: String?) {
            (self.deck, self.title, self.artist, self.key) = (deck, title, artist, key)
        }
    }

    /// Whether `row` is the track on the other deck.
    public func isOther(_ row: Library.Row) -> Bool {
        guard let other, let title = other.title, row.kind == .track else { return false }
        return row.title == title && (other.artist ?? "") == row.artist
    }

    /// Whether `key` mixes with the other deck's, by the Camelot wheel: the
    /// same key, a step either way, or the other letter of the same number.
    public func matches(_ key: String?) -> Bool {
        func split(_ k: String?) -> (Int, Character)? {
            guard let k, let letter = k.last, let n = Int(k.dropLast()), (1...12).contains(n) else { return nil }
            return (n, letter)
        }
        guard let (a, x) = split(other?.key), let (b, y) = split(key) else { return false }
        if a == b { return true }
        return x == y && [1, 11].contains((a - b + 12) % 12)
    }
}

extension DeckFeed {
    /// The library around its selected row, `size` rows, the selection kept
    /// third from the top where it can be.
    public func browser(size: Int) -> Browser {
        let l = library
        let first = max(0, min(l.current - 2, l.count - size))
        let lines = (first..<min(l.count, first + size)).map { i in
            Browser.Line(index: i, row: l.rows[i], art: l.rows[i]?.art)
        }
        return Browser(title: l.title, hasParent: l.hasParent, count: l.count, current: l.current, lines: lines)
    }

    /// A row the browser would show that djay hasn't sent, to ask for.
    public func missingRow(size: Int) -> Int? {
        let l = library, first = max(0, min(l.current - 2, l.count - size))
        return l.missing(first..<first + size)
    }
}
