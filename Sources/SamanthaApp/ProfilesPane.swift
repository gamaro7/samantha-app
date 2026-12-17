import AppKit
import SamanthaCore
import SwiftUI
import UniformTypeIdentifiers

struct ProfilesPane: View {
    let model: AppModel
    @Bindable var preferences: Preferences
    @State private var edited: Edited?
    @State private var isImporting = false
    @State private var problem: String?
    @Environment(\.colorScheme) private var scheme

    /// The profile in the editor.
    struct Edited: Identifiable {
        let profile: Profile
        var isNew = false
        var id: String { profile.id }
    }

    var body: some View {
        Form {
            Section {
                ForEach(model.profiles) { row($0) }
            } footer: {
                HStack {
                    Button("New profile") { edited = Edited(profile: model.store.copy(of: model.status.profile), isNew: true) }
                    Button("Import…") { isImporting = true }
                    Menu("Export") { ForEach(model.profiles) { profile in Button(profile.name) { export(profile) } } }.fixedSize()
                    Spacer()
                }
                .padding(.top, 6)
            }
            if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            Section {
                Toggle(isOn: $preferences.values.everyoneAnswers) {
                    Text("Let more than one answer")
                    Text("Each answers to its own name. This can wake them by mistake more often")
                }
            }
        }
        .formStyle(.grouped)
        .sheet(item: $edited) { ProfileEditor(model: model, original: $0.profile, isNew: $0.isNew) }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
            guard let file = try? result.get() else { return }
            let isOpen = file.startAccessingSecurityScopedResource()
            defer { if isOpen { file.stopAccessingSecurityScopedResource() } }
            // It opens at once, so the user sees what someone else wrote in it.
            do { (edited, problem) = (Edited(profile: try model.add(file)), nil) } catch { problem = ProfileEditor.describe(error) }
        }
    }

    private func row(_ profile: Profile) -> some View {
        LabeledContent {
            HStack {
                if profile.id == model.status.profile.id {
                    Text("In use").foregroundStyle(.secondary)
                } else {
                    Button("Use") { model.use(profile.id) }.accessibilityLabel("Use \(profile.name)")
                }
                Button("Edit") { edited = Edited(profile: profile) }.accessibilityLabel("Edit \(profile.name)")
            }
        } label: {
            HStack(spacing: 8) {
                Circle().fill(Color(profile: profile.accentColor, scheme)).frame(width: 10, height: 10).accessibilityHidden(true)
                Text(profile.name)
            }
            Text("“\(profile.wakePhrase)”. \(SpokenVoice[profile.voice].map { "\($0.name), \($0.about)" } ?? "")").padding(.leading, 18)
        }
    }

    private func export(_ profile: Profile) {
        let panel = NSSavePanel()
        (panel.allowedContentTypes, panel.nameFieldStringValue) = ([.json], "\(profile.name).json")
        guard panel.runModal() == .OK, let file = panel.url else { return }
        do {
            try ProfileStore.data(profile).write(to: file, options: .atomic)
            problem = nil
        } catch { problem = "The file couldn’t be saved there." }
    }
}
