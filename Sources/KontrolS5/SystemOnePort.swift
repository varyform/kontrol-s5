import CoreMIDI
import Foundation
import S5Kit

/// A MIDI port named like a Rane SYSTEM ONE's, so djay sends it the feed
/// for that controller's screens: tracks, cues, waveforms, the library.
/// Each message goes to `onMessage` on the main thread. With
/// `-systemOneLog YES` each also goes to a log in ~/Library/Logs/Kontrol S5
/// Bridge, with album art and overview waveforms saved beside it.
final class SystemOnePort: @unchecked Sendable {
    static var logging: Bool { UserDefaults.standard.bool(forKey: "systemOneLog") }

    /// Where the log goes, when logging.
    let folder: URL?
    private var client = MIDIClientRef()
    private var source = MIDIEndpointRef()
    private var destination = MIDIEndpointRef()
    private let queue = DispatchQueue(label: "system-one-probe")
    // On `queue`:
    private var sysex: [UInt8] = []
    private var reassembler = SystemOne.Reassembler()
    private var answered = false
    private var counts: [UInt64: Int] = [:]
    private var lastPlayhead: [UInt64: Double] = [:]
    /// Lines already logged: djay repeats its hello and library rows every second or so.
    private var seen: Set<String> = []
    /// What happens to messages split into fragments, for the summary.
    private var fragments: [String: Int] = [:]
    private var log: FileHandle?
    private let started = Date()
    private let onMessage: @MainActor (UInt64, [(UInt64, SystemOne.Value)]) -> Void
    /// When djay last sent anything, to tell a relaunched djay's hello.
    private var lastHeard = Date.distantPast

    init(onMessage: @escaping @MainActor (UInt64, [(UInt64, SystemOne.Value)]) -> Void) throws {
        self.onMessage = onMessage
        if Self.logging {
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let folder = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Logs/Kontrol S5 Bridge/system-one-\(stamp)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appendingPathComponent("feed.log")
            FileManager.default.createFile(atPath: file.path, contents: nil)
            log = try FileHandle(forWritingTo: file)
            self.folder = folder
        } else {
            folder = nil
        }

        let name = SystemOne.portName as CFString
        func check(_ step: String, _ status: OSStatus) throws {
            if status != noErr { throw VirtualMIDI.Failure(step: step, status: status) }
        }
        try check("MIDI client", MIDIClientCreateWithBlock("Kontrol S5 SYSTEM ONE" as CFString, &client, nil))
        // The destination first: djay says hello as soon as it sees the source.
        try check("MIDI destination", MIDIDestinationCreateWithProtocol(client, name, ._1_0, &destination) { [weak self] list, _ in
            let bytes = list.unsafeSequence().flatMap { Self.sysex7($0) }
            self?.queue.async { for b in bytes { self?.received(b) } }
        })
        try check("MIDI source", MIDISourceCreateWithProtocol(client, name, ._1_0, &source))
        write("port \(SystemOne.portName) open; waiting for djay")
        if log != nil { queue.asyncAfter(deadline: .now() + 30) { [weak self] in self?.summary() } }
    }

    deinit {
        MIDIEndpointDispose(source)
        MIDIEndpointDispose(destination)
        MIDIClientDispose(client)
        try? log?.close()
    }

    /// SysEx7 universal MIDI packets as (status, data): status 0 whole, 1 start, 2 continue, 3 end.
    private static func sysex7(_ packet: UnsafePointer<MIDIEventPacket>) -> [[UInt8]] {
        // Packets hold more than the 64 words `words` declares: copying it would cut them off.
        let count = Int(packet.pointee.wordCount)
        let start = UnsafeRawPointer(packet).advanced(by: MemoryLayout<MIDIEventPacket>.offset(of: \.words)!)
        let words = Array(UnsafeBufferPointer(start: start.assumingMemoryBound(to: UInt32.self), count: count))
        let sizes = [1, 1, 1, 2, 2, 4, 1, 1, 2, 2, 2, 3, 3, 4, 4, 4]
        var out: [[UInt8]] = []
        var i = 0
        while i < words.count {
            let w = words[i], type = Int(w >> 28)
            if type == 3, i + 1 < words.count {
                let status = UInt8(w >> 20 & 0xF), n = min(6, Int(w >> 16 & 0xF)), w2 = words[i + 1]
                let data = [UInt8(w >> 8 & 0xFF), UInt8(w & 0xFF), UInt8(w2 >> 24), UInt8(w2 >> 16 & 0xFF),
                            UInt8(w2 >> 8 & 0xFF), UInt8(w2 & 0xFF)]
                out.append([status] + data.prefix(n))
            }
            i += sizes[type]
        }
        return out
    }

    private func received(_ chunk: [UInt8]) {
        let status = chunk[0], data = chunk.dropFirst()
        if status == 0 || status == 1 { sysex = [] }
        sysex += data
        guard status == 0 || status == 3 else { return }
        let header = sysex.count >= 5 ? (index: Int(sysex[1]) | Int(sysex[2]) << 7, total: Int(sysex[3]) | Int(sysex[4]) << 7) : nil
        if sysex.first != 0x70 { fragments["not 70 \(sysex.prefix(3).map { String($0, radix: 16) })", default: 0] += 1 }
        if let header, header.total > 1 { fragments["part \(header.index == 0 ? "first" : header.index == header.total - 1 ? "last" : "middle")", default: 0] += 1 }
        guard let (kind, fields) = reassembler.add(sysex) else {
            if let header, header.index == header.total - 1 { fragments["failed (\(header.total) parts, \(sysex.count) bytes in the last)", default: 0] += 1 }
            return
        }
        if let header, header.total > 1 { fragments["joined \(SystemOne.messages[kind]?.name ?? "\(kind)")", default: 0] += 1 }
        counts[kind, default: 0] += 1
        let deliver = onMessage
        DispatchQueue.main.async { MainActor.assumeIsolated { deliver(kind, fields) } }
        // djay says hello about once a second; it needs an answer once, and
        // again after a silence (djay relaunched), with how much we hold.
        let fresh = Date().timeIntervalSince(lastHeard) > 3
        lastHeard = Date()
        if kind == 1, fresh || !answered {
            answered = true
            send(SystemOne.keepAlive(app: "Kontrol S5 Bridge", version: Self.version))
            send(SystemOne.deviceConfig(rows: Self.rows, covers: Self.covers))
            write("answered djay's hello, asking for \(Self.rows) rows and \(Self.covers) covers")
        }
        if log != nil { handle(kind, fields) }
    }

    private func handle(_ kind: UInt64, _ fields: [(UInt64, SystemOne.Value)]) {
        func field(_ n: UInt64) -> SystemOne.Value? { fields.last { $0.0 == n }?.1 }
        switch kind {
        case 51:
            // The playhead comes many times a second: once a second per deck is plenty.
            let deck = field(1)?.int ?? 0
            let now = Date().timeIntervalSince(started)
            guard now - (lastPlayhead[deck] ?? -1) >= 1 else { return }
            lastPlayhead[deck] = now
        case 62:
            // Waveform pieces: a line per 100.
            guard counts[kind, default: 0] % 100 == 1 else { return }
        case 69, 90, 94:
            if case let .bytes(image) = field(2) {
                let index = field(1)?.int ?? 0
                let jpeg = image.starts(with: [0xFF, 0xD8, 0xFF]), png = image.starts(with: [0x89, 0x50, 0x4E, 0x47])
                let name = "\(SystemOne.messages[kind]?.name ?? "\(kind)")-\(index).\(jpeg ? "jpg" : png ? "png" : "bin")"
                if let folder { try? Data(image).write(to: folder.appendingPathComponent(name)) }
            }
        default: break
        }
        let line = SystemOne.describe(kind, fields)
        guard kind == 51 || seen.insert(line).inserted else { return }
        write(line)
    }

    private func summary() {
        let line = counts.sorted { $0.key < $1.key }
            .map { "\(SystemOne.messages[$0.key]?.name ?? "\($0.key)")×\($0.value)" }.joined(separator: " ")
        write("counts: " + (line.isEmpty ? "nothing from djay yet" : line))
        if !fragments.isEmpty { write("fragments: " + fragments.sorted { $0.key < $1.key }.map { "\($0.key)×\($0.value)" }.joined(separator: ", ")) }
        queue.asyncAfter(deadline: .now() + 30) { [weak self] in self?.summary() }
    }

    private func write(_ line: String) {
        guard let log else { return }
        let t = String(format: "%8.3f", Date().timeIntervalSince(started))
        log.write(Data("\(t) \(line)\n".utf8))
    }

    static let rows: UInt64 = 120, covers: UInt64 = 120
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"

    /// Sends a message to djay, once it has said hello.
    func request(_ body: [UInt8], _ note: String) {
        queue.async { [self] in
            guard answered else { return }
            send(body)
            write(note)
        }
    }

    /// One SysEx body as SysEx7 universal MIDI packets.
    private func send(_ body: [UInt8]) {
        var words: [UInt32] = []
        let chunks = stride(from: 0, to: body.count, by: 6).map { Array(body[$0..<min($0 + 6, body.count)]) }
        for (i, c) in chunks.enumerated() {
            let status: UInt32 = chunks.count == 1 ? 0 : i == 0 ? 1 : i == chunks.count - 1 ? 3 : 2
            let b = c + Array(repeating: 0, count: 6 - c.count)
            words.append(0x3000_0000 | status << 20 | UInt32(c.count) << 16 | UInt32(b[0]) << 8 | UInt32(b[1]))
            words.append(UInt32(b[2]) << 24 | UInt32(b[3]) << 16 | UInt32(b[4]) << 8 | UInt32(b[5]))
        }
        var list = MIDIEventList()
        var packet = MIDIEventListInit(&list, ._1_0)
        for pair in stride(from: 0, to: words.count, by: 2) {
            var two = [words[pair], words[pair + 1]]
            packet = MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, packet, 0, 2, &two)
        }
        MIDIReceivedEventList(source, &list)
    }
}
