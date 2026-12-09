import S5Kit
import SwiftUI

/// The mapping presets: Default (djay's mapping as the bridge ships it) and
/// the user's own, which keep each change as it's made.
struct PresetMenu: View {
    let model: EditorModel
    private var engine: Engine { model.engine }
    @State private var naming: Naming?
    @State private var name = ""
    @State private var discardFor: String??
    @State private var confirmReset = false
    @State private var confirmDelete = false

    private enum Naming: Identifiable {
        case saveAs, rename(String)
        var id: String { if case let .rename(n) = self { "rename " + n } else { "save" } }
    }

    /// Default with changes that would be lost on switching.
    private var unsavedDefault: Bool { engine.preset == nil && engine.mapping != Mapping() }

    var body: some View {
        Menu {
            Button { switchTo(nil) } label: { check(engine.preset == nil, "Default") }
            ForEach(engine.presets.keys.sorted(using: .localizedStandard), id: \.self) { n in
                Button { switchTo(n) } label: { check(engine.preset == n, n) }
            }
            Divider()
            Button("Save as Preset…") { ask(.saveAs, "") }
            if let current = engine.preset {
                Button("Rename “\(current)”…") { ask(.rename(current), current) }
                Button("Delete “\(current)”…") { confirmDelete = true }
            }
            Divider()
            Button("Reset to Default…") { confirmReset = true }
                .disabled(engine.mapping == Mapping())
        } label: {
            Label((engine.preset ?? "Default") + (unsavedDefault ? " (changed)" : ""), systemImage: "slider.horizontal.3")
        }
        .fixedSize()
        .help("Presets: Default, or mappings of your own. Changes save to the preset in use.")
        .alert(title, isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("Name", text: $name)
            Button("Save") { commit() }.disabled(!valid)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(valid || name.isEmpty ? "" : "There's already a preset called “\(trimmed)”.")
        }
        .confirmationDialog("Discard your changes to Default?", isPresented: Binding(get: { discardFor != nil },
                                                                                       set: { if !$0 { discardFor = nil } })) {
            Button("Discard Changes", role: .destructive) {
                if let target = discardFor { use(target) }
            }
            Button("Save as Preset…") { ask(.saveAs, "") }
        } message: {
            Text("Save them as a preset to keep them.")
        }
        .confirmationDialog("Reset every control to the default?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { model.change("Reset to Default") { $0 = Mapping() } }
        } message: {
            Text(engine.preset.map { "“\($0)” will have no changes left." } ?? "Your changes will be lost.")
        }
        .confirmationDialog("Delete “\(engine.preset ?? "")”?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                if let p = engine.preset { engine.deletePreset(p) }
            }
        } message: {
            Text("The mapping stays as it is, as unsaved changes to Default.")
        }
    }

    private func check(_ on: Bool, _ text: String) -> some View {
        on ? AnyView(Label(text, systemImage: "checkmark")) : AnyView(Text(text))
    }

    private var title: String {
        if case let .rename(n) = naming { "Rename “\(n)”" } else { "Save as Preset" }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var valid: Bool {
        if trimmed.isEmpty || trimmed == "Default" { return false }
        if case let .rename(old) = naming, old == trimmed { return true }
        return engine.presets[trimmed] == nil
    }

    private func ask(_ n: Naming, _ initial: String) {
        name = initial
        naming = n
    }

    private func commit() {
        guard valid else { return }
        switch naming {
        case .saveAs: engine.savePreset(as: trimmed)
        case let .rename(old): engine.renamePreset(old, to: trimmed)
        case nil: break
        }
        naming = nil
    }

    /// Undo history belongs to the preset it was made in.
    private func use(_ target: String?) {
        engine.usePreset(target)
        model.forgetHistory()
    }

    private func switchTo(_ target: String?) {
        guard target != engine.preset else { return }
        if unsavedDefault { discardFor = .some(target) } else { use(target) }
    }
}
