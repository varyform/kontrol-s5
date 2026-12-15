import AppKit
import ServiceManagement
import S5Kit
import SwiftUI

struct KontrolS5App: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            // Menus show only titles unless asked for the icons too.
            Menu(delegate.engine).labelStyle(.titleAndIcon)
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
        MainActor.assumeIsolated {
            engine.start()
            Updates.shared.start()
        }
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
        // What's working, as in the window's status bar.
        Label(engine.controller, systemImage: "cable.connector")
        Label("Screens: \(engine.screens)", systemImage: "display.2")
        Label("MIDI: \(engine.midiStatus)", systemImage: "pianokeys")
        if engine.trackInfo {
            Label("Track info: \(engine.feedConnected ? "from djay" : "waiting for djay")", systemImage: "music.note.list")
        }
        Divider()
        Button("Open Kontrol S5 Bridge…", systemImage: "macwindow") { AppWindow.show() }
            .keyboardShortcut(",")
        Button("Edit Mapping…", systemImage: "slider.horizontal.3") { AppWindow.show(tab: .mapping) }
        Button("Install Mapping in djay…", systemImage: "square.and.arrow.down") { engine.installMapping() }
        Divider()
        Picker(selection: Binding(get: { engine.theme.id }, set: { engine.theme = Theme.named($0) })) {
            ForEach(Theme.all) { Text($0.name).tag($0.id) }
        } label: {
            Label("Screen Theme", systemImage: "paintpalette")
        }
        Picker(selection: Binding(get: { engine.brightness }, set: { engine.brightness = $0 })) {
            ForEach(Engine.brightnessLevels.indices, id: \.self) { Text("\(Int(Engine.brightnessLevels[$0] * 100))%").tag($0) }
        } label: {
            Label("Brightness", systemImage: "sun.max")
        }
        Toggle("Track Info from djay", isOn: Binding(get: { engine.trackInfo }, set: { engine.trackInfo = $0 }))
        Divider()
        Toggle("Open at Login", isOn: $openAtLogin)
            .onChange(of: openAtLogin) { _, on in
                do {
                    if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                } catch {
                    openAtLogin = SMAppService.mainApp.status == .enabled
                }
            }
        Button("Check for Updates…", systemImage: "arrow.triangle.2.circlepath") { Updates.shared.check() }
        Divider()
        Button("Quit Kontrol S5 Bridge") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
