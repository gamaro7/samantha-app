import AppKit
import ApplicationServices
import AVFoundation
import SamanthaBrain
import SamanthaSpeech
import SwiftUI

/// What the signed test app shows: the few things only the user can do, and the prompts of the echo test.
/// This is a tool for testing. It isn't part of Samantha.
@MainActor
@Observable
final class BenchState {
    var title = ""
    var detail = ""
    var isTesting = false
    var hasKey = false
    var keyMessage = ""
    var chatGPT = ""
    var microphone = false
    var accessibility = false

    func refresh() {
        hasKey = (try? Keychain().read(ClaudeBrain.keyAccount)) != nil
        microphone = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        accessibility = AXIsProcessTrusted()
    }

    func save(_ key: String) async {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        keyMessage = "Checking…"
        do {
            // One tiny request, so a wrong key is noticed now.
            try await ClaudeBrain { key }.prepare(instructions: "Reply with one word.")
            try Keychain().save(Data(key.utf8), ClaudeBrain.keyAccount)
            keyMessage = "Saved in your Keychain"
        } catch BrainError.signedOut {
            keyMessage = "Anthropic didn't accept this key"
        } catch {
            keyMessage = "Couldn't check the key: \(error)"
        }
        refresh()
    }

    func signIn() async {
        chatGPT = "Waiting for your browser…"
        do {
            try await ChatGPTAccount().signIn { url in _ = await MainActor.run { NSWorkspace.shared.open(url) } }
            chatGPT = "Signed in"
        } catch {
            chatGPT = "Sign-in failed: \(error)"
        }
    }
}

struct BenchView: View {
    let state: BenchState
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
                Section("Claude") {
                    SecureField("API key", text: $key)
                    HStack {
                        Button("Save to Keychain") {
                            let entered = key
                            key = ""
                            Task { await state.save(entered) }
                        }
                        .disabled(key.isEmpty)
                        Text(state.keyMessage.isEmpty && state.hasKey ? "A key is saved" : state.keyMessage).foregroundStyle(.secondary)
                    }
                }
                Section("ChatGPT, optional") {
                    HStack {
                        Button("Continue with ChatGPT") { Task { await state.signIn() } }
                        Text(state.chatGPT).foregroundStyle(.secondary)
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
            .frame(width: 560, height: 420)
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

    /// Opens the window and runs `work`, if any. Without work it stays open for setup.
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
        // Cmd+V in the key field needs an Edit menu.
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
