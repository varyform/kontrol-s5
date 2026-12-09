import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import S5Kit

@Suite struct ThemeTests {
    /// Deck A playing with hotcues; deck B paused in SECTIONS mode.
    static func sampleStates() -> [(String, BridgeState, Side)] {
        var a = BridgeState()
        for (n, token) in [(0, 1), (1, 2), (2, 5), (4, 3), (5, 8)] {
            a.feedback[Address(0, .note, Catalog.Note.hotcue + UInt8(n))] = UInt8(token)
        }
        a.feedback[Address(0, .cc, Catalog.Info.key)] = 10  // 8A
        a.feedback[Address(0, .cc, Catalog.Info.tempo)] = 72
        a.feedback[Address(6, .cc, Catalog.Info.tempoRange)] = 10
        a.feedback[Address(0, .note, Catalog.Note.play)] = 127
        a.feedback[Address(6, .note, Catalog.Info.loaded)] = 127
        a.feedback[Address(6, .cc, Catalog.Info.meter)] = 104
        a.feedback[Address(0, .cc, Catalog.Info.loop + 7)] = 127  // 4 beats
        a.feedback[Address(0, .note, Catalog.Note.fxActive)] = 127
        a.feedback[Address(0, .note, Catalog.Note.fxEnable)] = 127
        a.feedback[Address(0, .note, Catalog.Note.fxEnable + 2)] = 127
        // Where the S5's FX knobs were last turned.
        a.feedback[Address(0, .cc, Catalog.CC.fxWetDry)] = 81
        for (k, v) in [(0, 30), (1, 127), (2, 96)] { a.feedback[Address(0, .cc, Catalog.CC.fxParameter + UInt8(k))] = UInt8(v) }
        a.feedback[Address(0, .note, Catalog.Note.loopPush)] = 127
        a.feedback[Address(0, .note, Catalog.Note.sync)] = 127
        a.feedback[Address(0, .note, Catalog.Note.stemEQ)] = 127  // Neural Mix
        a.feedback[Address(0, .cc, Catalog.Info.progress)] = 47

        var b = BridgeState()
        b.padMode[1] = .sections
        for (n, token) in [(0, 3), (1, 3), (2, 2), (3, 8), (4, 7), (5, 8), (6, 3)] {
            b.feedback[Address(1, .note, Catalog.Note.section + UInt8(n))] = UInt8(token)
        }
        b.feedback[Address(1, .cc, Catalog.Info.key)] = 61  // 7A
        b.feedback[Address(1, .cc, Catalog.Info.tempo)] = 60
        b.feedback[Address(6, .cc, Catalog.Info.tempoRange)] = 10
        b.feedback[Address(6, .note, Catalog.Info.loaded + 1)] = 127
        b.feedback[Address(6, .cc, Catalog.Info.meter + 1)] = 40
        b.feedback[Address(1, .note, Catalog.Note.fxEnable + 1)] = 127  // FX section off
        b.feedback[Address(9, .note, Catalog.Note.sync)] = 127  // master
        b.feedback[Address(1, .cc, Catalog.Info.progress)] = 88
        return [("hotcues", a, .left), ("sections", b, .right)]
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
