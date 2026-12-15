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
            page.track = tracks[k]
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
