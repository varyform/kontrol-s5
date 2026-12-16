import CoreGraphics
import Foundation
import ImageIO

/// djay's decks as its SYSTEM ONE feed describes them (deck 1 is A).
public struct DeckFeed: Sendable {
    struct Deck {
        var title = "", artist = ""
        var sampleRate = 0.0, samples = 0.0
        var seconds: Double? { sampleRate > 0 && samples > 0 ? samples / sampleRate : nil }
        /// The playhead (0...1) as djay last sent it, its speed (1 is normal), and djay's clock then.
        var position: Double?
        var velocity = 0.0
        var stamp: Double?
        var art: Int?
        var bpm: Double?
        var speed = 0.0, keyLock = false
        var overview: Art?
        var pieces: [Int: [UInt8]] = [:]
        var wave: Wave?
        var samplesPerPoint: Double { (sampleRate > 0 ? sampleRate : 44100) / Wave.pointsPerSecond }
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
    var art: [Int: Art] = [:]
    public var library = Library()
    private var artCount = 0
    /// Our clock minus djay's, at the quickest delivery seen.
    private var clockOffset: Double?
    private var quantize = false

    public init() {}

    /// Takes in one message that arrived at `now` (seconds, any steady
    /// clock); true when a screen may change.
    public mutating func apply(_ kind: UInt64, _ fields: [(UInt64, SystemOne.Value)], at now: Double = 0) -> Bool {
        func value(_ n: UInt64) -> SystemOne.Value? { fields.last { $0.0 == n }?.1 }
        // Fields left at zero aren't sent, so a missing deck index is deck A.
        let deck = Int(value(1)?.int ?? 0) + 1
        switch kind {
        case 50:  // SetDeckTrackData
            decks[deck, default: Deck()].sampleRate = value(4)?.double ?? 0
            decks[deck, default: Deck()].samples = Double(value(5)?.int ?? 0)
            if let t = value(2)?.text { decks[deck, default: Deck()].title = t.unescaped }
            if let a = value(3)?.text { decks[deck, default: Deck()].artist = a.unescaped }
        case 70: decks[deck, default: Deck()].title = (value(2)?.text ?? "").unescaped  // SetDeckTrackTitle
        case 71: decks[deck, default: Deck()].artist = (value(2)?.text ?? "").unescaped  // SetDeckTrackArtist
        case 51:  // SetDeckPlayheadPosition
            let stamp = value(4)?.double.map { $0 / 1000 }  // djay's clock, in milliseconds
            decks[deck, default: Deck()].position = value(2)?.double ?? 0
            decks[deck, default: Deck()].velocity = value(3)?.double ?? 0
            decks[deck, default: Deck()].stamp = stamp
            if let stamp, now > 0 { clockOffset = min(clockOffset ?? .infinity, now - stamp) }
        case 56: decks[deck, default: Deck()].art = value(2).map { Int($0.int ?? 0) } ?? 0  // SetDeckAlbumArt
        case 55: decks[deck] = Deck()  // SetDeckCleared
        case 73:  // SetDeckLoaded: a new track, whose cues and grid follow
            decks[deck, default: Deck()].cues = [:]
            decks[deck, default: Deck()].grid = []
            decks[deck, default: Deck()].overview = nil
            decks[deck, default: Deck()].pieces = [:]
            decks[deck, default: Deck()].position = 0
        case 62:  // UpdateWaveformChunk
            guard case let .bytes(points) = value(3), points.count % 4 == 0 else { return false }
            var d = decks[deck, default: Deck()]
            d.pieces[Int(value(2)?.int ?? 0)] = points
            // About 26 minutes of track at most.
            if d.pieces.count > 400, let far = d.pieces.keys.max(by: {
                abs(Double($0) - (d.position ?? 0) * d.samples / d.samplesPerPoint)
                    < abs(Double($1) - (d.position ?? 0) * d.samples / d.samplesPerPoint)
            }) { d.pieces[far] = nil }
            decks[deck] = d
        case 69:  // SetDeckOverviewWaveform
            guard case let .bytes(png) = value(2) else { return false }
            artCount += 1
            decks[deck, default: Deck()].overview = Art(id: artCount, data: png)
        case 52: decks[deck, default: Deck()].bpm = value(2)?.float.map(Double.init)  // SetDeckTempo
        case 57: decks[deck, default: Deck()].speed = Double(value(2)?.float ?? 0)  // SetDeckSpeedState
        case 54: decks[deck, default: Deck()].keyLock = (value(2)?.int ?? 0) != 0  // SetDeckKeyLock
        case 99: quantize = (value(1)?.int ?? 0) != 0  // SetQuantizeEnabled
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
            if let image = art[index] { library.cover(index, image) }
        default: return library.apply(kind, fields, art: art)
        }
        if [50, 62, 63, 64, 65, 73].contains(kind), var d = decks[deck] {
            artCount += 1
            let spp = d.samplesPerPoint
            d.wave = d.pieces.isEmpty ? nil : Wave(
                id: artCount, pieces: d.pieces, beats: d.grid.map { ($0.sample / spp, Int($0.beat)) },
                cues: d.cues.map { ($0.value.at / spp, $0.value.cue.color, $0.key) })
            decks[deck] = d
        }
        return true
    }

    /// Where deck `d`'s playhead is at `now`: djay's last position moved on at
    /// its speed since djay sent it (a second at most), so it glides between updates.
    func position(_ d: Deck, at now: Double) -> Double? {
        guard let position = d.position, d.velocity != 0, now > 0, let stamp = d.stamp, let offset = clockOffset,
              let seconds = d.seconds else { return d.position }
        let since = min(1, max(0, now - (stamp + offset)))
        return position + d.velocity * since / seconds
    }

    /// What deck `n` (1 is A) shows at `now` (the clock `apply` was given); nil without a track.
    public func track(_ n: Int, at now: Double = 0) -> Track? {
        guard var d = decks[n], !d.title.isEmpty else { return nil }
        d.position = position(d, at: now)
        var track = Track(title: d.title, artist: d.artist, art: d.art.flatMap { art[$0] })
        if let seconds = d.seconds, let position = d.position {
            let p = min(1, max(0, position))
            track.elapsed = Int(p * seconds)
            track.remaining = Int((seconds - p * seconds).rounded(.up))
            track.progress = (p * 960).rounded() / 960
        }
        for (pad, c) in d.cues where (0..<8).contains(pad) { track.cues[pad] = c.cue }
        (track.bpm, track.speed, track.keyLock, track.quantize, track.length) = (d.bpm, d.speed, d.keyLock, quantize, d.seconds)
        track.overview = d.overview
        track.wave = d.wave
        if d.wave != nil, let position = decks[n]?.position {
            let at = d.stamp.flatMap { stamp in clockOffset.map { stamp + $0 } } ?? now
            track.motion = Track.Motion(point: position * d.samples / d.samplesPerPoint,
                                        perSecond: d.velocity * Wave.pointsPerSecond, at: at)
            track.advance(to: now)
        }
        if d.samples > 0 { track.marks = d.cues.sorted { $0.value.at < $1.value.at }.map {
            Track.Mark(at: $0.value.at / d.samples, color: $0.value.cue.color, name: $0.value.cue.name, pad: $0.key)
        } }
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
