import Foundation

/// Djay Pro's native MIDI mapping (`.djayMidiMapping`, an XML property list).
public enum DjayMapping {
    /// The virtual MIDI port's name, which Djay matches the mapping by.
    public static let portName = "Kontrol S5 Bridge"

    public static func plist(_ mapping: Mapping = Mapping()) -> [String: Any] {
        func kind(_ k: MessageKind) -> Int { k == .note ? 1 : 3 }
        let controls: [[String: Any]] = Catalog.entries(mapping).map { e in
            var d: [String: Any] = [
                "keyPath": e.key,
                "midiChannel": Int(e.address.channel),
                "midiData": Int(e.address.number),
                "midiMessageType": kind(e.address.kind),
            ]
            switch e.control {
            case .button: break
            case let .absolute(pickup, flipped):
                if pickup { d["pickupMode"] = true }
                if flipped { d["flipped"] = true }
            case let .relative(flipped):
                d["controlType"] = "rotary-64"
                if flipped { d["flipped"] = true }
            }
            switch e.feedback {
            case .none: break
            case .padColor: d["output"] = [String: Any]()
            case .echo, .value: d["output"] = ["midiMinValue": 0, "midiMaxValue": 127]
            }
            return d
        }
        let outputs: [[String: Any]] = Catalog.outputs.map { o in
            var d: [String: Any] = [
                "keyPath": o.key,
                "midiChannel": Int(o.address.channel),
                "midiData": Int(o.address.number),
                "midiMessageType": kind(o.address.kind),
                "midiMinValue": 0,
                "midiMaxValue": 127,
            ]
            if o.continuous { d["controlType"] = "control" }
            return d
        }
        return [
            "endpointName": portName,
            "schemeVersion": 1,
            "version": 0,
            "controls": controls,
            "outputs": outputs,
            "userInfo": [
                "padColorOff": 0,
                "padColorWhiteActive": 9,
                "padColorsActive": Array(1...8),
            ],
        ]
    }

    public static func data(_ mapping: Mapping = Mapping()) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: plist(mapping), format: .xml, options: 0)
    }
}
