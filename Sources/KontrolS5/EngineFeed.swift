import Foundation
import os
import S5Kit

private let log = Logger(subsystem: "info.varyform.kontrols5", category: "system-one")

extension Engine {
    /// djay's SYSTEM ONE feed, for the track on each deck screen: on with
    /// `-systemOne YES` while it's an experiment.
    func startSystemOne() {
        guard SystemOneProbe.enabled else { return }
        do {
            let probe = try SystemOneProbe { [weak self] kind, fields in _ = self?.feed.apply(kind, fields, at: ProcessInfo.processInfo.systemUptime) }
            systemOne = probe
            log.notice("SYSTEM ONE feed on; logging to \(probe.folder.path, privacy: .public)")
        } catch {
            log.error("SYSTEM ONE feed: \(String(describing: error), privacy: .public)")
        }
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
