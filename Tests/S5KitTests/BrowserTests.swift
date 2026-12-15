import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import S5Kit

@Suite struct BrowserTests {
    typealias M = DeckFeedTests

    static func varint(_ field: UInt8, _ v: Int) -> [UInt8] {
        var out: [UInt8] = [field << 3], v = v
        while v >= 0x80 { out.append(UInt8(v & 0x7F) | 0x80); v >>= 7 }
        return out + [UInt8(v)]
    }

    static func track(_ row: UInt8, _ title: String, key: UInt8, bpm: UInt8, seconds: Int, played: Bool = false) -> [UInt8] {
        let t = [0x08, row] + M.string(2, title) + M.string(3, "Artist \(row)") + [0x28, key, 0x30, bpm] + varint(7, seconds)
            + (played ? [0x50, 1] : [])
        return [0x22, UInt8(t.count)] + t
    }

    static func feed(rows: Int = 12, current: UInt8 = 4) -> DeckFeed {
        var feed = DeckFeed()
        var messages: [(UInt64, [UInt8])] = [(10, M.string(1, "Nu Disco")), (19, [0x08, 1]), (80, [0x08, UInt8(rows)]), (82, [0x08, current])]
        for r in 0..<rows {
            messages.append((85, track(UInt8(r), "Track number \(r + 1) (Extended Mix)", key: UInt8(r % 24), bpm: 118 + UInt8(r % 8),
                                       seconds: 200 + r * 3, played: r < 3)))
        }
        for (kind, inner) in messages {
            let (k, f) = M.message(kind, inner)
            let took = feed.apply(k, f)
            #expect(took)
        }
        return feed
    }

    @Test func readsTheLibraryAroundTheSelection() {
        let b = Self.feed().browser(size: 7)
        #expect(b.title == "Nu Disco")
        #expect(b.hasParent)
        #expect(b.count == 12 && b.current == 4)
        #expect(b.lines.map(\.index) == Array(2..<9))
        let row = b.lines[2].row
        #expect(row?.title == "Track number 5 (Extended Mix)")
        #expect(row?.key == "10B")  // djay's KeyType 4
        #expect(row?.bpm == 122)
        #expect(row?.seconds == 212)
        #expect(b.lines[0].row?.played == true)
        // The last rows keep the list full.
        var end = Self.feed(current: 11)
        #expect(end.browser(size: 7).lines.map(\.index) == Array(5..<12))
        let (k, f) = M.message(80, [0x08, 3])
        _ = end.apply(k, f)
        #expect(end.browser(size: 7).lines.count == 3)
    }

    @Test func marksTheOtherDeck() {
        var b = Self.feed().browser(size: 7)
        b.other = Browser.Other(deck: 2, title: "Track number 5 (Extended Mix)", artist: "Artist 4", key: "8A")
        #expect(b.isOther(b.lines[2].row!))
        #expect(!b.isOther(b.lines[3].row!))
        #expect(["8A", "7A", "9A", "8B"].allSatisfy(b.matches))
        #expect(!["7B", "9B", "10A", "2A"].contains(where: b.matches))
        b.other?.key = "12B"
        #expect(b.matches("1B") && b.matches("11B") && b.matches("12A") && !b.matches("1A"))
    }

    @Test func camelotKeys() {
        #expect(Library.camelot(0) == "8B")
        #expect(Library.camelot(1) == "8A")
        #expect(Library.camelot(9) == "12A")
        #expect(Library.camelot(10) == "1B")
        #expect(Library.camelot(23) == "7A")
        #expect(Library.camelot(24) == nil)
    }

    /// `S5_THEME_PREVIEW=<dir> swift test --filter BrowserTests` writes the browser in each theme.
    @Test func drawsTheBrowser() throws {
        var page = Page(SampleDecks.states()[0].1, SampleDecks.states()[0].2)
        let without = PageRenderer.render(page, theme: .graphite)
        page.browser = Self.feed().browser(size: PageRenderer.browserRows)
        page.browser?.other = Browser.Other(deck: 2, title: "Track number 4 (Extended Mix)", artist: "Artist 3", key: "11A")
        #expect(PageRenderer.render(page, theme: .graphite) != without)
        guard let dir = ProcessInfo.processInfo.environment["S5_THEME_PREVIEW"] else { return }
        for theme in Theme.all {
            let image = try #require(PageRenderer.image(page, theme: theme, time: 1, scale: 2))
            let url = URL(fileURLWithPath: dir).appendingPathComponent("browser-\(theme.id).png")
            let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(dest, image, nil)
            CGImageDestinationFinalize(dest)
        }
    }
}
