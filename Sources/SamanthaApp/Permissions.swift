import AppKit
import SamanthaControl
import SamanthaSpeech
import SwiftUI

enum Permission: String, CaseIterable {
    case microphone = "Microphone", accessibility = "Accessibility", screenRecording = "Screen Recording"

    var why: String {
        switch self {
        case .microphone: "To hear you. Without it, you can still type."
        case .accessibility: "To press buttons and type for you. Without it, I can talk but not act."
        case .screenRecording: "To see apps that don’t describe their buttons. macOS may ask to reopen the app."
        }
    }

    var isAllowed: Bool {
        switch self {
        case .microphone: AudioEngine.isMicrophoneAllowed
        case .accessibility: Computer.isAllowed
        case .screenRecording: ScreenCapture.isAllowed
        }
    }

    private var page: String {
        switch self {
        case .microphone: "Privacy_Microphone"
        case .accessibility: "Privacy_Accessibility"
        case .screenRecording: "Privacy_ScreenCapture"
        }
    }

    private var wasAsked: Bool {
        get { UserDefaults.standard.bool(forKey: "asked\(rawValue.filter(\.isLetter))") }
        nonmutating set { UserDefaults.standard.set(newValue, forKey: "asked\(rawValue.filter(\.isLetter))") }
    }

    @MainActor func ask() {
        switch self {
        case .microphone:
            Task { if await !AudioEngine.askForMicrophone() { openSystemSettings() } }
        case .accessibility, .screenRecording:
            guard !wasAsked else { return openSystemSettings() }
            wasAsked = true
            if self == .accessibility { Computer.askForPermission() } else { ScreenCapture.askForPermission() }
        }
    }

    func openSystemSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)")!)
    }

    static func openPrivacySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")!)
    }
}

struct PermissionList: View {
    let bringForward: () -> Void
    var isInSettings = false
    @State private var allowed = Set(Permission.allCases.filter(\.isAllowed))

    var body: some View {
        Form {
            Section {
                ForEach(Permission.allCases, id: \.self) { row($0) }
            } footer: {
                if !isInSettings { Note("macOS asks you to confirm each one. You can turn them off in System Settings at any time.") }
            }
            if !isInSettings {
                Section { LoginToggle() }
            } else {
                Section {
                    LabeledContent {
                        Button("Open System Settings") { Permission.openPrivacySettings() }
                    } label: {
                        Text("Turn a permission off")
                        Text("Under Privacy & Security in System Settings")
                    }
                }
            }
        }
        .formStyle(.grouped)
        .task {
            while !Task.isCancelled {
                let now = Set(Permission.allCases.filter(\.isAllowed))
                if !now.isSubset(of: allowed) { bringForward() }
                allowed = now
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func row(_ permission: Permission) -> some View {
        LabeledContent {
            if allowed.contains(permission) {
                Text("\(Image(systemName: "checkmark")) Allowed").foregroundStyle(.green)
            } else {
                Button("Allow") { permission.ask() }.accessibilityLabel("Allow \(permission.rawValue)")
            }
        } label: {
            Text(permission.rawValue)
            Text(permission.why)
        }
    }
}
