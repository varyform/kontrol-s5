/// Encodes images for the S5's 480x272 screens.
///
/// A frame is a header naming the screen and the rectangle, a stream of
/// commands over pairs of RGB565 big-endian pixels, then a blit and an end
/// marker:
///
///     84 00 <screen> 60 00 00 00 00  x y w h (16-bit big-endian each)
///     00 <n:24>  <n pairs>           n raw pairs
///     01 <n:24>  <pair>              one pair repeated n times
///     03 00 00 00                    blit
///     40 00 <screen> 00              end
///
/// The end marker must name the screen too: the S5 ignores frames for its
/// right screen when it doesn't.
public enum ScreenFrame {
    /// RGBA8 to RGB565, big-endian.
    public static func rgb565(_ px: Pixels) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: Pixels.width * Pixels.height * 2)
        px.rgba.withUnsafeBufferPointer { src in
            out.withUnsafeMutableBufferPointer { dst in
                for i in 0..<(Pixels.width * Pixels.height) {
                    let r = UInt16(src[i * 4]) >> 3, g = UInt16(src[i * 4 + 1]) >> 2, b = UInt16(src[i * 4 + 2]) >> 3
                    let v = r << 11 | g << 5 | b
                    dst[i * 2] = UInt8(v >> 8)
                    dst[i * 2 + 1] = UInt8(v & 0xFF)
                }
            }
        }
        return out
    }

    /// The rows that differ between two RGB565 images, or nil if none do.
    public static func changedRows(_ old: [UInt8]?, _ new: [UInt8]) -> Range<Int>? {
        guard let old, old.count == new.count else { return 0..<Pixels.height }
        let row = Pixels.width * 2
        var first: Int?
        var last = 0
        for y in 0..<Pixels.height where old[y * row..<(y + 1) * row] != new[y * row..<(y + 1) * row] {
            if first == nil { first = y }
            last = y
        }
        return first.map { $0..<(last + 1) }
    }

    /// A frame drawing full-width `rows` of `image` (RGB565 big-endian) on `screen` (0 left, 1 right).
    public static func encode(screen: UInt8, image: [UInt8], rows: Range<Int>) -> [UInt8] {
        let w = Pixels.width
        var f: [UInt8] = [0x84, 0x00, screen, 0x60, 0, 0, 0, 0]
        for v in [0, rows.lowerBound, w, rows.count] { f += [UInt8(v >> 8), UInt8(v & 0xFF)] }

        // Pixels go in pairs: 4 bytes each.
        let start = rows.lowerBound * w * 2
        let pairs = rows.count * w / 2
        image.withUnsafeBufferPointer { img in
            func pair(_ i: Int) -> UInt32 {
                let o = start + i * 4
                return UInt32(img[o]) << 24 | UInt32(img[o + 1]) << 16 | UInt32(img[o + 2]) << 8 | UInt32(img[o + 3])
            }
            func command(_ c: UInt8, _ n: Int) { f += [c, UInt8(n >> 16 & 0xFF), UInt8(n >> 8 & 0xFF), UInt8(n & 0xFF)] }
            func runLength(_ i: Int, upTo limit: Int = .max) -> Int {
                var n = 1
                while n < limit, i + n < pairs, pair(i + n) == pair(i) { n += 1 }
                return n
            }

            var i = 0
            while i < pairs {
                let run = runLength(i)
                if run >= 4 {
                    command(0x01, run)
                    f += img[(start + i * 4)..<(start + i * 4 + 4)]
                    i += run
                    continue
                }
                // Raw pairs up to the next run of 4 or more.
                let rawStart = i
                while i < pairs, runLength(i, upTo: 4) < 4 { i += 1 }
                command(0x00, i - rawStart)
                f += img[(start + rawStart * 4)..<(start + i * 4)]
            }
        }
        f += [0x03, 0, 0, 0, 0x40, 0, screen, 0]
        return f
    }
}
