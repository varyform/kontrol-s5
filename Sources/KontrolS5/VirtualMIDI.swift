import CoreMIDI
import Foundation
import S5Kit

/// A virtual MIDI source Djay reads controls from and a destination it sends
/// feedback to. Both share one name, so Djay shows one device.
final class VirtualMIDI: MIDISink {
    private var client = MIDIClientRef()
    private var source = MIDIEndpointRef()
    private var destination = MIDIEndpointRef()

    struct Failure: Error, CustomStringConvertible {
        let step: String
        let status: OSStatus
        var description: String { "\(step) failed (\(status))" }
    }

    /// `onReceive` runs on a CoreMIDI thread.
    init(name: String, onReceive: @escaping @Sendable (MIDIMessage) -> Void) throws {
        func check(_ step: String, _ status: OSStatus) throws {
            if status != noErr { throw Failure(step: step, status: status) }
        }
        try check("MIDI client", MIDIClientCreateWithBlock(name as CFString, &client, nil))
        // The destination comes first: Djay may send its state as soon as the source appears.
        try check("MIDI destination", MIDIDestinationCreateWithProtocol(client, name as CFString, ._1_0, &destination) { list, _ in
            for packet in list.unsafeSequence() {
                for message in Self.messages(packet) { onReceive(message) }
            }
        })
        try check("MIDI source", MIDISourceCreateWithProtocol(client, name as CFString, ._1_0, &source))
        // Stable IDs, so Djay recognises the port across launches.
        MIDIObjectSetIntegerProperty(destination, kMIDIPropertyUniqueID, 0x5335_4252)
        MIDIObjectSetIntegerProperty(source, kMIDIPropertyUniqueID, 0x5335_4253)
    }

    deinit {
        MIDIEndpointDispose(source)
        MIDIEndpointDispose(destination)
        MIDIClientDispose(client)
    }

    /// MIDI 1.0 channel-voice messages in a packet of universal MIDI packets.
    static func messages(_ packet: UnsafePointer<MIDIEventPacket>) -> [MIDIMessage] {
        let count = Int(packet.pointee.wordCount)
        let words = withUnsafeBytes(of: packet.pointee.words) { Array($0.bindMemory(to: UInt32.self).prefix(count)) }
        // Words per message by UMP message type.
        let sizes = [1, 1, 1, 2, 2, 4, 1, 1, 2, 2, 2, 3, 3, 4, 4, 4]
        var out: [MIDIMessage] = []
        var i = 0
        while i < words.count {
            let w = words[i]
            let type = Int(w >> 28)
            if type == 2, let m = MIDIMessage(status: UInt8(w >> 16 & 0xFF), UInt8(w >> 8 & 0x7F), UInt8(w & 0x7F)) {
                out.append(m)
            }
            i += sizes[type]
        }
        return out
    }

    func send(_ message: MIDIMessage) {
        let b = message.bytes
        var word: UInt32 = 0x2000_0000 | UInt32(b[0]) << 16 | UInt32(b[1]) << 8 | UInt32(b[2])
        var list = MIDIEventList()
        let packet = MIDIEventListInit(&list, ._1_0)
        MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, packet, 0, 1, &word)
        MIDIReceivedEventList(source, &list)
    }
}
