import AppKit
import SamanthaBrain
import SamanthaRemote
import SwiftUI

struct AIPane: View {
    let ai: AISettings
    let spent: Spent

    var body: some View {
        Form {
            Section {
                ForEach(Connection.Provider.allCases, id: \.self) { ProviderRow(provider: $0, ai: ai) }
            } footer: {
                Note("Keys stay on this Mac, with Samantha’s settings. What you say goes to the AI in use as text, and the screen when a request needs it.")
            }
            Section {
                let thinking = PhoneSetting.thinking(ai.connection)
                Picker(selection: Binding { ai.connection?.level } set: { ai.setThinking($0) }) {
                    ForEach(PhoneSetting.levels(of: ai.connection), id: \.0) { Text($0.1).tag($0.0) }
                } label: { rowTitle(thinking) }
                .disabled(thinking.isDisabled)
                let used = PhoneSetting.usedToday(spent.tokens)
                LabeledContent(used.label) { Text(used.value) }
                Picker(selection: Binding { spent.limit ?? 0 } set: { spent.limit = $0 == 0 ? nil : $0 }) {
                    Text(PhoneSetting.noLimit).tag(0)
                    ForEach(PhoneSetting.dailyLimits(around: spent.limit), id: \.self) { Text(PhoneSetting.tokens($0)).tag($0) }
                } label: { rowTitle(.dailyLimit(spent.limit)) }
            }
        }
        .formStyle(.grouped)
    }
}

struct ProviderRow: View {
    let provider: Connection.Provider
    let ai: AISettings
    @State private var key = ""
    @State private var server = LocalModel.ollama.absoluteString
    @State private var model = ""
    @State private var billions: Double?
    @State private var confirmsRemoval = false

    private var isInUse: Bool { ai.connection?.provider == provider }
    private var isConnected: Bool { ai.connected.contains(provider) }
    private var isOpen: Bool { ai.draft?.provider == provider }
    private var isLocal: Bool { provider == .local }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent {
                HStack {
                    if isInUse, isConnected { Text("In use").foregroundStyle(.secondary) }
                    if isOpen { Button("Cancel") { key = ""; ai.cancel() } } else { buttons }
                }
            } label: {
                Text(provider.name)
                Text(about)
            }
            if isOpen { fields }
        }
        .onChange(of: isOpen) {
            key = ""
            server = (ai.local?.server ?? LocalModel.ollama).absoluteString
        }
        .confirmationDialog(isLocal ? "Remove \(ai.local?.name ?? "the model")?" : "Remove your \(provider.name) key?", isPresented: $confirmsRemoval) {
            Button(isLocal ? "Remove" : "Remove Key", role: .destructive) { ai.disconnect(provider) }
        } message: {
            Text(afterRemoval)
        }
    }

    private var afterRemoval: String {
        let gone = isLocal ? "Samantha stops using it, and it stays on its server" : "It is deleted from this Mac"
        guard isInUse else { return gone + "." }
        if let other = Connection.Provider.allCases.first(where: { $0 != provider && ai.connected.contains($0) }) {
            return "\(gone), and Samantha switches to \(other == .local ? other.company : other.name)."
        }
        return "\(gone). Until you add \(isLocal ? "an AI" : "a key"), only instant commands work."
    }

    private var about: String {
        guard isConnected else { return isLocal ? "Ollama, LM Studio or llama.cpp" : "Not connected" }
        guard isLocal else { return "Key saved on this Mac" }
        guard let local = ai.local else { return "" }
        let place = local.staysOnThisMac ? nil : local.isCloud ? "in Ollama’s cloud" : "at \(local.host)"
        return [local.name, place, LocalModel.isSmall(local.billions) ? LocalModel.strengths : nil].compactMap { $0 }.joined(separator: ", ")
    }

    @ViewBuilder private var buttons: some View {
        if isConnected {
            if !isInUse { Button("Use") { ai.use(provider) } }
            Menu {
                Button(isLocal ? "Change model…" : "Change key…") { ai.edit(provider) }
                if let billing = provider.billingPage { Button("Billing") { NSWorkspace.shared.open(billing) } }
                Button(isLocal ? "Remove…" : "Remove key…") { confirmsRemoval = true }
            } label: { Image(systemName: "ellipsis").accessibilityLabel("More for \(provider.name)") }
                .menuIndicator(.hidden)
                .fixedSize()
        } else {
            Button(isLocal ? "Set up" : "Add key") { ai.edit(provider) }
        }
    }

    @ViewBuilder private var fields: some View {
        VStack(alignment: .leading, spacing: 10) {
            if isLocal { localFields } else { keyField }
            HStack {
                Link(isLocal ? "Get Ollama" : "Get a key", destination: provider.keyPage)
                Spacer()
                if ai.isChecking { ProgressView().controlSize(.small) }
                Button("Connect", action: connect).buttonStyle(.borderedProminent).disabled(ai.isChecking || isLocal && model.isEmpty)
            }
            if let problem = ai.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var keyField: some View {
        LabeledContent("API key") {
            SecureField("API key", text: $key, prompt: Text("Paste your \(provider.name) key"))
                .labelsHidden().textFieldStyle(.roundedBorder).onSubmit(connect)
        }
    }

    @ViewBuilder private var localFields: some View {
        LabeledContent("Server") {
            TextField("Server", text: $server, prompt: Text(LocalModel.ollama.absoluteString))
                .labelsHidden().textFieldStyle(.roundedBorder).onSubmit(connect)
        }
        .task(id: server) {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await ai.findModels(at: server)
        }
        LabeledContent {
            Picker("Model", selection: $model) {
                ForEach(ai.localModels, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden().fixedSize().disabled(ai.localModels.isEmpty)
        } label: {
            Text("Model")
            Text("Found on that server. It must read pictures and use tools")
        }
        .onChange(of: ai.localModels, initial: true) {
            if !ai.localModels.contains(model) { model = ai.localModels.first { $0 == ai.local?.name } ?? ai.localModels.first ?? "" }
        }
        .task(id: model) { billions = await ai.billions(of: model, at: server) }
        if let note = LocalModel.note(billions) {
            Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func connect() { isLocal ? ai.connect(server: server, model: model) : ai.connect(key: key) }
}
