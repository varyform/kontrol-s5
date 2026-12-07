import AppKit
import Testing
@testable import S5Kit

@Suite struct MenuIconTests {
    @Test func isATemplate() {
        let image = MenuIcon.image()
        #expect(image.isTemplate)
        #expect(image.size == MenuIcon.size)
    }

    /// `S5_THEME_PREVIEW=<dir> swift test --filter writesIconPreview` writes the
    /// icon at 8× on a light and a dark menu bar.
    @Test func writesIconPreview() throws {
        guard let dir = ProcessInfo.processInfo.environment["S5_THEME_PREVIEW"] else { return }
        let scale = 8.0
        let w = Int(MenuIcon.size.width * scale), h = Int(MenuIcon.size.height * scale)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w * 2 + 40, pixelsHigh: h + 20, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        for (k, (bg, fg)) in [(NSColor(white: 0.93, alpha: 1), NSColor.black), (NSColor(white: 0.16, alpha: 1), NSColor.white)].enumerated() {
            let frame = NSRect(x: Double(k * (w + 20)), y: 0, width: Double(w + 20), height: Double(h + 20))
            bg.setFill()
            frame.fill()
            let tinted = NSImage(size: NSSize(width: w, height: h), flipped: false) { r in
                MenuIcon.image().draw(in: r)
                fg.set()
                r.fill(using: .sourceAtop)
                return true
            }
            tinted.draw(in: NSRect(x: frame.minX + 10, y: 10, width: Double(w), height: Double(h)))
        }
        NSGraphicsContext.restoreGraphicsState()
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir).appendingPathComponent("menu-icon.png"))
    }
}
