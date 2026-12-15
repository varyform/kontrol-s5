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
