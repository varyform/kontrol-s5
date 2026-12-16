import CoreGraphics
import Foundation

/// What the app's window shows of the screens: full colour at the Mac's
/// resolution, rather than the S5's 16-bit, dithered frames.
extension PageRenderer {
    /// A page drawn `scale` times the screen's size: shapes and text sharp on
    /// a Retina display. Per-pixel backgrounds (grain, scanlines, the Matrix
    /// rain) are scaled up pixel for pixel, as the S5 shows them.
    public static func image(_ p: Page, theme: Theme, time: Double = 0, scale: Int = 2) -> CGImage? {
        let w = Pixels.width * scale, h = Pixels.height * scale
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let painter = theme.layout == .matrix ? nil : Backgrounds.painter(theme)
        if painter == nil {
            let px = theme.layout == .matrix ? MatrixRain.pixels(deck: p.deck, time: time, dimAbove: 170)
                : Backgrounds.shared.pixels(for: theme)
            if let bg = Pixels(rgba: px).cgImage {
                ctx.interpolationQuality = .none
                ctx.draw(bg, in: CGRect(x: 0, y: 0, width: w, height: h))
                ctx.interpolationQuality = .default
            }
        }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
        if let painter {
            // As on the screens, painted backgrounds start from white.
            ctx.setFillColor(CGColor(gray: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: Pixels.width, height: Pixels.height))
            ctx.saveGState()
            painter(Canvas(ctx: ctx, theme: theme))
            ctx.restoreGState()
        }
        draw(p, Canvas(ctx: ctx, theme: theme, time: time))
        return ctx.makeImage()
    }
}

extension Pixels {
    /// The screen's picture as an image, for showing on the Mac.
    public var cgImage: CGImage? {
        guard let provider = CGDataProvider(data: Data(rgba) as CFData) else { return nil }
        return CGImage(width: Self.width, height: Self.height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: Self.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

/// Decks to show the themes with when the S5 isn't playing anything.
public enum SampleDecks {
    /// Deck A playing with hotcues; deck B paused in SECTIONS mode.
    public static func states() -> [(name: String, state: BridgeState, side: Side)] {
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

    /// A made-up cover: a gradient with a record on it.
    static func cover(_ id: Int, _ top: RGB, _ bottom: RGB) -> Art? {
        let size = 80
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let gradient = CGGradient(colorsSpace: nil, colors: [Canvas.color(top), Canvas.color(bottom)] as CFArray, locations: nil)!
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 80), end: CGPoint(x: 80, y: 0), options: [])
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.85))
        ctx.fillEllipse(in: CGRect(x: 22, y: 22, width: 36, height: 36))
        ctx.setFillColor(Canvas.color(bottom))
        ctx.fillEllipse(in: CGRect(x: 36, y: 36, width: 8, height: 8))
        return ctx.makeImage().map { Art(id: id, image: $0) }
    }

    /// Made-up tracks for the two sample decks, as djay's SYSTEM ONE feed
    /// would describe them, with painted covers.
    public static func tracks() -> [Track] {
        let intro = Track.Cue(name: "Intro", color: RGB(0, 126, 255)), build = Track.Cue(name: "Buildup", color: RGB(255, 150, 0))
        let drop = Track.Cue(name: "Drop", color: RGB(106, 77, 255)), breakdown = Track.Cue(name: "Breakdown", color: RGB(255, 213, 0))
        let outro = Track.Cue(name: "Outro", color: RGB(0, 126, 255))
        var tracks = [
            Track(title: "Night Drive (Extended Mix)", artist: "Lumen Avenue", art: cover(-1, RGB(255, 120, 60), RGB(120, 30, 160)),
                  elapsed: 151, remaining: 227, progress: 0.4),
            Track(title: "Paper Moons", artist: "The Quiet Hours feat. Ada Vale", art: cover(-2, RGB(40, 200, 220), RGB(20, 40, 120)),
                  elapsed: 290, remaining: 24, progress: 0.92),
        ]
        for k in tracks.indices {
            tracks[k].overview = overview(-10 - k, seed: k)
            tracks[k].marks = zip([0.03, 0.2, 0.31, 0.52, 0.6, 0.72, 0.9], [intro, build, drop, breakdown, build, drop, outro])
                .enumerated().map { Track.Mark(at: $1.0, color: $1.1.color, name: $1.1.name, pad: $0 == 6 ? 7 : $0) }
        }
        for k in tracks.indices {
            let centre = 20_000 + k * 7000
            tracks[k].wave = wave(-20 - k, around: centre, cues: [(Double(centre) + 155 * 6, [drop, outro][k].color, [2, 4][k])])
            tracks[k].wavePoint = centre
            // Where the playhead stands still, so the time left has its milliseconds.
            tracks[k].motion = Track.Motion(point: Double(centre), perSecond: 0, at: 0)
            tracks[k].length = Double(centre) / Wave.pointsPerSecond + Double(tracks[k].remaining ?? 0) - [0.099, 0.613][k]
            (tracks[k].bpm, tracks[k].speed) = [(123.34, 0.011), (125.5, -0.004)][k]
            (tracks[k].keyLock, tracks[k].quantize) = (k == 0, true)
        }
        tracks[0].cues = [intro, build, drop, breakdown, build, drop, nil, outro]
        (tracks[0].section, tracks[0].next, tracks[0].beatsToNext) = (build, drop, 30)
        tracks[1].cues = [intro, drop, breakdown, drop, outro, nil, nil, nil]
        (tracks[1].section, tracks[1].next, tracks[1].beatsToNext) = (drop, outro, 3)
        return tracks
    }

    /// A made-up overview waveform in djay's style: bars coloured by section.
    static func overview(_ id: Int, seed: Int) -> Art? {
        let w = 760, h = 50
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let colors = [RGB(40, 110, 230), RGB(20, 150, 120), RGB(150, 70, 220), RGB(230, 140, 30)]
        var rng = SplitMix(seed: UInt64(seed + 7))
        for x in 0..<w {
            let section = (x * 7 / w + seed) % colors.count
            let level = 0.35 + 0.6 * Double(rng.next() % 1000) / 1000 * (x % 95 < 8 ? 0.4 : 1)
            ctx.setFillColor(Canvas.color(colors[section]))
            let bar = Double(h) * level
            ctx.fill(CGRect(x: Double(x), y: (Double(h) - bar) / 2, width: 1, height: bar))
        }
        return ctx.makeImage().map { Art(id: id, image: $0) }
    }

    /// A made-up detailed waveform: a kick every 155 points (a beat at 122
    /// BPM), hats between, colours drifting from blue to teal.
    static func wave(_ id: Int, around centre: Int, cues: [(point: Double, color: RGB, pad: Int)]) -> Wave {
        var pieces: [Int: [UInt8]] = [:]
        var rng = SplitMix(seed: UInt64(centre))
        let first = (centre - 7000) / 1260 * 1260
        for start in stride(from: first, to: centre + 7000, by: 1260) {
            pieces[start] = (start..<start + 1260).flatMap { i -> [UInt8] in
                let phase = Double(i % 155) / 155
                let kick = max(0, 1 - phase * 5), noise = Double(rng.next() % 100) / 100
                let height = 60 + 170 * kick + 40 * noise * (i % 39 < 6 ? 1 : 0.4)
                return [UInt8(40 * kick), UInt8(80 + 60 * noise), UInt8(150 + 90 * kick), UInt8(min(255, height))]
            }
        }
        let beats = stride(from: first, to: centre + 7000, by: 620).map { (point: Double($0), beat: ($0 - first) / 155) }
        return Wave(id: id, pieces: pieces, beats: beats, cues: cues)
    }

    /// Made-up music for previews of the visualizer: a kick at 124 BPM, a
    /// moving spectrum and a waveform.
    public static func audio(time t: Double) -> AudioFeatures {
        let beatPhase = (t * 124 / 60).truncatingRemainder(dividingBy: 1)
        let beat = Float(max(0, 1 - beatPhase * 2.2))
        let level = Float(0.45 + 0.25 * sin(t * 0.7)) + beat * 0.3
        let bands = (0..<AudioAnalyzer.bandCount).map { i -> Float in
            let f = Double(i) / Double(AudioAnalyzer.bandCount)
            let v = 0.55 * (1 - f) + 0.25 * sin(t * 2.3 + f * 9) + 0.2 * Double(beat) * (1 - f) * 2
            return Float(max(0, min(1, v)))
        }
        let wave = (0..<960).map { i -> Float in
            let x = Double(i) / 960
            return Float(sin(x * 2 * .pi * 6 + t * 9) * 0.5 + sin(x * 2 * .pi * 17 - t * 5) * 0.2) * (0.4 + beat)
        }
        return AudioFeatures(left: min(1, level), right: min(1, level * 0.92 + 0.04), bands: bands, beat: beat, wave: wave)
    }
}
