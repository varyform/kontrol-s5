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
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor let engine = Engine()

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { engine.start() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { engine.stop() }
    }
}

private struct Menu: View {
    let engine: Engine
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled

    init(_ engine: Engine) { self.engine = engine }

    var body: some View {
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
        Button("Edit Mapping…") { MappingWindow.show(engine) }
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
