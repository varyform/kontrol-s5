import Foundation
import S5Kit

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
    private var scheduled = false
    // Used on `queue` only:
    private var drawn: [Page?] = [nil, nil]
    private var images: [[UInt8]?] = [nil, nil]
    private var service: ScreenTransport?
    private var retryAt = Date.distantPast

    /// Called on the worker's queue with a short status for the menu.
    var onStatus: @Sendable (String) -> Void = { _ in }

    func show(_ pages: [Page]) {
        lock.withLock { wanted = pages.map(Optional.some) }
        kick()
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
        let pages = lock.withLock { wanted }
        if ensureService() {
            for (screen, page) in pages.enumerated() {
                guard let page, page != drawn[screen] else { continue }
                if !draw(page, on: screen) { break }
            }
        }
        lock.withLock {
            scheduled = false
            // Pages that came in while drawing, or a failed draw to retry.
            let again = zip(wanted, drawn).contains { $0 != nil && $0 != $1 }
            if again {
                scheduled = true
                let delay: Double = service == nil || retryAt > Date() ? 1 : 0
                queue.asyncAfter(deadline: .now() + delay) { self.drain() }
            }
        }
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
        guard let service else { return false }
        let theme = lock.withLock { self.theme }
        let image = ScreenFrame.rgb565(PageRenderer.render(page, theme: theme), dither: theme.dither)
        guard let rows = ScreenFrame.changedRows(images[screen], image) else {
            drawn[screen] = page
            return true
        }
        do {
            try service.draw(display: screen, frame: ScreenFrame.encode(screen: UInt8(screen), image: image, rows: rows))
            drawn[screen] = page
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
