import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import S5Kit

@Suite struct ThemeTests {
    static func sampleStates() -> [(String, BridgeState, Side)] {
        SampleDecks.states().map { ($0.name, $0.state, $0.side) }
    }

    @Test func everyThemeRendersAndIsStable() {
        for theme in Theme.all {
            for (_, st, side) in Self.sampleStates() {
                let a = PageRenderer.render(Page(st, side), theme: theme)
                let b = PageRenderer.render(Page(st, side), theme: theme)
                #expect(a == b, "\(theme.name) must render the same frame twice")
                #expect(ScreenFrame.rgb565(a, dither: theme.dither) == ScreenFrame.rgb565(b, dither: theme.dither))
            }
        }
    }

    /// The window's previews draw what the screens do, only sharper.
    @Test func previewsMatchTheScreens() throws {
        for theme in Theme.all {
            let (_, st, side) = Self.sampleStates()[0]
            let page = Page(st, side)
            let image = try #require(PageRenderer.image(page, theme: theme, time: 1, scale: 1))
            var px = [UInt8](repeating: 0, count: Pixels.width * Pixels.height * 4)
            px.withUnsafeMutableBytes { buf in
                let ctx = CGContext(data: buf.baseAddress, width: Pixels.width, height: Pixels.height, bitsPerComponent: 8,
                                    bytesPerRow: Pixels.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: Pixels.width, height: Pixels.height))
            }
            #expect(Pixels(rgba: px) == PageRenderer.render(page, theme: theme, time: 1), "\(theme.name)")
            if let dir = ProcessInfo.processInfo.environment["S5_THEME_PREVIEW"],
               let big = PageRenderer.image(page, theme: theme, time: 1, scale: 2) {
                let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: dir).appendingPathComponent("\(theme.id)@2x.png") as CFURL,
                                                           UTType.png.identifier as CFString, 1, nil)!
                CGImageDestinationAddImage(dest, big, nil)
                CGImageDestinationFinalize(dest)
            }
        }
    }

    @Test func matrixRainFalls() {
        let (_, st, side) = Self.sampleStates()[0]
        let page = Page(st, side)
        #expect(Theme.matrix.frameRate != nil && Theme.graphite.frameRate == nil)
        let a = PageRenderer.render(page, theme: .matrix, time: 1)
        #expect(a == PageRenderer.render(page, theme: .matrix, time: 1), "the same moment draws the same frame")
        #expect(a != PageRenderer.render(page, theme: .matrix, time: 1.5), "the rain moves")
        #expect(PageRenderer.render(page, theme: .graphite, time: 1) == PageRenderer.render(page, theme: .graphite, time: 5))
    }

    @Test func themeIDsAreUnique() {
        #expect(Set(Theme.all.map(\.id)).count == Theme.all.count)
        #expect(Theme.named("estepario") == .drummer, "a theme saved before the rename is kept")
        #expect(Theme.named("nope") == .graphite)
    }

    /// `S5_THEME_PREVIEW=<dir> swift test --filter writesPreviews` writes PNGs
    /// of what the S5 shows (16-bit, dithered) for each theme.
    @Test func writesPreviews() throws {
        guard let dir = ProcessInfo.processInfo.environment["S5_THEME_PREVIEW"] else { return }
        for theme in Theme.all {
            for (name, st, side) in Self.sampleStates() {
                let px = PageRenderer.render(Page(st, side), theme: theme)
                let shown = ScreenFrame.preview(ScreenFrame.rgb565(px, dither: theme.dither))
                try Self.writePNG(shown, to: URL(fileURLWithPath: dir).appendingPathComponent("\(theme.id)-\(name).png"))
            }
        }
    }

    /// `S5_THEME_PREVIEW=<dir>` also writes two seconds of Matrix frames.
    @Test func writesMatrixFrames() throws {
        guard let dir = ProcessInfo.processInfo.environment["S5_THEME_PREVIEW"] else { return }
        let (_, st, side) = Self.sampleStates()[0]
        for f in 0..<30 {
            let px = PageRenderer.render(Page(st, side), theme: .matrix, time: 3 + Double(f) / MatrixRain.fps)
            let shown = ScreenFrame.preview(ScreenFrame.rgb565(px, dither: true))
            try Self.writePNG(shown, to: URL(fileURLWithPath: dir).appendingPathComponent(String(format: "matrix-frame-%02d.png", f)))
        }
    }

    /// `S5_THEME_PREVIEW=<dir>` also writes the drummer playing.
    @Test func writesDrummerFrames() throws {
        guard let dir = ProcessInfo.processInfo.environment["S5_THEME_PREVIEW"] else { return }
        let (_, st, side) = Self.sampleStates()[0]
        for f in 0..<40 {
            let px = PageRenderer.render(Page(st, side), theme: .drummer, time: 2 + Double(f) / 20)
            let shown = ScreenFrame.preview(ScreenFrame.rgb565(px, dither: true))
            try Self.writePNG(shown, to: URL(fileURLWithPath: dir).appendingPathComponent(String(format: "drummer-frame-%02d.png", f)))
        }
    }

    static func writePNG(_ px: Pixels, to url: URL) throws {
        try writePNG(px.rgba, width: Pixels.width, height: Pixels.height, to: url)
    }

    static func writePNG(_ rgba: [UInt8], width: Int, height: Int, to url: URL) throws {
        let data = Data(rgba)
        let provider = CGDataProvider(data: data as CFData)!
        let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                            bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    }
}
