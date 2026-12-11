import S5Kit
import SwiftUI

/// A control's editor: what it does now, and djay's actions to pick from.
struct ActionPicker: View {
    let model: EditorModel
    let part: Part
    /// Which of the part's inputs: an encoder's turn or push.
    @State private var input = 0
    @State private var search = ""
    @State private var custom = ""

    private var name: String { part.names[min(input, part.names.count - 1)] }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if part.names.count > 1 {
                Picker("", selection: $input) {
                    Text("Turn").tag(0)
                    Text("Push").tag(1)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            Text(model.label(name)).font(.headline)
            switch model.binding(name) {
            case let .fixed(s):
                Text(s)
                note("Built into the bridge, so it can't be rebound.")
            case let .hardware(s):
                Text(s)
                note("Works inside the S5 itself; djay never sees it.")
            case let .slot(slot, step):
                editor(slot, step)
            case nil:
                note("Not used.")
            }
        }
        .padding(14)
        .frame(width: 400)
        .onAppear { input = model.selectedInput }
    }

    private func note(_ s: String) -> some View {
        Text(s).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func editor(_ slot: Slot, _ step: Int) -> some View {
        let deck = model.deck(name)
        let (key, edited) = model.engine.mapping.keyPath(slot, deck: deck)
        let current = key.map(Mapping.action)
        VStack(alignment: .leading, spacing: 2) {
            Text(key.map { model.actions.name($0) } ?? "Nothing").font(.title3)
            if let key { Text(key).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled) }
        }
        if model.engine.mapping.inherits(slot, deck: deck) { note("Same as without Shift until you pick something else.") }
        if step != 0 { note("Each press turns a rotary action one step \(step < 0 ? "back" : "on").") }
        let shared = model.sharing(name)
        if !shared.isEmpty { note("Also changes: " + shared.joined(separator: ", ")) }

        TextField("Search djay's actions", text: $search).textFieldStyle(.roundedBorder)
        List {
            ForEach(sections(slot)) { section in
                Section("\(DjayActions.groupName(section.group)): \(section.title)") {
                    ForEach(section.actions, id: \.self) { action in
                        Button {
                            model.set(action, for: slot)
                        } label: {
                            HStack {
                                Text(model.actions.name(action))
                                Spacer()
                                if action == current { Image(systemName: "checkmark") }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(action)
                    }
                }
            }
        }
        .frame(height: 260)
        .overlay {
            if model.actions.buttons.isEmpty { note("djay Pro isn't installed, so there's no list: type a key path below.") }
        }
        HStack {
            TextField("Key path, e.g. turntable.reverse", text: $custom)
                .textFieldStyle(.roundedBorder)
                .font(.callout.monospaced())
                .onSubmit { useCustom(slot) }
            Button("Use") { useCustom(slot) }.disabled(custom.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        HStack {
            Button("Default") { model.set(nil, for: slot) }.disabled(!edited)
            Button("Nothing") { model.set("", for: slot) }
            Spacer()
            Text("turntable. actions follow the deck").font(.caption).foregroundStyle(.tertiary)
        }
    }

    private func useCustom(_ slot: Slot) {
        let action = custom.trimmingCharacters(in: .whitespaces)
        guard !action.isEmpty else { return }
        model.set(Mapping.action(action), for: slot)
        custom = ""
    }

    /// Buttons get djay's button actions, knobs and encoders its continuous
    /// ones; a slot with no deck (crossfader, QUANTIZE) has no deck actions.
    private func sections(_ slot: Slot) -> [DjayActions.Section] {
        let all = slot.kind == .note ? model.actions.buttons : model.actions.controls
        let deckless = slot.role == .mixer && Catalog.entry(slot.address(deck: 1))?.deck == nil
        let words = search.lowercased().split(separator: " ")
        return all.compactMap { section in
            if deckless && section.group == "turntable" { return nil }
            let actions = words.isEmpty ? section.actions : section.actions.filter { action in
                let hay = (model.actions.name(action) + " " + action + " " + section.title).lowercased()
                return words.allSatisfy { hay.contains($0) }
            }
            return actions.isEmpty ? nil : DjayActions.Section(group: section.group, title: section.title, actions: actions)
        }
    }
}
