import AppKit
import Observation
import os
import S5Kit

/// Runs the bridge on the main thread: S5 input to Djay MIDI, Djay feedback
/// to LEDs and screens.
private let log = Logger(subsystem: "info.varyform.kontrols5", category: "engine")

@MainActor
@Observable
final class Engine {
    private(set) var controller = "Looking for the S5…" { didSet { log.notice("controller: \(self.controller, privacy: .public)") } }
    private(set) var screens = "waiting" { didSet { log.notice("screens: \(self.screens, privacy: .public)") } }
    /// The screens' theme, remembered between launches.
    var theme = Theme.named(UserDefaults.standard.string(forKey: "screenTheme")) {
        didSet {
            UserDefaults.standard.set(theme.id, forKey: "screenTheme")
            screenWorker.setTheme(theme)
        }
    }
    /// LED and screen brightness, a step of `Engine.brightnessLevels`, remembered between launches.
    static let brightnessLevels = [1.0, 0.6, 0.3, 0.1]
    var brightness = min(UserDefaults.standard.integer(forKey: "brightness"), Engine.brightnessLevels.count - 1) {
        didSet {
            UserDefaults.standard.set(brightness, forKey: "brightness")
            screenWorker.setBrightness(Self.brightnessLevels[brightness])
            sentLEDs = [:]
        }
    }
    private(set) var midiStatus = "starting" { didSet { log.notice("MIDI: \(self.midiStatus, privacy: .public)") } }

    @ObservationIgnored private let hid = HIDController()
    @ObservationIgnored private var midi: VirtualMIDI?
    @ObservationIgnored private var bridge: Bridge?
    @ObservationIgnored private var decoder = InputDecoder()
    @ObservationIgnored private let screenWorker = ScreenWorker()
    @ObservationIgnored private var sentLEDs: [UInt8: [UInt8]] = [:]
    @ObservationIgnored private var lastPages: [Page] = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var ticks = 0
    /// System audio for the visualizer (a `SystemAudio` on macOS 14.2+).
    @ObservationIgnored private var systemAudio: AnyObject?
    @ObservationIgnored private var visualizerOn = false
    @ObservationIgnored private var themeSteps = 0
    @ObservationIgnored private var brightnessSteps = 0
    /// Mystify on the screens once nothing has played and the S5 sat untouched
    /// this long (short for now, while trying it out).
    @ObservationIgnored private var idle = Idle(after: 10)
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    func start() {
        do {
            let midi = try VirtualMIDI(name: DjayMapping.portName) { [weak self] message in
                log.debug("from djay: \(message.bytes.map { String(format: "%02X", $0) }.joined(separator: " "), privacy: .public)")
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.bridge?.feedback(message) } }
            }
            self.midi = midi
            bridge = Bridge(midi: midi)
            midiStatus = "“\(DjayMapping.portName)”"
        } catch {
            midiStatus = "unavailable: \(error)"
        }

        screenWorker.setTheme(theme)
        screenWorker.setBrightness(Self.brightnessLevels[brightness])
        screenWorker.onStatus = { [weak self] status in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.screens = status } }
        }
        hid.onConnect = { [weak self] connected in self?.connected(connected) }
        hid.onReport = { [weak self] report in self?.received(report) }
        hid.start()

        let timer = Timer(timeInterval: 0.015, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Dark LEDs and blank screens, so the S5 doesn't look alive after quitting.
    func stop() {
        timer?.invalidate()
        listen(false)
        for (id, bytes) in LEDFrame().reports { hid.send(report: id, bytes) }
        screenWorker.blank()
    }

    private func connected(_ yes: Bool) {
        controller = yes ? "S5 connected" : "S5 not connected"
        decoder = InputDecoder()
        sentLEDs = [:]
        lastPages = []
        idle.touched(now: now)
        if yes { screenWorker.invalidate() }
    }

    private func received(_ report: [UInt8]) {
        guard let bridge else { return }
        let events = decoder.decode(report)
        if !events.isEmpty { idle.touched(now: now) }
        for event in events { bridge.handle(event) }
    }

    private func tick() {
        guard let bridge, hid.isConnected else { return }
        if bridge.state.brightnessSteps != brightnessSteps {
            // Darker on each press, round to full again; Shift goes back up and stops at full.
            let n = Self.brightnessLevels.count
            let delta = bridge.state.brightnessSteps - brightnessSteps
            brightness = delta > 0 ? (brightness + delta) % n : max(0, brightness + delta)
            brightnessSteps = bridge.state.brightnessSteps
        }
        let leds = LEDRenderer.render(bridge.state).scaled(by: Self.brightnessLevels[brightness])
        for (id, bytes) in leds.reports where sentLEDs[id] != bytes {
            if hid.send(report: id, bytes) { sentLEDs[id] = bytes }
        }
        if bridge.state.themeSteps != themeSteps {
            let all = Theme.all, at = all.firstIndex(of: theme) ?? 0
            theme = all[((at + bridge.state.themeSteps - themeSteps) % all.count + all.count) % all.count]
            themeSteps = bridge.state.themeSteps
        }
        // Screens at about 30 frames a second.
        ticks += 1
        guard ticks % 2 == 0 else { return }
        if bridge.state.visualizer != visualizerOn {
            visualizerOn = bridge.state.visualizer
            listen(visualizerOn)
        }
        if bridge.state.visualizer {
            let levels = (0..<4).map {
                Double(bridge.state.value(Address(Catalog.infoChannel, .cc, Catalog.Info.meter + UInt8($0))) ?? 0) / 127
            }
            screenWorker.showVisualizer(levels: levels, skips: bridge.state.visualizerSkips)
            lastPages = []
            return
        }
        screenWorker.hideVisualizer()
        let playing = (0..<4).contains {
            bridge.state.isOn(Address(Catalog.infoChannel, .cc, Catalog.Info.playing + UInt8($0)))
        }
        if idle.update(now: now, playing: playing) {
            screenWorker.showScreensaver()
            lastPages = []
            return
        }
        screenWorker.hideScreensaver()
        let pages = Side.allCases.map { Page(bridge.state, $0) }
        if pages != lastPages {
            lastPages = pages
            screenWorker.show(pages)
        }
    }

    /// Listens to system audio while the visualizer is on; without it (older
    /// macOS, no permission) the visualizer follows djay's deck levels.
    private func listen(_ on: Bool) {
        guard #available(macOS 14.2, *) else { return }
        if on {
            let audio = systemAudio as? SystemAudio ?? SystemAudio()
            systemAudio = audio
            do {
                try audio.start()
                screenWorker.setAudio(audio.analyzer)
            } catch {
                screenWorker.setAudio(nil)
            }
        } else {
            (systemAudio as? SystemAudio)?.stop()
            screenWorker.setAudio(nil)
        }
    }

    /// Writes the Djay mapping and opens it in Djay, which imports it.
    func installMapping() {
        do {
            let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
                .appendingPathComponent("Kontrol S5 Bridge", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let file = dir.appendingPathComponent("\(DjayMapping.portName).djayMidiMapping")
            try DjayMapping.data().write(to: file)
            if let djay = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.algoriddim.djay-iphone-free") {
                NSWorkspace.shared.open([file], withApplicationAt: djay, configuration: NSWorkspace.OpenConfiguration())
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            }
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }
}
