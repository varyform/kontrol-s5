import AppKit
import S5Kit
import SwiftUI

struct MappingView: View {
    @Bindable var model: EditorModel
    @State private var monitor: Any?

    var body: some View {
        GeometryReader { geo in
            // As big as fits (up to 1.5×), centred, with room for the key below.
            let scale = min(1.5, (geo.size.width - 32) / S5Parts.size.width, (geo.size.height - 56) / S5Parts.size.height)
            S5Board(model: model, scale: max(0.3, scale))
                .frame(width: geo.size.width, height: geo.size.height - 24)
        }
        .overlay(alignment: .bottom) { key.padding(.bottom, 8) }
        .frame(minWidth: 760, minHeight: 540)
        .background(Color(white: 0.06).ignoresSafeArea())
        .onAppear {
            // Holding Shift on the Mac's keyboard shows the Shift layer, as on the S5.
            monitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
                model.keyShift = event.modifierFlags.contains(.shift)
                return event
            }
        }
        .onDisappear {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            model.selected = nil
        }
        .onChange(of: model.engine.live.padMode) { _, modes in model.padMode = modes }
        .onChange(of: model.engine.live.layer) { _, layer in model.layer = layer }
        .onChange(of: model.engine.live.pressed) { old, new in learn(new.subtracting(old)) }
    }

    /// While learning, the control just touched on the S5 opens its editor.
    /// Shift doesn't: it's held to reach the Shift layer.
    private func learn(_ touched: Set<String>) {
        guard model.learning else { return }
        for name in touched.sorted() where name != "shift" {
            guard let part = S5Parts.part(name) else { continue }
            model.selectedInput = part.names.firstIndex(of: name) ?? 0
            model.selected = part.id
            return
        }
    }

    /// What the legends' colours mean; it goes when the window is too narrow for it.
    private var key: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                swatch(Color.white.opacity(0.85), "djay action")
                swatch(.yellow, "changed")
                swatch(Color.white.opacity(0.4), "same as without Shift")
                Text("Italic: built into the bridge").italic().foregroundStyle(.secondary)
            }
            .font(.caption)
            .fixedSize()
            Color.clear.frame(width: 0, height: 0)
        }
    }

    private func swatch(_ colour: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(colour).frame(width: 7, height: 7)
            Text(text).foregroundStyle(.secondary)
        }
    }
}

/// The mapping editor's buttons, in the window's toolbar while it shows.
struct MappingToolbar: ToolbarContent {
    @Bindable var model: EditorModel

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Toggle(isOn: $model.latchedShift) {
                Label("Shift", systemImage: "shift")
            }
            .toggleStyle(.button)
            .help("Show what each control does with Shift. Holding Shift on the keyboard or the S5 does the same.")
        }
        ToolbarItem(placement: .navigation) {
            Toggle(isOn: $model.learning) {
                Label("Learn", systemImage: "hand.point.up.left")
            }
            .toggleStyle(.button)
            .help("Touch a control on the S5 to edit it.")
        }
        ToolbarItemGroup(placement: .primaryAction) {
            ControlGroup {
                Button { model.undoManager?.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .help(undoHelp(model.undoManager?.undoMenuItemTitle, can: model.undoManager?.canUndo))
                    .disabled(model.undoManager?.canUndo != true)
                    .keyboardShortcut("z")
                Button { model.undoManager?.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                    .help(undoHelp(model.undoManager?.redoMenuItemTitle, can: model.undoManager?.canRedo))
                    .disabled(model.undoManager?.canRedo != true)
                    .keyboardShortcut("z", modifiers: [.command, .shift])
            }
            .id(model.history)
            PresetMenu(model: model)
            Button {
                model.engine.installMapping()
            } label: {
                Label(model.engine.mappingInstalled ? "Sent to djay" : "Install in djay",
                      systemImage: model.engine.mappingInstalled ? "checkmark.circle" : "square.and.arrow.down")
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.borderedProminent)
            .tint(model.engine.mappingInstalled ? .gray : .accentColor)
            .help("djay uses changes once you install the mapping again and select it in djay’s MIDI settings.")
        }
    }

    private func undoHelp(_ title: String?, can: Bool?) -> String {
        can == true ? title ?? "" : "Nothing to undo or redo"
    }
}
