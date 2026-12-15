import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Testing
@testable import S5Kit

@Suite struct SystemOneTests {
    @Test func packingRoundTrips() {
        let bytes: [UInt8] = (0..<200).map { UInt8(truncatingIfNeeded: $0 &* 37) }
        let packed = SystemOne.pack(bytes)
        #expect(packed.allSatisfy { $0 < 0x80 })
        #expect(Array(SystemOne.unpack(packed).prefix(bytes.count)) == bytes)
    }

    /// SetDeckQuickCue { deckIndex 1, index 3, position 12.5, name "Drop", color 7 }.
    static let cue: [UInt8] = {
        let position = Array(withUnsafeBytes(of: (12.5).bitPattern.littleEndian, Array.init))
        let inner: [UInt8] = [0x08, 1, 0x10, 3, 0x19] + position + [0x22, 4] + Array("Drop".utf8) + [0x28, 7]
        return [0x82, 0x04, UInt8(inner.count)] + inner  // field 64, length-delimited
    }()

    @Test func readsAWholeMessage() throws {
        var r = SystemOne.Reassembler()
        let message = r.add(SystemOne.sysex(Self.cue))
        let (kind, fields) = try #require(message)
        #expect(kind == 64)
        #expect(fields.first { $0.0 == 3 }?.1.double == 12.5)
        #expect(fields.first { $0.0 == 4 }?.1.text == "Drop")
        #expect(SystemOne.describe(kind, fields) == "SetDeckQuickCue deckIndex=1 index=3 position=12.5 name=\"Drop\" color=7")
    }

    @Test func joinsFragmentsAndDropsBrokenRuns() throws {
        let data = SystemOne.pack(Self.cue)
        let half = data.count / 2
        let first: [UInt8] = [0x70, 0, 0, 2, 0] + data[..<half], second: [UInt8] = [0x70, 1, 0, 2, 0] + data[half...]
        var r = SystemOne.Reassembler()
        let partial = r.add(first), whole = r.add(second)
        #expect(partial == nil)
        #expect(try #require(whole).kind == 64)
        // A second fragment without its first is dropped.
        let orphan = r.add(second)
        #expect(orphan == nil)
    }

    @Test func keepAliveIsAHelloMessage() throws {
        var r = SystemOne.Reassembler()
        let message = r.add(SystemOne.keepAlive(app: "Kontrol S5 Bridge", version: "1.0"))
        let (kind, fields) = try #require(message)
        #expect(kind == 1)
        #expect(fields.map(\.1.text) == ["Kontrol S5 Bridge", "1.0"])
    }
}

@Suite struct TrackHeaderTests {
    /// `S5_THEME_PREVIEW=<dir> swift test --filter TrackHeaderTests` writes
    /// both sample decks with their tracks in each theme.
    @Test func tracksChangeTheHeader() throws {
        let tracks = SampleDecks.tracks()
        for (k, (_, state, side)) in SampleDecks.states().enumerated() {
            var page = Page(state, side)
            let without = PageRenderer.render(page, theme: .graphite)
            page.show(tracks[k])
            #expect(PageRenderer.render(page, theme: .graphite) != without)
            if let dir = ProcessInfo.processInfo.environment["S5_THEME_PREVIEW"] {
                for theme in Theme.all {
                    let image = try #require(PageRenderer.image(page, theme: theme, time: 1, scale: 2))
                    let url = URL(fileURLWithPath: dir).appendingPathComponent("track-\(theme.id)-\(k).png")
                    let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
                    CGImageDestinationAddImage(dest, image, nil)
                    CGImageDestinationFinalize(dest)
                }
            }
        }
    }
}

@Suite struct DeckFeedTests {
    static func message(_ kind: UInt64, _ inner: [UInt8]) -> (UInt64, [(UInt64, SystemOne.Value)]) {
        (kind, SystemOne.fields(inner)!)
    }
    static func double(_ field: UInt8, _ v: Double) -> [UInt8] {
        [field << 3 | 1] + withUnsafeBytes(of: v.bitPattern.littleEndian, Array.init)
    }
    static func string(_ field: UInt8, _ s: String) -> [UInt8] { [field << 3 | 2, UInt8(s.utf8.count)] + Array(s.utf8) }

    /// A 60-second track at 44.1 kHz and 120 BPM: a beat every 22050 samples.
    @Test func countsBarsToTheNextCue() {
        var feed = DeckFeed()
        let length: [UInt8] = [0x28] + [0x80, 0xBE, 0xA1, 0x01]  // 2_646_000 samples
        let anchor = { (sample: Double, beat: UInt8) -> [UInt8] in
            let a = Self.double(1, sample) + [0x10, beat]
            return [0x12, UInt8(a.count)] + a
        }
        for (kind, inner) in [
            (70, Self.string(2, "Test")), (73, []),
            (50, Self.string(2, "Test") + Self.double(4, 44100) + length),
            (63, anchor(0, 0) + anchor(88200, 4)),
            (64, [0x10, 0] + Self.double(3, 0) + Self.string(4, "Intro") + [0x28, 0x7F]),
            (64, [0x10, 2] + Self.double(3, 22050 * 32) + Self.string(4, "Drop") + [0x28, 0x7F]),
            (51, Self.double(2, 22050.0 * 2 / 2_646_000)),  // two beats in
        ] as [(UInt64, [UInt8])] {
            let (k, f) = Self.message(kind, inner)
            _ = feed.apply(k, f)
        }
        let track = feed.track(1)
        #expect(track?.section?.name == "Intro")
        #expect(track?.next?.name == "Drop")
        #expect(track?.beatsToNext == 30)
        #expect(track?.cues[2]?.name == "Drop")
        #expect(track?.remaining == 59)
    }
}
