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
                Note("Keys stay on this Mac, with Samantha’s settings. What you say goes to the AI in use as text. During a task, so does what is on screen.")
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
    @State private var confirmsRemoval = false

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
        .confirmationDialog("Remove your \(provider.name) key?", isPresented: $confirmsRemoval) {
            Button("Remove Key", role: .destructive) { ai.disconnect(provider) }
        } message: {
            Text(afterRemoval)
        }
    }

    private var afterRemoval: String {
        guard isInUse else { return "It is deleted from this Mac." }
        if let other = Connection.Provider.allCases.first(where: { $0 != provider && ai.connected.contains($0) }) {
            return "It is deleted from this Mac, and Samantha switches to \(other.name)."
        }
        return "It is deleted from this Mac. Until you add a key, only instant commands work."
    }

    private var about: String { isConnected ? "Key saved on this Mac" : "Not connected" }

    @ViewBuilder private var buttons: some View {
        if isConnected {
            if !isInUse { Button("Use") { ai.use(provider) } }
            Menu {
                Button("Change key…") { ai.edit(provider) }
                Button("Billing") { NSWorkspace.shared.open(provider.billingPage) }
                Button("Remove key…") { confirmsRemoval = true }
            } label: { Image(systemName: "ellipsis").accessibilityLabel("More for \(provider.name)") }
                .menuIndicator(.hidden)
                .fixedSize()
        } else {
            Button("Add key") { ai.edit(provider) }
        }
    }

    @ViewBuilder private var fields: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabeledContent("API key") {
                SecureField("API key", text: $key, prompt: Text("Paste your \(provider.name) key"))
                    .labelsHidden().textFieldStyle(.roundedBorder).onSubmit(connect)
            }
            HStack {
                Link("Get a key", destination: provider.keyPage)
                Spacer()
                if ai.isChecking { ProgressView().controlSize(.small) }
                Button("Connect", action: connect).buttonStyle(.borderedProminent).disabled(ai.isChecking)
            }
            if let problem = ai.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func connect() { ai.connect(key: key) }
}
