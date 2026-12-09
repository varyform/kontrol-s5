import AppKit
import S5Kit
import SwiftUI

/// The app's window: themes, the visualizer and screensaver, and the
/// mapping editor, over a bar showing what's connected.
@MainActor
enum AppWindow {
    static let id = "main"

    enum Tab: String, CaseIterable {
        case themes, visuals, mapping

        var title: String {
            switch self {
            case .themes: "Themes"
            case .visuals: "Visualizer"
            case .mapping: "Mapping"
            }
        }

        var icon: String {
            switch self {
            case .themes: "paintpalette"
            case .visuals: "waveform"
            case .mapping: "slider.horizontal.3"
            }
        }
    }

    static let state = WindowState()
    private static var open: OpenWindowAction?

    /// Keeps SwiftUI's way of opening the window, for the menu and for opening the app again.
    static func remember(_ action: OpenWindowAction) {
        if open == nil { open = action }
    }

    static func show(tab: Tab? = nil) {
        if let tab { state.tab = tab }
        NSApp.activate()
        open?(id: id)
    }
}

/// The window's tab, remembered between launches.
@MainActor
@Observable
final class WindowState {
    var tab = AppWindow.Tab(rawValue: UserDefaults.standard.string(forKey: "windowTab") ?? "") ?? .themes {
        didSet { UserDefaults.standard.set(tab.rawValue, forKey: "windowTab") }
    }
    /// The mapping editor's state, kept while the window is closed.
    @ObservationIgnored private var editor: EditorModel?

    func editor(_ engine: Engine) -> EditorModel {
        if let editor { return editor }
        let model = EditorModel(engine: engine)
        editor = model
        return model
    }
}

struct AppView: View {
    let engine: Engine
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow
    private var state: WindowState { AppWindow.state }

    var body: some View {
        let editor = state.editor(engine)
        VStack(spacing: 0) {
            Group {
                switch state.tab {
                case .themes: ThemesTab(engine: engine)
                case .visuals: VisualsTab(engine: engine)
                case .mapping: MappingView(model: editor)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            StatusBar(engine: engine) { state.tab = .mapping }
        }
        .frame(minWidth: 760, minHeight: 600)
        .navigationTitle("Kontrol S5 Bridge")
        .toolbar {
            ToolbarItem(placement: .principal) { TabPicker(state: state) }
            if state.tab == .mapping { MappingToolbar(model: editor) }
            if state.tab == .themes {
                ToolbarItem(placement: .primaryAction) { BrightnessPicker(engine: engine) }
            }
        }
        .onAppear {
            AppWindow.remember(openWindow)
            editor.undoManager = undoManager
        }
        .onChange(of: undoManager) { _, manager in editor.undoManager = manager }
    }
}

/// The tabs, as the toolbar's segmented control: macOS's own, so it gets the
/// system's glass, and its lens when dragged between tabs. AppKit's, since
/// SwiftUI's picker shows a segment's text or its icon, not both.
private struct TabPicker: NSViewRepresentable {
    @Bindable var state: WindowState

    func makeNSView(context: Context) -> NSSegmentedControl {
        let tabs = AppWindow.Tab.allCases
        let control = NSSegmentedControl(labels: tabs.map(\.title), trackingMode: .selectOne,
                                         target: context.coordinator, action: #selector(Coordinator.changed(_:)))
        for (i, tab) in tabs.enumerated() {
            control.setImage(NSImage(systemSymbolName: tab.icon, accessibilityDescription: nil), forSegment: i)
            control.setImageScaling(.scaleProportionallyDown, forSegment: i)
        }
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.state = state
        control.selectedSegment = AppWindow.Tab.allCases.firstIndex(of: state.tab) ?? 0
    }

    func makeCoordinator() -> Coordinator { Coordinator(state: state) }

    @MainActor
    final class Coordinator: NSObject {
        var state: WindowState

        init(state: WindowState) { self.state = state }

        @objc func changed(_ control: NSSegmentedControl) {
            state.tab = AppWindow.Tab.allCases[control.selectedSegment]
        }
    }
}

/// View ▸ Themes, Visualizer, Mapping: ⌘1 to ⌘3.
struct TabCommands: Commands {
    var body: some Commands {
        CommandGroup(before: .toolbar) {
            ForEach(Array(AppWindow.Tab.allCases.enumerated()), id: \.element) { index, tab in
                Button(tab.title) { AppWindow.state.tab = tab }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
            }
            Divider()
        }
    }
}
