import AppKit
import ApplicationServices
import AVFoundation
import SamanthaBrain
import SamanthaSpeech
import SwiftUI

@MainActor
@Observable
final class BenchState {
    var title = ""
    var detail = ""
    var isTesting = false
    var provider: Connection.Provider?
    var savedKeys: Set<Connection.Provider> = []
    var keyMessage = ""
    var microphone = false
    var accessibility = false

    func refresh() {
        savedKeys = Set(Connection.Provider.allCases.filter { (try? Keychain().read(Connection($0).keyAccount)) != nil })
        microphone = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        accessibility = AXIsProcessTrusted()
    }

    func save(_ key: String) async {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let provider else { return }
        let connection = Connection(provider)
        keyMessage = "Checking…"
        do {
            try await connection.brain(key: key).check()
            try Keychain().save(Data(key.utf8), connection.keyAccount)
            keyMessage = "Saved in your Keychain"
        } catch BrainError.keyRejected {
            keyMessage = "This key wasn't accepted"
        } catch {
            keyMessage = "Couldn't check the key: \(error)"
        }
        refresh()
    }
}

struct BenchView: View {
    @Bindable var state: BenchState
    @State private var key = ""

    var body: some View {
        if state.isTesting {
            VStack(spacing: 12) {
                Text(state.title).font(.system(size: 34, weight: .semibold)).multilineTextAlignment(.center)
                Text(state.detail).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(40)
            .frame(width: 560, height: 360)
        } else {
            Form {
                Section("AI key") {
                    Picker("AI", selection: $state.provider) {
                        Text("Choose…").tag(Connection.Provider?.none)
                        Text("Claude").tag(Connection.Provider?.some(.claude))
                        Text("DeepSeek").tag(Connection.Provider?.some(.deepSeek))
                        Text("OpenAI").tag(Connection.Provider?.some(.openAI))
                    }
                    .onChange(of: state.provider) { state.keyMessage = "" }
                    SecureField("API key", text: $key)
                    HStack {
                        Button("Save to Keychain") {
                            let entered = key
                            key = ""
                            Task { await state.save(entered) }
                        }
                        .disabled(key.isEmpty || state.provider == nil)
                        Text(state.keyMessage.isEmpty && state.provider.map(state.savedKeys.contains) == true ? "A key is saved" : state.keyMessage)
                            .foregroundStyle(.secondary)
                    }
                }
                Section("Permissions for this test app") {
                    HStack {
                        Button("Allow microphone") { Task { _ = await AudioEngine.askForMicrophone(); state.refresh() } }
                            .disabled(state.microphone)
                        Text(state.microphone ? "Allowed" : "Needed for the echo test").foregroundStyle(.secondary)
                    }
                    HStack {
                        Button("Allow Accessibility") {
                            let prompt = "AXTrustedCheckOptionPrompt" as CFString
                            _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
                        }
                        .disabled(state.accessibility)
                        Text(state.accessibility ? "Allowed" : "Needed to find inputs in other apps").foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            .frame(width: 560, height: 400)
            .task {
                while !Task.isCancelled {
                    state.refresh()
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        }
    }
}

@MainActor
enum BenchWindow {
    private static var window: NSWindow?

    static func open(_ work: (@MainActor (BenchState) async -> Void)? = nil) -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let state = BenchState()
        state.isTesting = work != nil
        let window = NSWindow(contentViewController: NSHostingController(rootView: BenchView(state: state)))
        window.title = "Samantha test app"
        window.styleMask = [.titled, .closable]
        window.center()
        window.makeKeyAndOrderFront(nil)
        Self.window = window
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in exit(0) }
        let menu = NSMenu(), item = NSMenuItem(), edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        item.submenu = edit
        menu.addItem(NSMenuItem(title: "Samantha test app", action: nil, keyEquivalent: ""))
        menu.addItem(item)
        app.mainMenu = menu
        app.activate()
        if let work { Task { await work(state) } }
        app.run()
        exit(0)
    }
}
