import Foundation
import Testing
@testable import S5Kit

@Suite struct LayoutTests {
    @Test func inputNamesAndBitsAreUnique() {
        let names = S5Layout.inputNames
        #expect(Set(names).count == names.count)
        let bits = S5Layout.bits.map { "\($0.byte):\($0.mask)" }
        #expect(Set(bits).count == bits.count)
    }

    @Test func ledOffsetsFitTheirReports() {
        #expect(S5Layout.deckLEDs.values.allSatisfy { $0 < S5Layout.deckLEDLength })
        #expect(S5Layout.touchstripRedLED + S5Layout.touchstripLEDCount == S5Layout.deckLEDLength)
        #expect(S5Layout.meterLEDs.values.allSatisfy { $0 + S5Layout.meterLEDCount <= S5Layout.mixerLEDLength })
    }
}

@Suite struct DecoderTests {
    func controls(_ set: [(Int, UInt8)] = []) -> [UInt8] {
        var r = [UInt8](repeating: 0, count: S5Layout.controlsReportLength)
        r[0] = 1
        for (byte, value) in set { r[byte] |= value }
        return r
    }

    @Test func buttonsPressAndRelease() {
        var d = InputDecoder()
        #expect(d.decode(controls()) == [])
        // Serveny byte 8 bit 2 = left play; +1 for the report ID.
        #expect(d.decode(controls([(9, 0x04)])) == [.button("left_play", pressed: true)])
        #expect(d.decode(controls()) == [.button("left_play", pressed: false)])
    }

    @Test func encodersWrapBothWays() {
        var d = InputDecoder()
        _ = d.decode(controls([(1, 0x0F)]))
        #expect(d.decode(controls([(1, 0x00)])) == [.encoder("left_browse", delta: 1)])
        #expect(d.decode(controls([(1, 0x0E)])) == [.encoder("left_browse", delta: -2)])
    }

    @Test func firstAnalogReportSendsEveryPosition() {
        var d = InputDecoder()
        var r = [UInt8](repeating: 0, count: S5Layout.analogReportLength)
        r[0] = 2
        (r[9], r[10]) = (0xFF, 0x0F)  // crossfader at 4095
        let first = d.decode(r)
        #expect(first.count == S5Layout.analog.count)
        #expect(first.contains(.value("crossfader", 1.0)))
        #expect(d.decode(r) == [])
    }
}

final class Recorder: MIDISink {
    var sent: [MIDIMessage] = []
    func send(_ message: MIDIMessage) { sent.append(message) }
}

@Suite struct BridgeTests {
    @Test func topLeftScreenButtonsSetThemeAndBrightness() {
        let midi = Recorder()
        let b = Bridge(midi: midi)
        b.handle(.button("left_settings", pressed: true))
        b.handle(.button("left_settings", pressed: false))
        for pressed in [true, false] { b.handle(.button("left_settings", pressed: pressed)) }
        #expect(b.state.themeSteps == 2)
        b.handle(.button("left_shift", pressed: true))
        for pressed in [true, false] { b.handle(.button("left_settings", pressed: pressed)) }
        #expect(b.state.themeSteps == 1)
        // The right deck's one sets the brightness instead.
        b.handle(.button("right_settings", pressed: true))
        b.handle(.button("right_settings", pressed: false))
        b.handle(.button("right_shift", pressed: true))
        b.handle(.button("right_settings", pressed: true))
        b.handle(.button("right_settings", pressed: true))
        #expect(b.state.themeSteps == 1 && b.state.brightnessSteps == -1)
        #expect(midi.sent.isEmpty, "theme and brightness stay in the bridge")
    }

    @Test func dimmingScalesLEDsAndPixels() {
        var f = LEDFrame()
        f.decks[0][0] = 127
        f.mixer[1] = 24
        let d = f.scaled(by: 0.5)
        #expect(d.decks[0][0] == 64 && d.mixer[1] == 12)
        #expect(f.scaled(by: 1) == f)
        let px = Pixels.filled(RGB(200, 100, 0)).dimmed(by: 0.5)
        #expect(Array(px.rgba[0..<4]) == [100, 50, 0, 255])
    }

    @Test func auxButtonTogglesTheVisualizer() {
        let midi = Recorder()
        let b = Bridge(midi: midi)
        // What the S5 sends for one press from AUX off: the button, then on
        // release its own AUX state flips on.
        b.handle(.button("mixer_aux_toggle", pressed: true))
        b.handle(.button("mixer_aux_toggle", pressed: false))
        b.handle(.button("mixer_aux", pressed: true))
        #expect(b.state.visualizer)
        #expect(midi.sent.isEmpty, "AUX stays in the bridge")
        b.handle(.button("right_shift", pressed: true))
        b.handle(.button("mixer_aux_toggle", pressed: true))
        b.handle(.button("mixer_aux_toggle", pressed: false))
        b.handle(.button("mixer_aux", pressed: false))
        #expect(b.state.visualizer && b.state.visualizerSkips == 1)
        b.handle(.button("right_shift", pressed: false))
        b.handle(.button("mixer_aux_toggle", pressed: true))
        b.handle(.button("mixer_aux_toggle", pressed: false))
        b.handle(.button("mixer_aux", pressed: true))
        #expect(!b.state.visualizer)
        #expect(LEDRenderer.render(b.state).mixer[S5Layout.mixerLEDs["aux"]!] == LEDRenderer.dim)
    }

    @Test func shiftedReleaseGoesWherePressWent() {
        let midi = Recorder()
        let b = Bridge(midi: midi)
        b.handle(.button("left_play", pressed: true))
        b.handle(.button("left_shift", pressed: true))
        b.handle(.button("left_play", pressed: false))
        #expect(midi.sent.map(\.bytes) == [[0x90, 0, 127], [0x80, 0, 0]])
    }

    @Test func sectionPadsAndQueuedJumps() {
        let midi = Recorder()
        let b = Bridge(midi: midi)
        b.handle(.button("right_perf_mode_1", pressed: true))
        b.handle(.button("right_pad_3", pressed: true))
        b.handle(.button("right_shift", pressed: true))
        b.handle(.button("right_pad_4", pressed: true))
        // Deck B: channel 1; with Shift channel 9.
        #expect(midi.sent.map(\.bytes) == [[0x91, 74, 127], [0x99, 75, 127]])
    }

    @Test func faderRepeatsAreDropped() {
        let midi = Recorder()
        let b = Bridge(midi: midi)
        b.handle(.value("mixer_fader_c", 0.5))
        b.handle(.value("mixer_fader_c", 0.501))
        #expect(midi.sent.map(\.bytes) == [[0xB4, 18, 64]])
    }

    @Test func filterOffSendsCentre() {
        let midi = Recorder()
        let b = Bridge(midi: midi)
        b.handle(.value("mixer_filter_a", 1.0))
        b.handle(.button("mixer_filter_on_a", pressed: true))
        #expect(midi.sent.map(\.bytes) == [[0xB4, 21, 127], [0xB4, 21, 64]])
    }

    @Test func genericAddressesMatchTheRustBridge() {
        // Sorted by name: index 0 is "crossfader" (unassigned slots use the same order).
        let midi = Recorder()
        let b = Bridge(midi: midi)
        b.handle(.button("left_browse_touch", pressed: true))
        let sorted = S5Layout.inputNames.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        #expect(midi.sent.first?.bytes == [0x9F, UInt8(sorted.firstIndex(of: "left_browse_touch")!), 127])
    }
}

@Suite struct CatalogTests {
    @Test func addressesAreUnique() {
        let controls = Catalog.entries.map(\.address)
        #expect(Set(controls).count == controls.count)
        let outputs = Catalog.outputs.map(\.address)
        #expect(Set(outputs).count == outputs.count)
        #expect(Set(controls).isDisjoint(with: outputs))
    }

    @Test func mappingIsAPropertyList() throws {
        let data = try DjayMapping.data()
        let back = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        #expect(back?["endpointName"] as? String == "Kontrol S5 Bridge")
        #expect((back?["controls"] as? [Any])?.count == Catalog.entries(Mapping()).count)
    }
}

@Suite struct ScreenTests {
    @Test func frameHasHeaderRunsAndEndMarker() {
        let img = ScreenFrame.rgb565(.filled(RGB(255, 0, 0)))
        let f = ScreenFrame.encode(screen: 1, image: img, rows: 0..<272)
        #expect(Array(f[0..<16]) == [0x84, 0, 1, 0x60, 0, 0, 0, 0, 0, 0, 0, 0, 0x01, 0xE0, 0x01, 0x10])
        // One run of every pair: 480*272/2 = 65280 = 0x00FF00.
        #expect(Array(f[16..<24]) == [0x01, 0x00, 0xFF, 0x00, 0xF8, 0x00, 0xF8, 0x00])
        #expect(Array(f.suffix(8)) == [0x03, 0, 0, 0, 0x40, 0, 1, 0])
    }

    @Test func rawPairsBetweenRuns() {
        var img = [UInt8](repeating: 0, count: 480 * 272 * 2)
        img[0] = 0x12  // first pair differs from the rest
        let f = ScreenFrame.encode(screen: 0, image: img, rows: 0..<1)
        #expect(Array(f[16..<20]) == [0x00, 0, 0, 1])
        #expect(Array(f[24..<28]) == [0x01, 0, 0, 239])
    }

    @Test func changedRowsFindsTheBand() {
        let a = ScreenFrame.rgb565(.filled(RGB(0, 0, 0)))
        var b = a
        b[480 * 2 * 10] = 1
        b[480 * 2 * 20 + 5] = 1
        #expect(ScreenFrame.changedRows(a, b) == 10..<21)
        #expect(ScreenFrame.changedRows(a, a) == nil)
        #expect(ScreenFrame.changedRows(nil, a) == 0..<272)
    }

    @Test func keysTakeDjaysColours() {
        #expect(Catalog.keyColor("8A") == Catalog.keyColor("8B"))
        #expect(Catalog.keyColor("12B") == RGB(95, 207, 215))
        #expect(Catalog.keyColor("1A") == RGB(107, 226, 166))
        #expect(Catalog.keyColor("--") == nil && Catalog.keyColor("13A") == nil)
        #expect(Set((1...12).compactMap { Catalog.keyColor("\($0)A").map { "\($0.r),\($0.g),\($0.b)" } }).count == 12)
    }

    @Test func snapTogglesSlipOnBothDecks() {
        let midi = Recorder()
        let b = Bridge(midi: midi)
        // Deck B already slipping: SNAP turns on A only.
        b.feedback(MIDIMessage(Bridge.slipAddress(2), 127))
        b.handle(.button("mixer_snap", pressed: true))
        b.handle(.button("mixer_snap", pressed: false))
        #expect(midi.sent.map(\.bytes) == [[0x90, 4, 127], [0x80, 4, 0]])
        // Both on: SNAP turns both off.
        b.feedback(MIDIMessage(Bridge.slipAddress(1), 127))
        midi.sent = []
        b.handle(.button("mixer_snap", pressed: true))
        #expect(midi.sent.map(\.bytes) == [[0x90, 4, 127], [0x80, 4, 0], [0x91, 4, 127], [0x81, 4, 0]])
    }

    @Test func fxKnobsShowPerDeck() {
        let b = Bridge(midi: Recorder())
        #expect(Page(b.state, .left).fxParameters == [nil, nil, nil] && Page(b.state, .left).fxWetDry == nil)
        b.handle(.value("left_fx_dial_1", 0.5))
        b.handle(.value("left_fx_dial_3", 1.0))
        let a = Page(b.state, .left)
        #expect(a.wetDry == "50%")
        #expect(a.fxParameters == [nil, 1.0, nil])
        // Deck C on the same side keeps its own.
        b.handle(.button("left_deck", pressed: true))
        #expect(Page(b.state, .left).fxParameters == [nil, nil, nil])
        b.handle(.button("left_deck", pressed: true))
        #expect(Page(b.state, .left).fxParameters == [nil, 1.0, nil])
    }

    @Test func playStateFollowsThePlayEcho() {
        var st = BridgeState()
        st.feedback[Address(1, .note, Catalog.Note.play)] = 127
        #expect(!Page(st, .left).playing)
        #expect(Page(st, .right).playing)
        st.feedback[Address(1, .note, Catalog.Note.play)] = 0
        #expect(!Page(st, .right).playing)
    }

    @Test func pageRenders() throws {
        var st = BridgeState()
        st.feedback[Address(0, .note, Catalog.Note.hotcue)] = 1
        st.feedback[Address(0, .cc, Catalog.Info.key)] = 81
        st.feedback[Address(0, .note, Catalog.Note.play)] = 127
        let px = PageRenderer.render(Page(st, .left))
        #expect(px.rgba.count == 480 * 272 * 4)
        // The deck letter box is white for deck A.
        #expect(Array(px.rgba[(4 * 480 + 4) * 4..<(4 * 480 + 4) * 4 + 3]) == [230, 230, 230])
        if let dir = ProcessInfo.processInfo.environment["S5_SCREEN_DUMP"] {
            var ppm = Data("P6 480 272 255\n".utf8)
            for i in stride(from: 0, to: px.rgba.count, by: 4) { ppm.append(contentsOf: px.rgba[i..<i + 3]) }
            try ppm.write(to: URL(fileURLWithPath: dir).appendingPathComponent("swift_page_left.ppm"))
        }
    }
}

@Suite struct NIServiceTests {
    @Test func connectDeviceWireFormat() {
        #expect(NIServiceMessages.connectDevice(productID: 0x1600)
            == [0x00, 0x75, 0x44, 0x03, 0x00, 0x16, 0, 0, 0x32, 0x4D, 0x69, 0x4E, 0x79, 0x6D, 0x72, 0x70, 0, 0, 0, 0])
    }

    @Test func instanceSerialCountsItsNul() {
        let m = NIServiceMessages.connectInstance(productID: 0x1420, serial: "F8D8CDD9")
        #expect(Array(m[16..<20]) == [9, 0, 0, 0])
        #expect(Array(m[20...]) == Array("F8D8CDD9".utf8) + [0])
    }

    @Test func displayHeader() {
        let m = NIServiceMessages.display(1, frame: [0x84, 0, 1, 0x60])
        #expect(Array(m[0..<20]) == [0x44, 0x73, 0x64, 0x03, 1, 0, 0, 0, 0, 0, 0, 0, 0x10, 0x01, 0xE0, 0x01, 4, 0, 0, 0])
    }

    @Test func parsesReplyAndNotifications() {
        let reply = NIServiceMessages.words([NIServiceMessages.yes, 21]) + Array("NIHWS16000019Request\0".utf8)
            + NIServiceMessages.words([26]) + Array("NIHWS16000019Notification\0".utf8)
        #expect(NIServiceMessages.ports(fromReply: reply)
            == .init(request: "NIHWS16000019Request", notification: "NIHWS16000019Notification"))
        #expect(NIServiceMessages.ports(fromReply: [0x64, 0x69, 0x63, 0x65]) == nil)

        let on = NIServiceMessages.words([0x0344_4E2B, 0, 0x1420, 9]) + Array("F8D8CDD9\0".utf8)
        #expect(NIServiceMessages.notification(on) == .device(present: true, serial: "F8D8CDD9"))
        #expect(NIServiceMessages.notification([0x00, 0x4E, 0x43, 0x03, 0x65, 0x75, 0x72, 0x74]) == .control(true))
        #expect(NIServiceMessages.notification([0x00, 0x4E, 0x43, 0x03, 0, 0, 0, 0]) == .control(false))
    }
}
