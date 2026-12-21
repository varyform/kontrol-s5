import Foundation
import Testing
@testable import S5Kit

@Suite struct MappingTests {
    /// Where the bridge sends a press of `name`, with Shift and pad mode set up first.
    func sent(_ name: String, shift: Bool, mode: PadMode) -> Address? {
        let midi = Recorder()
        let b = Bridge(midi: midi)
        b.state.padMode = [mode, mode]
        // The right Shift first, so the shared TEMPO push stays on the left deck.
        if shift { b.handle(.button("right_shift", pressed: true)); b.handle(.button("left_shift", pressed: true)) }
        b.handle(.button(name, pressed: true))
        return midi.sent.first?.address
    }

    @Test func controlTableMatchesTheBridge() {
        let buttons = S5Layout.bits.filter { $0.kind == .button }.map(\.name)
        for name in buttons where name != "mixer_aux" {
            for shift in [false, true] {
                for mode in [PadMode.hotcue, .sections, .loop, .stems, .sampler] {
                    guard let binding = S5Controls.binding(name, shift: shift, padMode: mode) else {
                        Issue.record("\(name) has no binding")
                        continue
                    }
                    // Deck 1 or 2 (the S5 starts on A/B); mixer columns use their own deck.
                    let deck = name.hasPrefix("right_") || name.hasSuffix("_b") || name.contains("_b_") ? 2
                        : name.hasSuffix("_c") || name.contains("_c_") ? 3 : name.hasSuffix("_d") || name.contains("_d_") ? 4 : 1
                    let address = sent(name, shift: shift, mode: mode)
                    switch binding {
                    case let .slot(slot, step):
                        let a = slot.address(deck: deck)
                        #expect(address == (step == 0 ? a : Address(a.channel, .cc, a.number)), "\(name) shift \(shift) \(mode)")
                    case .fixed, .hardware:
                        // The bridge's own functions (FILTER ON, SNAP) may send, but never to an unassigned address.
                        #expect(address?.channel != Catalog.genericChannel, "\(name)")
                    }
                }
            }
        }
    }

    @Test func shiftTwinsRepeatThePlainAction() {
        let entries = Catalog.entries(Mapping())
        let keys = Dictionary(uniqueKeysWithValues: entries.map { ($0.address, $0.key) })
        #expect(Set(entries.map(\.address)).count == entries.count)
        #expect(keys[Address(Catalog.shiftChannel(3), .note, Catalog.Note.back)] == "musicLibrary.libraryBack")
        #expect(keys[Address(Catalog.shiftChannel(2), .note, Catalog.Note.hotcue)] == "turntable2.clearCuePoint1")
        #expect(keys[Address(Catalog.shiftChannel(2), .note, Catalog.Note.autoLoop)] == "turntable2.autoLoop025BeatInterval")
        #expect(Mapping().inherits(Slot(.shift, .note, Catalog.Note.view), deck: 1))
        #expect(!Mapping().inherits(Slot(.shift, .note, Catalog.Note.play), deck: 1))
    }

    @Test func rebindingFollowsEachDeck() {
        var m = Mapping()
        m.actions[Slot(.deck, .note, Catalog.Note.play).id] = "turntable.reverse"
        m.actions[Slot(.shift, .note, Catalog.Note.play).id] = ""
        m.actions[Slot(.mixer, .cc, Catalog.Mixer.crossfader).id] = "mixer.crossfadeFXRotary"
        m.actions[Slot(.mixer, .cc, Catalog.Mixer.gain + 2).id] = "turntable.pan"
        let keys = Dictionary(uniqueKeysWithValues: Catalog.entries(m).map { ($0.address, $0.key) })
        #expect(keys[Address(2, .note, Catalog.Note.play)] == "turntable3.reverse")
        #expect(keys[Address(Catalog.shiftChannel(1), .note, Catalog.Note.play)] == nil)
        #expect(keys[Address(Catalog.mixerChannel, .cc, Catalog.Mixer.crossfader)] == "mixer.crossfadeFXRotary")
        #expect(keys[Address(Catalog.mixerChannel, .cc, Catalog.Mixer.gain + 2)] == "turntable3.pan")
        // An unbound Shift twin follows its rebound plain action.
        m.actions[Slot(.deck, .note, Catalog.Note.back).id] = "musicLibrary.librarySelect"
        #expect(m.keyPath(Slot(.shift, .note, Catalog.Note.back), deck: 4).key == "musicLibrary.librarySelect")
    }

    @Test func shiftSamplerPadsAreInstantFX() {
        let midi = Recorder()
        let b = Bridge(midi: midi)
        b.handle(.button("left_remix", pressed: true))
        b.handle(.button("left_shift", pressed: true))
        b.handle(.button("left_pad_2", pressed: true))
        let a = Address(Catalog.shiftChannel(1), .note, Catalog.Note.sampler + 1)
        #expect(midi.sent.last?.address == a)
        #expect(Catalog.entries(Mapping()).first { $0.address == a }?.key == "turntable1.instantFx2")
        // djay echoes on/off on the same address.
        b.feedback(MIDIMessage(a, 127))
        let page = Page(b.state, .left)
        #expect(page.instantFX && page.pads[1].label == "FX 2" && page.pads[1].on)
        #expect(PageRenderer.modeName(page) == "FX PADS")
        // djay's HOLD switch, echoed on the deck channel.
        b.feedback(MIDIMessage(Address(0, .note, Catalog.Note.instantFxHold), 127))
        #expect(PageRenderer.modeName(Page(b.state, .left)) == "FX PADS · HOLD")
        let o = S5Layout.padLED(1)
        #expect(Array(LEDRenderer.render(b.state).decks[0][o..<o + 3]) == [127, 127, 127])
        b.handle(.button("left_shift", pressed: false))
        #expect(!Page(b.state, .left).instantFX)
    }

    @Test func shiftStemPadsPreTrigger() {
        let keys = Dictionary(uniqueKeysWithValues: Catalog.entries(Mapping()).map { ($0.address, $0.key) })
        #expect(sent("left_pad_1", shift: true, mode: .stems).flatMap { keys[$0] } == "turntable1.unmixerFourTrackChannel1ScheduleActive")
        #expect(sent("right_pad_8", shift: true, mode: .stems).flatMap { keys[$0] } == "turntable2.unmixerFourTrackChannel4ScheduleSolo")
        #expect(sent("left_pad_1", shift: false, mode: .stems).flatMap { keys[$0] } == "turntable1.unmixerFourTrackChannel1Muted")
    }

    @Test func actionsDropTheDeckNumber() {
        #expect(Mapping.action("turntable12.playPause") == "turntable.playPause")
        #expect(Mapping.action("sampler.turntable1.player1.volume") == "sampler.turntable1.player1.volume")
        #expect(Mapping.resolve("turntable.gain", deck: nil) == nil)
        #expect(DjayActions.humanized("turntable.autoLoopOnOff") == "Auto Loop On Off")
    }

    @Test func mappingRoundTripsAsJSON() throws {
        let m = Mapping(actions: ["deck.note.0": "turntable.reverse"])
        #expect(try JSONDecoder().decode(Mapping.self, from: JSONEncoder().encode(m)) == m)
    }
}
