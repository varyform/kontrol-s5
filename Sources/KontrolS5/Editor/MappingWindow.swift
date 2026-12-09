import AppKit
import S5Kit
import SwiftUI

/// The mapping editor's window, opened from the menu.
@MainActor
enum MappingWindow {
    private static var window: NSWindow?

    static func show(_ engine: Engine) {
        if window == nil {
            let model = EditorModel(engine: engine)
            let host = NSHostingController(rootView: MappingView(model: model))
            host.sizingOptions = [.minSize]
            let w = NSWindow(contentViewController: host)
            w.title = "S5 Mapping"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            w.setContentSize(NSSize(width: S5Parts.size.width + 32, height: S5Parts.size.height + 32 + 46))
            w.isReleasedWhenClosed = false
            w.center()
            w.setFrameAutosaveName("S5 Mapping")
            model.undoManager = w.undoManager
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// The drawn S5 as a PNG at twice its size, for the README.
    static func writePicture(to url: URL, shift: Bool) {
        let model = EditorModel(engine: Engine())
        model.latchedShift = shift
        let renderer = ImageRenderer(content: S5Board(model: model).padding(16).background(Color(white: 0.06)))
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
    }
}

struct MappingView: View {
    @Bindable var model: EditorModel
    @State private var monitor: Any?

    var body: some View {
        VStack(spacing: 0) {
            bar
            GeometryReader { geo in
                // As big as fits (up to 1.5×), centred.
                let scale = min(1.5, (geo.size.width - 32) / S5Parts.size.width, (geo.size.height - 32) / S5Parts.size.height)
                S5Board(model: model, scale: max(0.3, scale))
                    .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .frame(minWidth: 760, minHeight: 540)
        .background(Color(white: 0.06))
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
    }

    private var bar: some View {
        HStack(spacing: 14) {
            Toggle(isOn: $model.latchedShift) {
                Label("Shift", systemImage: "shift")
            }
            .toggleStyle(.button)
            .help("Show what each control does with Shift. Holding Shift on the keyboard or the S5 does the same.")
            // The key goes when the window is too narrow for it.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    key(Color.white.opacity(0.85), "djay action")
                    key(.yellow, "changed")
                    key(Color.white.opacity(0.4), "same as without Shift")
                    Text("Italic: built into the bridge").italic().foregroundStyle(.secondary)
                }
                .font(.caption)
                .fixedSize()
                Color.clear.frame(width: 0, height: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
            .fixedSize()
            .id(model.history)
            PresetMenu(model: model)
            Button {
                model.engine.installMapping()
            } label: {
                Label(model.engine.mappingInstalled ? "Installed in djay" : "Install in djay",
                      systemImage: model.engine.mappingInstalled ? "checkmark.circle" : "square.and.arrow.down")
            }
            .buttonStyle(.borderedProminent)
            .tint(model.engine.mappingInstalled ? .gray : .accentColor)
            .help("djay uses changes once it imports the mapping again.")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func undoHelp(_ title: String?, can: Bool?) -> String {
        can == true ? title ?? "" : "Nothing to undo or redo"
    }

    private func key(_ colour: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(colour).frame(width: 7, height: 7)
            Text(text).foregroundStyle(.secondary)
        }
    }
}
