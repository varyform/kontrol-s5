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
    /// djay's hotcues by pad, named after the track's sections (Intro, Drop…).
    public var cues: [Cue?] = Array(repeating: nil, count: 8)
    /// The cue the playhead last passed, the next one and how many beats away it is.
    public var section: Cue?
    public var next: Cue?
    public var beatsToNext: Int?
    /// djay's picture of the whole track, coloured by section, and where its cues sit (0...1).
    public var overview: Art?
    public var marks: [Mark] = []

    public struct Mark: Equatable, Sendable {
        public var at: Double
        public var color: RGB
        public init(at: Double, color: RGB) { (self.at, self.color) = (at, color) }
    }

    public struct Cue: Equatable, Sendable {
        public var name: String
        public var color: RGB
        public init(name: String, color: RGB) { (self.name, self.color) = (name, color) }
    }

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

    /// A JPEG or PNG.
    convenience init?(id: Int, data: [UInt8]) {
        guard let source = CGImageSourceCreateWithData(Data(data) as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        self.init(id: id, image: image)
    }
}

/// djay's decks as its SYSTEM ONE feed describes them (deck 1 is A).
public struct DeckFeed: Sendable {
    struct Deck {
        var title = "", artist = ""
        var sampleRate = 0.0, samples = 0.0
        var seconds: Double? { sampleRate > 0 && samples > 0 ? samples / sampleRate : nil }
        var position: Double?
        var art: Int?
        var bpm: Double?
        var overview: Art?
        /// Hotcues by pad: where (in samples), named and coloured.
        var cues: [Int: (at: Double, cue: Track.Cue)] = [:]
        /// (sample, beat) anchors, in order.
        var grid: [(sample: Double, beat: Double)] = []

        /// The beat at `sample`, from the grid's anchors or, without one, the tempo.
        func beat(_ sample: Double) -> Double? {
            if grid.count >= 2 {
                let i = max(1, min(grid.count - 1, grid.firstIndex { $0.sample > sample } ?? grid.count - 1))
                let (a, b) = (grid[i - 1], grid[i])
                return a.beat + (sample - a.sample) / (b.sample - a.sample) * (b.beat - a.beat)
            }
            guard let bpm, sampleRate > 0 else { return nil }
            return sample / sampleRate * bpm / 60
        }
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
            decks[deck, default: Deck()].sampleRate = value(4)?.double ?? 0
            decks[deck, default: Deck()].samples = Double(value(5)?.int ?? 0)
            if let t = value(2)?.text { decks[deck, default: Deck()].title = t }
            if let a = value(3)?.text { decks[deck, default: Deck()].artist = a }
        case 70: decks[deck, default: Deck()].title = value(2)?.text ?? ""  // SetDeckTrackTitle
        case 71: decks[deck, default: Deck()].artist = value(2)?.text ?? ""  // SetDeckTrackArtist
        case 51: decks[deck, default: Deck()].position = value(2)?.double ?? 0  // SetDeckPlayheadPosition
        case 56: decks[deck, default: Deck()].art = value(2).map { Int($0.int ?? 0) } ?? 0  // SetDeckAlbumArt
        case 55: decks[deck] = Deck()  // SetDeckCleared
        case 73:  // SetDeckLoaded: a new track, whose cues and grid follow
            decks[deck, default: Deck()].cues = [:]
            decks[deck, default: Deck()].grid = []
            decks[deck, default: Deck()].overview = nil
            decks[deck, default: Deck()].position = 0
        case 69:  // SetDeckOverviewWaveform
            guard case let .bytes(png) = value(2) else { return false }
            artCount += 1
            decks[deck, default: Deck()].overview = Art(id: artCount, data: png)
        case 52: decks[deck, default: Deck()].bpm = value(2)?.float.map(Double.init)  // SetDeckTempo
        case 63:  // SetDeckBeatGrid
            decks[deck, default: Deck()].grid = fields.filter { $0.0 == 2 }.compactMap { _, v -> (sample: Double, beat: Double)? in
                guard case let .bytes(b) = v, let anchor = SystemOne.fields(b) else { return nil }
                let beat = anchor.last { $0.0 == 2 }?.1.int.map { Double(Int32(truncatingIfNeeded: $0)) } ?? 0
                return (anchor.last { $0.0 == 1 }?.1.double ?? 0, beat)
            }.sorted { $0.sample < $1.sample }
        case 64:  // SetDeckQuickCue
            let pad = Int(value(2)?.int ?? 0), argb = value(5)?.int ?? 0
            let color = RGB(UInt8(argb >> 16 & 0xFF), UInt8(argb >> 8 & 0xFF), UInt8(argb & 0xFF))
            decks[deck, default: Deck()].cues[pad] = (value(3)?.double ?? 0, Track.Cue(name: value(4)?.text ?? "", color: color))
        case 65: decks[deck, default: Deck()].cues[Int(value(2)?.int ?? 0)] = nil  // ClearDeckQuickCue
        case 90:  // SetAlbumArtImage
            let index = Int(value(1)?.int ?? 0)
            guard case let .bytes(jpeg) = value(2) else { return false }
            artCount += 1
            art[index] = Art(id: artCount, data: jpeg)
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
        for (pad, c) in d.cues where (0..<8).contains(pad) { track.cues[pad] = c.cue }
        track.overview = d.overview
        if d.samples > 0 { track.marks = d.cues.values.sorted { $0.at < $1.at }.map { Track.Mark(at: $0.at / d.samples, color: $0.cue.color) } }
        // The section the playhead is in and the next one, by where the cues sit.
        let here = (d.position ?? 0) * d.samples
        let ordered = d.cues.values.sorted { $0.at < $1.at }
        track.section = ordered.last { $0.at <= here + 1 }?.cue
        if let next = ordered.first(where: { $0.at > here + 1 }) {
            track.next = next.cue
            if let now = d.beat(here), let then = d.beat(next.at) { track.beatsToNext = max(1, Int((then - now - 0.001).rounded(.up))) }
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
