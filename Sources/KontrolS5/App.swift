import AppKit
import ServiceManagement
import S5Kit
import SwiftUI

struct KontrolS5App: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            Menu(delegate.engine)
        } label: {
            Image(nsImage: MenuIcon.image())
        }
        Window("Kontrol S5 Bridge", id: AppWindow.id) {
            AppView(engine: delegate.engine)
        }
        .defaultSize(width: 1120, height: 800)
        .commands { TabCommands() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor let engine = Engine()

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { engine.start() }
    }

    /// Opening the app again while it runs (Finder, Spotlight) shows its window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated { AppWindow.show() }
        return false
    }

    /// The bridge runs in the menu bar; closing the window doesn't quit it.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { engine.stop() }
    }
}

private struct Menu: View {
    let engine: Engine
    @Environment(\.openWindow) private var openWindow
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled

    init(_ engine: Engine) { self.engine = engine }

    var body: some View {
        let _ = AppWindow.remember(openWindow)
        Text(engine.controller)
        Text("Screens: \(engine.screens)")
        Text("MIDI: \(engine.midiStatus)")
        Divider()
        Picker("Screen Theme", selection: Binding(get: { engine.theme.id }, set: { engine.theme = Theme.named($0) })) {
            ForEach(Theme.all) { Text($0.name).tag($0.id) }
        }
        Picker("Brightness", selection: Binding(get: { engine.brightness }, set: { engine.brightness = $0 })) {
            ForEach(Engine.brightnessLevels.indices, id: \.self) { Text("\(Int(Engine.brightnessLevels[$0] * 100))%").tag($0) }
        }
        Button("Open Kontrol S5 Bridge…") { AppWindow.show() }
            .keyboardShortcut(",")
        Button("Edit Mapping…") { AppWindow.show(tab: .mapping) }
        Button("Install Djay Mapping…") { engine.installMapping() }
        Toggle("Open at Login", isOn: $openAtLogin)
            .onChange(of: openAtLogin) { _, on in
                do {
                    if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                } catch {
                    openAtLogin = SMAppService.mainApp.status == .enabled
                }
            }
        Divider()
        Button("Quit Kontrol S5 Bridge") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
