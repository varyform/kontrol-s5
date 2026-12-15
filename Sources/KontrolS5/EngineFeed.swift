import Foundation
import os
import S5Kit

private let log = Logger(subsystem: "info.varyform.kontrols5", category: "system-one")

extension Engine {
    /// djay's SYSTEM ONE feed, for the track on each deck screen, when track info is on.
    func startSystemOne() {
        guard trackInfo, systemOne == nil, !Self.pictures else { return }
        do {
            let port = try SystemOnePort { [weak self] kind, fields in
                guard let self else { return }
                feedHeard = ProcessInfo.processInfo.systemUptime
                if !feedConnected { feedConnected = true }
                _ = feed.apply(kind, fields, at: feedHeard)
            }
            systemOne = port
            log.notice("SYSTEM ONE feed on\(port.folder.map { "; logging to \($0.path)" } ?? "", privacy: .public)")
        } catch {
            log.error("SYSTEM ONE feed: \(String(describing: error), privacy: .public)")
        }
    }

    /// djay says hello every second or so: quiet for longer, it's gone, and
    /// what it said of the decks with it.
    func checkFeed() {
        guard feedConnected, !Self.pictures, ProcessInfo.processInfo.systemUptime - feedHeard > 3 else { return }
        feedConnected = false
        feed = DeckFeed()
    }

    /// Closes the port (djay then stops sending) and forgets what it said.
    func stopSystemOne() {
        systemOne = nil
        feed = DeckFeed()
        feedConnected = false
    }
}

/// When each side shows djay's library: while its BROWSE knob is touched,
/// and for a while after it turns or is let go, until a push loads a track.
struct BrowseTimer {
    static let linger = 3.0
    private var turns = [0, 0], loads = [0, 0], touched = [false, false]
    private var until = [0.0, 0.0], loaded = [false, false]
    /// When we last asked djay for library rows.
    var asked = 0.0

    mutating func update(_ side: Side, _ st: BridgeState, now: Double) -> Bool {
        let i = side.rawValue
        if st.browseLoads[i] != loads[i] {
            loads[i] = st.browseLoads[i]
            (until[i], loaded[i]) = (0, true)
        }
        if st.browseTurns[i] != turns[i] {
            turns[i] = st.browseTurns[i]
            (until[i], loaded[i]) = (now + Self.linger, false)
        }
        if st.browseTouched[i] != touched[i] {
            touched[i] = st.browseTouched[i]
            if touched[i] { loaded[i] = false } else if !loaded[i] { until[i] = max(until[i], now + 1) }
        }
        return (touched[i] && !loaded[i]) || now < until[i]
    }
}

extension Engine {
    /// Whether `side` shows djay's library now; only with the feed on and a library from it.
    func browsing(_ side: Side, _ st: BridgeState) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        let on = browseTimer.update(side, st, now: now) && systemOne != nil
            && (feed.library.count > 0 || !feed.library.title.isEmpty)
        // djay sends only the rows near its viewport: ask for those we'd show
        // and don't have, a little before them so scrolling back finds them too.
        if on, let row = feed.missingRow(size: PageRenderer.browserRows), now - browseTimer.asked >= 0.5 {
            browseTimer.asked = now
            systemOne?.request(SystemOne.libraryViewport(row - 20), "asked for the library from row \(max(0, row - 20))")
        }
        return on
    }
}
