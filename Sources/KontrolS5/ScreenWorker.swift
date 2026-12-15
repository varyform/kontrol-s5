import Foundation
import os
import S5Kit

private let log = Logger(subsystem: "info.varyform.kontrols5", category: "screens")

/// Draws deck pages on the S5's screens off the main thread: through NI's
/// hardware service when it runs (so NI's software can share the S5), straight
/// over USB when it doesn't. Only the latest page per screen is kept; a screen is redrawn when
/// its page changes, and only the rows that changed are sent.
final class ScreenWorker: @unchecked Sendable {
    private let queue = DispatchQueue(label: "info.varyform.kontrols5.screens", qos: .userInteractive)
    private let lock = NSLock()
    // Guarded by `lock`:
    private var wanted: [Page?] = [nil, nil]
    private var theme = Theme.graphite
    private var options = ScreenOptions()
    private var visual: (levels: [Double], skips: Int)?
    private var saving = false
    private var brightness = 1.0
    private var audio: AudioAnalyzer?
    private var scheduled = false
    // Used on `queue` only:
    private var drawn: [Page?] = [nil, nil]
    private var images: [[UInt8]?] = [nil, nil]
    private var service: ScreenTransport?
    private var retryAt = Date.distantPast
    private var visualizer: Visualizer?
    private var screensaver: Screensaver?
    private let clock = ContinuousClock()
    private lazy var epoch = clock.now
    private var frameCount = 0
    private var fpsSince = Date()

    /// Called on the worker's queue with a short status for the menu.
    var onStatus: @Sendable (String) -> Void = { _ in }

    func show(_ pages: [Page]) {
        lock.withLock { wanted = pages.map(Optional.some) }
        kick()
    }

    /// Hands the screens to the visualizer until `hideVisualizer`.
    func showVisualizer(levels: [Double], skips: Int) {
        let start = lock.withLock {
            let was = visual != nil
            visual = (levels, skips)
            return !was
        }
        if start { kick() }
    }

    /// Where the visualizer gets its audio; nil for djay's deck levels.
    func setAudio(_ a: AudioAnalyzer?) {
        lock.withLock { audio = a }
    }

    func hideVisualizer() {
        let was = lock.withLock {
            defer { visual = nil }
            return visual != nil
        }
        if was { invalidate() }
    }

    /// Mystify on both screens until `hideScreensaver`; the visualizer wins over it.
    func showScreensaver() {
        let start = lock.withLock {
            defer { saving = true }
            return !saving
        }
        if start { kick() }
    }

    func hideScreensaver() {
        let was = lock.withLock {
            defer { saving = false }
            return saving
        }
        if was { invalidate() }
    }

    func setBrightness(_ b: Double) {
        let changed = lock.withLock {
            defer { brightness = b }
            return brightness != b
        }
        if changed { invalidate() }
    }

    /// The S5's pixel format, at the chosen brightness.
    private func frame(_ px: Pixels, dither: Bool) -> [UInt8] {
        ScreenFrame.rgb565(px.dimmed(by: lock.withLock { brightness }), dither: dither)
    }

    /// Which visualizer effects and screensaver modes to use, and how long for.
    func setOptions(_ o: ScreenOptions) {
        lock.withLock { options = o }
    }

    /// Frames a second to redraw at by themselves; nil: only when a page changes. Call with `lock` held.
    private var frameRate: Double? {
        theme.frameRate ?? (theme.scrolls && wanted.contains { $0?.scrolling == true } ? 30 : nil)
    }

    func setTheme(_ t: Theme) {
        lock.withLock { theme = t }
        invalidate()
    }

    /// Redraw everything, e.g. after the S5 came back.
    func invalidate() {
        queue.async {
            self.drawn = [nil, nil]
            self.images = [nil, nil]
        }
        kick()
    }

    /// Blank both screens before quitting; waits at most a second or so.
    func blank() {
        let done = DispatchSemaphore(value: 0)
        queue.async {
            if let service = self.service {
                let black = ScreenFrame.rgb565(.filled(RGB(0, 0, 0)))
                for screen in 0..<2 {
                    try? service.draw(display: screen,
                                      frame: ScreenFrame.encode(screen: UInt8(screen), image: black, rows: 0..<Pixels.height))
                }
                service.close()
            }
            done.signal()
        }
        _ = done.wait(timeout: .now() + 1.5)
    }

    private func kick() {
        let start = lock.withLock {
            defer { scheduled = true }
            return !scheduled
        }
        if start { queue.async { self.drain() } }
    }

    private func drain() {
        let (pages, visual, saving) = lock.withLock { (wanted, self.visual, self.saving) }
        var pause = 0.0
        if ensureService() {
            if let visual {
                let started = Date()
                drawVisualizer(visual.levels, visual.skips)
                pause = max(0, 1.0 / 30 - Date().timeIntervalSince(started))
            } else if saving {
                let started = Date()
                drawScreensaver()
                pause = max(0, 1.0 / 30 - Date().timeIntervalSince(started))
            } else {
                visualizer = nil
                screensaver = nil
                // Animated themes and scrolling waveforms redraw on a timer; others when a page changes.
                let rate = lock.withLock { frameRate }
                let started = Date()
                for (screen, page) in pages.enumerated() {
                    guard let page, rate != nil || page != drawn[screen] else { continue }
                    if !draw(page, on: screen) { break }
                }
                if let rate { pause = max(0, 1 / rate - Date().timeIntervalSince(started)) }
            }
        }
        lock.withLock {
            scheduled = false
            // The visualizer's next frame, pages that came in while drawing, or a failed draw to retry.
            let again = self.visual != nil || self.saving || (frameRate != nil && wanted.contains { $0 != nil }) || zip(wanted, drawn).contains { $0 != nil && $0 != $1 }
            if again {
                scheduled = true
                let delay: Double = service == nil || retryAt > Date() ? 1 : pause
                queue.asyncAfter(deadline: .now() + delay) { self.drain() }
            }
        }
    }

    private func drawVisualizer(_ levels: [Double], _ skips: Int) {
        let options = lock.withLock { self.options }
        if visualizer == nil { visualizer = Visualizer(effect: options.visualizers.randomElement() ?? 0) }
        visualizer!.rotation = options.visualizers
        visualizer!.duration = options.visualizerSeconds
        let elapsed = clock.now - epoch
        let time = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        let audio = lock.withLock { self.audio }
        let heard = audio?.hasSignal == true
        let features = heard ? audio!.features(time: time) : AudioFeatures.levels(levels)
        let frames = visualizer!.frame(time: time, audio: features, skips: skips)
        for (screen, px) in frames.enumerated() {
            guard push(frame(px, dither: true), on: screen) else { return }
        }
        // Pages redraw in full once the visualizer stops.
        drawn = [nil, nil]
        frameCount += 1
        if Date().timeIntervalSince(fpsSince) >= 5 {
            log.info("visualizer \(self.visualizer!.effectName, privacy: .public) on \(heard ? "system audio" : "deck levels", privacy: .public): \(Double(self.frameCount) / Date().timeIntervalSince(self.fpsSince), format: .fixed(precision: 1)) fps")
            frameCount = 0
            fpsSince = Date()
        }
    }

    private func drawScreensaver() {
        if screensaver == nil {
            screensaver = Screensaver(mode: lock.withLock { options.screensavers.randomElement() })
            log.info("screensaver: \(self.screensaver!.modeName, privacy: .public)")
        }
        let elapsed = clock.now - epoch
        let time = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        for (screen, px) in screensaver!.frame(time: time).enumerated() {
            guard push(frame(px, dither: false), on: screen) else { return }
        }
        drawn = [nil, nil]
    }

    private func ensureService() -> Bool {
        if service != nil { return true }
        guard Date() >= retryAt else { return false }
        do {
            service = try connect()
            return true
        } catch {
            onStatus("\(error)")
            retryAt = Date() + 3
            return false
        }
    }

    private func connect() throws -> ScreenTransport {
        let ni = NIService()
        ni.onControl = { [weak self] has in
            guard let self else { return }
            self.onStatus(has ? "on (NI service)" : "another app has them")
            if has { self.invalidate() }
        }
        do {
            try ni.connect(productID: S5Layout.productID)
            onStatus("on (NI service)")
            return ni
        } catch NIService.Failure.notRunning {
            let usb = try USBScreens()
            onStatus("on (USB)")
            return usb
        }
    }

    private func draw(_ page: Page, on screen: Int) -> Bool {
        let theme = lock.withLock { self.theme }
        let elapsed = clock.now - epoch
        let time = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        // A scrolling waveform is placed where the playhead is as this frame is drawn.
        var shown = page
        shown.track?.advance(to: ProcessInfo.processInfo.systemUptime)
        let image = frame(PageRenderer.render(shown, theme: theme, time: time), dither: theme.dither)
        guard push(image, on: screen) else { return false }
        drawn[screen] = page
        return true
    }

    /// Sends the rows of `image` that differ from what the screen shows.
    private func push(_ image: [UInt8], on screen: Int) -> Bool {
        guard let service else { return false }
        guard let rows = ScreenFrame.changedRows(images[screen], image) else { return true }
        do {
            try service.draw(display: screen, frame: ScreenFrame.encode(screen: UInt8(screen), image: image, rows: rows))
            images[screen] = image
            return true
        } catch NIService.Failure.frameRejected {
            onStatus("another app has them")
            retryAt = Date() + 2
            images[screen] = nil
            return false
        } catch {
            onStatus("\(error)")
            self.service?.close()
            self.service = nil
            retryAt = Date() + 3
            images = [nil, nil]
            return false
        }
    }
}
