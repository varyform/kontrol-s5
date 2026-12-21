import AppKit
import S5Kit
import SwiftUI

/// Along the window's foot: the S5, its screens, the MIDI port, djay (and
/// whether it sends track info) and whether djay has the mapping.
struct StatusBar: View {
    let engine: Engine
    /// Shows the mapping editor.
    let editMapping: () -> Void

    var body: some View {
        HStack(spacing: 18) {
            Item(icon: Image(systemName: "cable.connector"), state: engine.s5Connected ? .good : .waiting,
                 text: engine.s5Connected ? "S5 connected" : "S5 not connected",
                 help: engine.controller)
            Item(icon: Image(systemName: "display.2"), state: screens,
                 text: screens == .bad ? "Screens off" : "Screens \(engine.screens)",
                 help: screens == .bad ? "Screens: \(engine.screens)"
                     : "How the screens are drawn: through NI's service, or straight over USB.")
            Item(icon: Image(systemName: "pianokeys"), state: midiOK ? .good : .bad,
                 text: "MIDI \(engine.midiStatus)",
                 help: "The virtual MIDI port djay talks to.")
            djay
            Spacer(minLength: 0)
            mapping
        }
        .font(.callout)
        .lineLimit(1)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var screens: Item.State {
        engine.screens.hasPrefix("on") ? .good : engine.screens == "waiting" ? .waiting : .bad
    }

    private var midiOK: Bool { engine.midiStatus.hasPrefix("“") }

    @ViewBuilder private var djay: some View {
        if let url = Engine.djayURL {
            Item(icon: Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable(),
                 state: engine.djayRunning ? .good : .waiting,
                 text: !engine.djayRunning ? "djay not running"
                     : engine.trackInfo && engine.feedConnected ? "djay sending track info" : "djay running",
                 help: engine.trackInfo
                     ? "\(url.path)\nTrack info, waveforms and the library come from djay's SYSTEM ONE feed."
                     : url.path)
            if !engine.djayRunning {
                Button("Open") { NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
                    .buttonStyle(.link)
            }
        } else {
            Item(icon: Image(systemName: "music.note"), state: .bad, text: "djay Pro not installed",
                 help: "The bridge works with djay Pro from the App Store.")
        }
    }

    @ViewBuilder private var mapping: some View {
        if engine.mappingInstalled {
            Item(icon: Image(systemName: "checkmark.seal"), state: .good, text: "Mapping sent to djay",
                 help: "No changes since you last installed it. Which mapping djay uses is set in djay’s MIDI settings.")
        } else {
            Item(icon: Image(systemName: "exclamationmark.triangle"), state: .waiting, text: "Mapping changed",
                 help: "djay uses the changes once you install the mapping again and select it in djay’s MIDI settings.")
                .onTapGesture(perform: editMapping)
            Button("Install in djay") { engine.installMapping() }
                .controlSize(.small)
        }
    }
}

private struct Item: View {
    enum State { case good, waiting, bad }

    let icon: Image
    let state: State
    let text: String
    let help: String

    var body: some View {
        HStack(spacing: 6) {
            icon
                .frame(width: 16, height: 16)
                .foregroundStyle(.secondary)
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .fill(colour)
                        .frame(width: 7, height: 7)
                        .overlay(Circle().strokeBorder(.background, lineWidth: 1))
                        .offset(x: 3, y: 2)
                }
            Text(text)
                .foregroundStyle(state == .good ? .primary : .secondary)
        }
        .help(help)
    }

    private var colour: Color {
        switch state {
        case .good: .green
        case .waiting: .orange
        case .bad: .red
        }
    }
}
