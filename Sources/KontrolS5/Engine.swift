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
    /// `-pictures YES`, for the README's pictures: every setting at its
    /// default and the mapping untouched, none of the user's read or saved,
    /// no S5 or MIDI, and every status as when everything works.
    static let pictures = UserDefaults.standard.bool(forKey: "pictures")

    private(set) var controller = "Looking for the S5…" { didSet { log.notice("controller: \(self.controller, privacy: .public)") } }
    private(set) var s5Connected = false
    private(set) var djayRunning = Engine.isDjayRunning()
    /// What each screen shows of its deck, for the window's live previews; empty without the S5.
    private(set) var livePages: [Page] = []
    private(set) var screens = "waiting" { didSet { log.notice("screens: \(self.screens, privacy: .public)") } }
    /// The screens' theme, remembered between launches.
    var theme = Theme.named(pictures ? nil : UserDefaults.standard.string(forKey: "screenTheme")) {
        didSet {
            UserDefaults.standard.set(theme.id, forKey: "screenTheme")
            screenWorker.setTheme(theme)
        }
    }
    /// LED and screen brightness, a step of `Engine.brightnessLevels`, remembered between launches.
    static let brightnessLevels = [1.0, 0.6, 0.3, 0.1]
    var brightness = pictures ? 0 : min(UserDefaults.standard.integer(forKey: "brightness"), Engine.brightnessLevels.count - 1) {
        didSet {
            UserDefaults.standard.set(brightness, forKey: "brightness")
            screenWorker.setBrightness(Self.brightnessLevels[brightness])
            sentLEDs = [:]
        }
    }
    /// Track info, waveforms and the library from djay's SYSTEM ONE feed; on
    /// unless turned off, remembered between launches.
    var trackInfo = pictures || UserDefaults.standard.object(forKey: "trackInfo") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(trackInfo, forKey: "trackInfo")
            if trackInfo { startSystemOne() } else { stopSystemOne() }
        }
    }
    /// Whether djay is sending its feed, and when it last did (system uptime).
    var feedConnected = pictures
    @ObservationIgnored var feedHeard = 0.0
    private(set) var midiStatus = "starting" { didSet { log.notice("MIDI: \(self.midiStatus, privacy: .public)") } }
    var screenOptions = pictures ? ScreenOptions() : ScreenOptions.load() {
        didSet {
            guard screenOptions != oldValue else { return }
            screenOptions.save()
            screenWorker.setOptions(screenOptions)
            idle.after = screenOptions.idleSeconds
        }
    }
    /// The user's changes to the Djay mapping, saved as they're made.
    var mapping = pictures ? Mapping() : Engine.loadMapping() {
        didSet {
            guard mapping != oldValue else { return }
            saveMapping()
            // Changes go straight into the preset in use; Default stays as it is.
            if let preset {
                presets[preset] = mapping
                savePresets()
            }
            UserDefaults.standard.set(false, forKey: "mappingInstalled")
            mappingInstalled = false
        }
    }
    /// Saved mappings by name, and the one in use (nil: Default, with any unsaved changes).
    var presets = pictures ? [:] : Engine.loadPresets()
    var preset = pictures ? nil : Engine.savedPresetName() {
        didSet { UserDefaults.standard.set(preset, forKey: "mappingPreset") }
    }
    /// Whether Djay has the mapping as it is now.
    private(set) var mappingInstalled = pictures || UserDefaults.standard.object(forKey: "mappingInstalled") as? Bool ?? true
    /// What the S5 is doing, for the mapping editor.
    private(set) var live = LiveS5()

    @ObservationIgnored private let hid = HIDController()
    @ObservationIgnored private var midi: VirtualMIDI?
    /// djay's SYSTEM ONE feed and what it says of the decks.
    @ObservationIgnored var systemOne: SystemOnePort?
    @ObservationIgnored var feed = DeckFeed()
    @ObservationIgnored var browseTimer = BrowseTimer()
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
    /// Mystify on the screens once nothing has played and the S5 sat untouched for a minute.
    @ObservationIgnored private var idle = Idle(after: ScreenOptions.load().idleSeconds)
    /// When each knob or encoder last moved, and its last 7-bit value (so jitter doesn't light it).
    @ObservationIgnored private var moved: [String: Double] = [:]
    @ObservationIgnored private var lastValue: [String: UInt8] = [:]
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    func start() {
        if Self.pictures {
            controller = "S5 connected"
            s5Connected = true
            screens = "on (USB)"
            midiStatus = "“\(DjayMapping.portName)”"
            djayRunning = true
            return
        }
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

        startSystemOne()
        screenWorker.setTheme(theme)
        screenWorker.setOptions(screenOptions)
        screenWorker.setBrightness(Self.brightnessLevels[brightness])
        screenWorker.onStatus = { [weak self] status in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.screens = status } }
        }
        hid.onConnect = { [weak self] connected in self?.connected(connected) }
        hid.onReport = { [weak self] report in self?.received(report) }
        hid.start()

        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.djayRunning = Engine.isDjayRunning() }
            }
        }

        let timer = Timer(timeInterval: 0.015, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Dark LEDs and blank screens, so the S5 doesn't look alive after quitting.
    func stop() {
        guard !Self.pictures else { return }
        timer?.invalidate()
        listen(false)
        for (id, bytes) in LEDFrame().reports { hid.send(report: id, bytes) }
        screenWorker.blank()
    }

    private func connected(_ yes: Bool) {
        controller = yes ? "S5 connected" : "S5 not connected"
        s5Connected = yes
        if !yes { livePages = [] }
        decoder = InputDecoder()
        lastValue = [:]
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
        follow(events, bridge.state)
    }

    private func follow(_ events: [ControlEvent], _ state: BridgeState) {
        var next = live
        for event in events {
            switch event {
            case let .button(name, pressed):
                if pressed { next.pressed.insert(name) } else { next.pressed.remove(name) }
            case let .encoder(name, _):
                moved[name] = now
                next.pressed.insert(name)
            case let .value(name, v):
                // The first value of each (the S5 reports every position at start) isn't a touch.
                guard let old = lastValue.updateValue(to7(v), forKey: name), old != to7(v) else { continue }
                moved[name] = now
                next.pressed.insert(name)
            case .touch: break
            }
        }
        next.shift = state.shift
        next.padMode = state.padMode
        next.layer = state.layer
        if next != live { live = next }
    }

    /// Lets go of knobs a moment after they stop turning.
    private func settleMoved() {
        guard !moved.isEmpty else { return }
        let stale = moved.filter { now - $0.value > 0.25 }.keys
        guard !stale.isEmpty else { return }
        for name in stale { moved[name] = nil }
        live.pressed.subtract(stale)
    }

    private func tick() {
        settleMoved()
        checkFeed()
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
        var pages = Side.allCases.map { side in
            var page = Page(bridge.state, side)
            page.show(feed.track(page.deck, at: ProcessInfo.processInfo.systemUptime))
            if browsing(side, bridge.state) { page.browser = feed.browser(size: PageRenderer.browserRows) }
            return page
        }
        // The browser marks the other side's track and the keys that mix with it.
        for i in pages.indices where pages[i].browser != nil {
            let other = pages[1 - i]
            pages[i].browser?.other = Browser.Other(deck: other.deck, title: other.track?.title, artist: other.track?.artist,
                                                    key: other.key)
        }
        if pages != livePages { livePages = pages }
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
            bridge.state.isOn(Address(Catalog.deckChannel($0 + 1), .note, Catalog.Note.play))
        }
        if idle.update(now: now, playing: playing) {
            screenWorker.showScreensaver()
            lastPages = []
            return
        }
        screenWorker.hideScreensaver()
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
            let file = try Self.supportFolder().appendingPathComponent("\(DjayMapping.portName).djayMidiMapping")
            try DjayMapping.data(mapping).write(to: file)
            if let djay = Self.djayURL {
                NSWorkspace.shared.open([file], withApplicationAt: djay, configuration: NSWorkspace.OpenConfiguration())
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            }
            UserDefaults.standard.set(true, forKey: "mappingInstalled")
            mappingInstalled = true
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }
}
