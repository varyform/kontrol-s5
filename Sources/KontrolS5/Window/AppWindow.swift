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
            ToolbarItem(placement: .principal) { TabButtons(state: state) }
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

/// The tabs, as capsules in the middle of the toolbar.
private struct TabButtons: View {
    @Bindable var state: WindowState

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(AppWindow.Tab.allCases.enumerated()), id: \.element) { index, tab in
                let active = state.tab == tab
                Button { state.tab = tab } label: {
                    Label(tab.title, systemImage: tab.icon)
                        .labelStyle(.titleAndIcon)
                        .font(.callout.weight(active ? .semibold : .regular))
                        .foregroundStyle(active ? .primary : .secondary)
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background(active ? Color.primary.opacity(0.12) : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        // The toolbar's glass pads the group above and below but not at the
        // sides; the same inset there keeps the chosen capsule inside its edge.
        .padding(.horizontal, 5)
        .fixedSize()
    }
}
