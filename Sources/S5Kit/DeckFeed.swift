import CoreGraphics
import Foundation
import ImageIO

/// What a deck screen shows of the track from djay's SYSTEM ONE feed.
public struct Track: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var art: Art?
    /// Whole seconds played and left, at the deck's own speed.
    public var elapsed: Int?
    public var remaining: Int?
    /// How far it has played, 0...1, in steps fine enough for a screen-wide bar.
    public var progress: Double?

    public init(title: String, artist: String, art: Art? = nil, elapsed: Int? = nil, remaining: Int? = nil,
                progress: Double? = nil) {
        (self.title, self.artist, self.art, self.elapsed, self.remaining, self.progress) =
            (title, artist, art, elapsed, remaining, progress)
    }
}

/// An album cover, decoded once; pages compare it by which image it is.
public final class Art: Equatable, @unchecked Sendable {
    public let id: Int
    public let image: CGImage

    public init(id: Int, image: CGImage) { (self.id, self.image) = (id, image) }

    public static func == (a: Art, b: Art) -> Bool { a.id == b.id }

    convenience init?(id: Int, jpeg: [UInt8]) {
        guard let source = CGImageSourceCreateWithData(Data(jpeg) as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        self.init(id: id, image: image)
    }
}

/// djay's decks as its SYSTEM ONE feed describes them (deck 1 is A).
public struct DeckFeed: Sendable {
    struct Deck {
        var title = "", artist = ""
        var seconds: Double?
        var position: Double?
        var art: Int?
    }

    private var decks: [Int: Deck] = [:]
    /// Album art by djay's cache index; a new image under an index gets a new id.
    private var art: [Int: Art] = [:]
    private var artCount = 0

    public init() {}

    /// Takes in one message; true when a screen may change.
    public mutating func apply(_ kind: UInt64, _ fields: [(UInt64, SystemOne.Value)]) -> Bool {
        func value(_ n: UInt64) -> SystemOne.Value? { fields.last { $0.0 == n }?.1 }
        // Fields left at zero aren't sent, so a missing deck index is deck A.
        let deck = Int(value(1)?.int ?? 0) + 1
        switch kind {
        case 50:  // SetDeckTrackData
            let rate = value(4)?.double ?? 0, samples = Double(value(5)?.int ?? 0)
            decks[deck, default: Deck()].seconds = rate > 0 && samples > 0 ? samples / rate : nil
            if let t = value(2)?.text { decks[deck, default: Deck()].title = t }
            if let a = value(3)?.text { decks[deck, default: Deck()].artist = a }
        case 70: decks[deck, default: Deck()].title = value(2)?.text ?? ""  // SetDeckTrackTitle
        case 71: decks[deck, default: Deck()].artist = value(2)?.text ?? ""  // SetDeckTrackArtist
        case 51: decks[deck, default: Deck()].position = value(2)?.double ?? 0  // SetDeckPlayheadPosition
        case 56: decks[deck, default: Deck()].art = value(2).map { Int($0.int ?? 0) } ?? 0  // SetDeckAlbumArt
        case 55: decks[deck] = Deck()  // SetDeckCleared
        case 90:  // SetAlbumArtImage
            let index = Int(value(1)?.int ?? 0)
            guard case let .bytes(jpeg) = value(2) else { return false }
            artCount += 1
            art[index] = Art(id: artCount, jpeg: jpeg)
        default: return false
        }
        return true
    }

    /// What deck `n` (1 is A) shows; nil without a track.
    public func track(_ n: Int) -> Track? {
        guard let d = decks[n], !d.title.isEmpty else { return nil }
        var track = Track(title: d.title, artist: d.artist, art: d.art.flatMap { art[$0] })
        if let seconds = d.seconds, let position = d.position {
            let p = min(1, max(0, position))
            track.elapsed = Int(p * seconds)
            track.remaining = Int((seconds - p * seconds).rounded(.up))
            track.progress = (p * 960).rounded() / 960
        }
        return track
    }
}

extension Track {
    /// "3:07"; "-3:07" with `minus`.
    public static func clock(_ seconds: Int, minus: Bool = false) -> String {
        (minus ? "-" : "") + String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
