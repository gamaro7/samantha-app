import AppKit
import SamanthaControl
import SamanthaSpeech
import SwiftUI

package enum Permission: String, CaseIterable {
    case microphone = "Microphone", accessibility = "Accessibility", screenRecording = "Screen Recording"

    var name: String { self == .accessibility ? AccessibilityAccess.name : rawValue }

    var why: String {
        switch self {
        case .microphone: "To hear you."
        case .accessibility: "To press buttons and type for you."
        case .screenRecording: "To see the screen at each step of a task. macOS may ask to reopen the app."
        }
    }

    fileprivate var whyAndHow: String {
        guard self == .accessibility, AccessibilityAccess.isOnlyInSettings else { return why }
        return "\(why) On the page that opens, click +, choose Samantha, then Override System Protections."
    }

    @concurrent static func allowed(checking some: [Self] = allCases, known: Set<Self> = []) async -> Set<Self> { known.subtracting(some).union(some.filter(\.isAllowed)) }

    private var isAllowed: Bool {
        switch self {
        case .microphone: AudioEngine.isMicrophoneAllowed
        case .accessibility: AccessibilityAccess.isAllowed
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
            guard self == .accessibility else { return ScreenCapture.askForPermission() }
            AccessibilityAccess.ask()
            if AccessibilityAccess.isOnlyInSettings { openSystemSettings() }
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
    let model: AppModel
    let bringForward: () -> Void
    var isInSettings = false

    var body: some View {
        Form {
            Section {
                ForEach(Permission.allCases, id: \.self) { row($0) }
            } footer: {
                Note(isInSettings ? "I work only with all three allowed." : "I need all three. macOS asks you to confirm each one.")
            }
            if !isInSettings {
                Section { LoginToggle(login: model.login) }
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
        .onChange(of: model.allowed) { old, new in if !new.isSubset(of: old) { bringForward() } }
    }

    private func row(_ permission: Permission) -> some View {
        LabeledContent {
            if model.allowed.contains(permission) {
                Text("\(Image(systemName: "checkmark")) Allowed").foregroundStyle(.green)
            } else {
                Button("Allow") { permission.ask() }.accessibilityLabel("Allow \(permission.name)")
            }
        } label: {
            Text(permission.name)
            Text(model.allowed.contains(permission) ? permission.why : permission.whyAndHow)
        }
    }
}
