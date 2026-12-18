import AppKit
import SamanthaBrain
import SwiftUI

struct AIPane: View {
    let ai: AISettings
    let spent: Spent

    var body: some View {
        Form {
            Section {
                ForEach(Connection.Provider.allCases, id: \.self) { ProviderRow(provider: $0, ai: ai) }
            } footer: {
                Note("Keys are kept in your Keychain. What you say goes to the AI in use as text. During a task, so does what is on screen.")
            }
            Section {
                Picker(selection: Binding { ai.connection?.isSmart ?? false } set: { ai.setSmart($0) }) {
                    Text("Fast").tag(false)
                    Text("Smart").tag(true)
                } label: {
                    Text("Fast or smart")
                    Text("Moves to Smart by itself after two failed tries")
                }
                .disabled(ai.connection == nil)
                LabeledContent("Used today") { Text("\(spent.tokens) tokens") }
                Picker(selection: Binding { spent.limit ?? 0 } set: { spent.limit = $0 == 0 ? nil : $0 }) {
                    Text("Off").tag(0)
                    ForEach(limits, id: \.self) { Text("\($0) tokens").tag($0) }
                } label: {
                    Text("Daily limit")
                    Text("Instant commands still work when it is reached")
                }
            }
        }
        .formStyle(.grouped)
        .alert("You’re using your ChatGPT plan", isPresented: Binding { ai.explainsPlan } set: { ai.explainsPlan = $0 }) {
            Button("Got it") {}
        } message: {
            Text("Eligible usage in this app uses your ChatGPT plan. Manage usage in your ChatGPT settings.")
        }
    }

    private var limits: [Int] {
        let usual = [100_000, 250_000, 500_000, 1_000_000, 2_500_000]
        return spent.limit.map { usual.contains($0) ? usual : (usual + [$0]).sorted() } ?? usual
    }
}

struct ProviderRow: View {
    let provider: Connection.Provider
    let ai: AISettings
    @State private var key = ""

    private var isInUse: Bool { ai.connection?.provider == provider }
    private var isConnected: Bool { ai.connected.contains(provider) }
    private var isOpen: Bool { ai.draft?.provider == provider }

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
        .onChange(of: isOpen) { key = "" }
    }

    private var about: String {
        guard isConnected else { return provider == .chatGPT ? "Uses your ChatGPT plan" : "Not connected" }
        switch provider {
        case .claude, .deepSeek: return "Key in your Keychain"
        case .chatGPT: return (isInUse ? "Using ChatGPT plan" : "Signed in") + (ai.chatGPTName.map { " as \($0)" } ?? "")
        case .other:
            let server = ai.connection ?? Connection(.other)
            return "\(server.model) at \(URL(string: server.address)?.host() ?? server.address)"
        }
    }

    @ViewBuilder private var buttons: some View {
        if isConnected {
            if !isInUse { Button("Use") { ai.use(provider) } }
            Menu {
                if provider == .chatGPT {
                    Link("Manage usage", destination: URL(string: "https://chatgpt.com/settings/usage")!)
                    Button("Use a different account") { ai.edit(.chatGPT); ai.signIn() }
                    Button("Sign out") { ai.disconnect(.chatGPT) }
                } else {
                    Button(provider == .other ? "Change…" : "Change key…") { ai.edit(provider) }
                    Button("Remove key") { ai.disconnect(provider) }
                }
            } label: { Image(systemName: "ellipsis").accessibilityLabel("More for \(provider.name)") }
                .menuIndicator(.hidden)
                .fixedSize()
        } else {
            switch provider {
            case .chatGPT: Button("Continue with ChatGPT") { ai.edit(.chatGPT); ai.signIn() }
            case .claude, .deepSeek: Button("Add key") { ai.edit(provider) }
            case .other: Button("Set up") { ai.edit(provider) }
            }
        }
    }

    @ViewBuilder private var fields: some View {
        VStack(alignment: .leading, spacing: 10) {
            if provider == .chatGPT {
                if ai.isChecking {
                    Text("Sign in on OpenAI’s page in your browser.").foregroundStyle(.secondary)
                } else {
                    Button("Continue with ChatGPT") { ai.signIn() }
                }
            } else {
                if provider == .other {
                    field("Address", \.address, "https://api.openai.com/v1 or localhost:11434")
                    field("Model", \.model, "Its name on that server")
                    field("Smart model", \.smartModel, "The same one if empty")
                }
                LabeledContent("API key") {
                    SecureField("API key", text: $key, prompt: Text(ai.draft?.needsKey == false ? "Only if the server asks for one" : "Paste your key"))
                        .labelsHidden().textFieldStyle(.roundedBorder).onSubmit(connect)
                }
                HStack {
                    if let page = provider.keyPage, ai.draft?.needsKey != false { Link("Get a key", destination: page) }
                    Spacer()
                    if ai.isChecking { ProgressView().controlSize(.small) }
                    Button("Connect", action: connect).buttonStyle(.borderedProminent).disabled(ai.isChecking)
                }
            }
            if let problem = ai.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func connect() { ai.connect(key: key) }

    private func field(_ name: String, _ part: WritableKeyPath<Connection, String>, _ prompt: String) -> some View {
        LabeledContent(name) {
            TextField(name, text: Binding { ai.draft?[keyPath: part] ?? "" } set: { ai.draft?[keyPath: part] = $0 }, prompt: Text(prompt))
                .labelsHidden().textFieldStyle(.roundedBorder).autocorrectionDisabled()
        }
    }
}
