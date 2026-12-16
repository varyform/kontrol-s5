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
    /// djay's detailed waveform near the playhead, and the playhead in its points.
    public var wave: Wave?
    public var wavePoint: Int?
    /// How the playhead moves through `wave`, so each frame can place it when it's drawn.
    public var motion: Motion?
    /// The deck's tempo in BPM and its speed against the track's own
    /// (0.0465 is +4.65%), finer than the MIDI mapping's; key lock; djay's
    /// quantize switch (one for all decks); the track's length in seconds.
    public var bpm: Double?
    public var speed: Double?
    public var keyLock = false
    public var quantize = false
    public var length: Double?

    /// Seconds left to the millisecond, from where the playhead was put
    /// for this frame; whole seconds without djay's waveform.
    public var left: Double? {
        guard let length, let point = wavePoint, motion != nil else { return remaining.map(Double.init) }
        return max(0, length - Double(point) / Wave.pointsPerSecond)
    }

    public struct Motion: Equatable, Sendable {
        /// The point the playhead was at at `at` (seconds of the system's uptime), and its speed.
        public var point: Double
        public var perSecond: Double
        public var at: Double
    }

    /// Puts `wavePoint` where the playhead is at `now` (system uptime).
    public mutating func advance(to now: Double) {
        guard let m = motion else { return }
        wavePoint = Int(m.point + m.perSecond * min(1, max(0, now - m.at)))
    }

    public struct Mark: Equatable, Sendable {
        public var at: Double
        public var color: RGB
        /// The cue's name, as on its pad ("Drop"), or empty; its pad, 0 is the first.
        public var name: String
        public var pad: Int?
        public init(at: Double, color: RGB, name: String = "", pad: Int? = nil) {
            (self.at, self.color, self.name, self.pad) = (at, color, name, pad)
        }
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

/// djay's detailed waveform for one deck: four bytes a point (red, green,
/// blue, height), a point every 140 samples at 44.1 kHz (315 a second), sent
/// in pieces of 1260 for about 22 seconds either side of the playhead.
/// Immutable: a new piece makes a new one, so pages compare it by id.
public final class Wave: Equatable, @unchecked Sendable {
    public static let pointsPerSecond = 315.0
    public let id: Int
    let pieces: [Int: [UInt8]]
    let pieceSize: Int
    /// Beats and cues (with their pads, 0 is the first), in points.
    public let beats: [(point: Double, beat: Int)]
    public let cues: [(point: Double, color: RGB, pad: Int)]

    init(id: Int, pieces: [Int: [UInt8]], beats: [(point: Double, beat: Int)], cues: [(point: Double, color: RGB, pad: Int)]) {
        (self.id, self.pieces, self.beats, self.cues) = (id, pieces, beats, cues)
        pieceSize = max(1, (pieces.values.first?.count ?? 5040) / 4)
    }

    public static func == (a: Wave, b: Wave) -> Bool { a.id == b.id }

    /// The beat at `point`, counted along the grid's anchors (beat 0 starts a bar).
    public func beat(at point: Double) -> Double? {
        guard beats.count >= 2 else { return nil }
        let i = max(1, min(beats.count - 1, beats.firstIndex { $0.point > point } ?? beats.count - 1))
        let (a, b) = (beats[i - 1], beats[i])
        guard b.point > a.point else { return nil }
        return Double(a.beat) + (point - a.point) / (b.point - a.point) * Double(b.beat - a.beat)
    }

    /// Point `i`'s colour and height (0...255); nil where djay hasn't sent it.
    public func point(_ i: Int) -> (color: RGB, height: UInt8)? {
        guard i >= 0, let piece = pieces[i - i % pieceSize] else { return nil }
        let k = (i % pieceSize) * 4
        guard k + 3 < piece.count else { return nil }
        return (RGB(piece[k], piece[k + 1], piece[k + 2]), piece[k + 3])
    }
}

extension Track {
    /// "3:07"; "-3:07" with `minus`.
    public static func clock(_ seconds: Int, minus: Bool = false) -> String {
        (minus ? "-" : "") + String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
