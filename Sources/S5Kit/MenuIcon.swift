import AppKit

/// The menu bar icon: the S5 from above, drawn as a template so macOS tints
/// it for light and dark menu bars. Two screens with pads under them, two
/// faders between.
public enum MenuIcon {
    public static let size = NSSize(width: 24, height: 15)

    public static func image() -> NSImage {
        let image = NSImage(size: size, flipped: true) { _ in
            draw()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Kontrol S5"
        return image
    }

    static func draw() {
        NSColor.black.set()
        let body = NSBezierPath(roundedRect: NSRect(x: 0.75, y: 0.75, width: 22.5, height: 13.5), xRadius: 2.5, yRadius: 2.5)
        body.lineWidth = 1.5
        body.stroke()

        for left in [3.0, 15.0] {
            // Screen, and a row of pads under it.
            NSBezierPath(roundedRect: NSRect(x: left, y: 3, width: 6, height: 4), xRadius: 0.8, yRadius: 0.8).fill()
            for col in 0..<3 {
                NSRect(x: left + Double(col) * 2.25, y: 9, width: 1.5, height: 2.5).fill()
            }
        }

        // Mixer: two faders.
        for (k, cap) in [5.5, 8.0].enumerated() {
            let x = 11.0 + Double(k) * 1.75
            NSRect(x: x, y: 3, width: 0.5, height: 8.5).fill()
            NSRect(x: x - 0.5, y: cap, width: 1.5, height: 1.5).fill()
        }
    }
}
