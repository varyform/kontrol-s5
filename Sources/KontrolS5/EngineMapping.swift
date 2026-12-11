import AppKit
import os
import S5Kit

/// What the S5 is doing, as the mapping editor shows it.
struct LiveS5: Equatable {
    /// Buttons held, and knobs, faders and encoders moving.
    var pressed: Set<String> = []
    var shift = [false, false]
    var padMode: [PadMode] = [.hotcue, .hotcue]
    var layer = [1, 2]
}

extension Engine {
    static let djayURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: djayBundleID)

    static func supportFolder() throws -> URL {
        let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                              appropriateFor: nil, create: true)
            .appendingPathComponent("Kontrol S5 Bridge", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static var mappingFile: URL? { try? supportFolder().appendingPathComponent("mapping.json") }

    static func loadMapping() -> Mapping {
        guard let url = mappingFile, let data = try? Data(contentsOf: url),
              let m = try? JSONDecoder().decode(Mapping.self, from: data) else { return Mapping() }
        return m
    }

    private static var presetsFile: URL? { try? supportFolder().appendingPathComponent("presets.json") }

    static func loadPresets() -> [String: Mapping] {
        guard let url = presetsFile, let data = try? Data(contentsOf: url),
              let p = try? JSONDecoder().decode([String: Mapping].self, from: data) else { return [:] }
        return p
    }

    static func savedPresetName() -> String? {
        UserDefaults.standard.string(forKey: "mappingPreset").flatMap { loadPresets()[$0] != nil ? $0 : nil }
    }

    /// Switches to a preset, or to Default with nil.
    func usePreset(_ name: String?) {
        preset = nil
        mapping = name.flatMap { presets[$0] } ?? Mapping()
        preset = name
    }

    /// Keeps the mapping as it is now under `name` and switches to it.
    func savePreset(as name: String) {
        presets[name] = mapping
        preset = name
        savePresets()
    }

    func renamePreset(_ old: String, to name: String) {
        guard let m = presets.removeValue(forKey: old) else { return }
        presets[name] = m
        if preset == old { preset = name }
        savePresets()
    }

    func deletePreset(_ name: String) {
        if preset == name { preset = nil }
        presets[name] = nil
        savePresets()
    }

    func savePresets() {
        guard let url = Self.presetsFile else { return }
        write(presets, to: url)
    }

    func saveMapping() {
        guard let url = Self.mappingFile else { return }
        write(mapping, to: url)
    }

    private func write(_ value: some Encodable, to url: URL) {
        guard !Self.pictures else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try encoder.encode(value).write(to: url, options: .atomic)
        } catch {
            Logger(subsystem: "info.varyform.kontrols5", category: "engine")
                .error("saving \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }
}
