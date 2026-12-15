import Foundation

extension SampleDecks {
    /// A made-up folder of djay's library, the selection on its fifth row,
    /// deck A's track among them, as a screen shows it with BROWSE in use.
    public static func browser() -> Browser {
        let rows: [(String, String, String, Int, Int, (RGB, RGB)?)] = [
            ("Velvet Static", "Mirror Coast", "7A", 122, 392, (RGB(240, 80, 120), RGB(60, 20, 90))),
            ("Night Drive (Extended Mix)", "Lumen Avenue", "8A", 124, 378, (RGB(255, 120, 60), RGB(120, 30, 160))),
            ("Glasshouse", "Oda Marin", "9A", 123, 415, nil),
            ("After Hours Language", "Seven Rooms", "3B", 120, 351, (RGB(90, 200, 140), RGB(20, 60, 70))),
            ("Low Tide Signals (Club Mix)", "Kasimir & Noor", "8B", 124, 402, (RGB(80, 140, 255), RGB(20, 20, 80))),
            ("Copper Skyline", "Hanna Liv", "12A", 126, 333, nil),
            ("Satellite Hearts", "Parallel Youth", "8A", 122, 367, (RGB(255, 210, 80), RGB(170, 60, 20))),
            ("Somewhere in Between", "Theo Wren", "5A", 118, 421, nil),
        ]
        var lines: [Browser.Line] = []
        for (i, r) in rows.enumerated() {
            let art = r.5.flatMap { cover(-30 - i, $0.0, $0.1) }
            let row = Library.Row(kind: .track, title: r.0, artist: r.1, key: r.2, bpm: r.3, seconds: r.4, played: i < 2)
            lines.append(Browser.Line(index: 13 + i, row: row, art: i == 1 ? tracks()[0].art : art))
        }
        var b = Browser(title: "Late Night", hasParent: true, count: 48, current: 17, lines: Array(lines.prefix(7)))
        b.other = Browser.Other(deck: 1, title: rows[1].0, artist: rows[1].1, key: "8A")
        return b
    }
}
