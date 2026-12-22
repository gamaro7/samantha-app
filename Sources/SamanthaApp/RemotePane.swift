import CoreImage.CIFilterBuiltins
import SamanthaRemote
import SwiftUI

struct RemotePane: View {
    @Bindable var preferences: Preferences
    let remote: RemoteService
    let name: String

    private var isOn: Bool { preferences.values.isRemoteOn }

    private var summary: String {
        if let unavailable = RemoteService.unavailable { return unavailable }
        if let problem = remote.problem, isOn { return problem }
        if !isOn { return "Talk to \(name) from another device’s browser. Off until you turn it on" }
        return remote.devices.isEmpty ? "Pair a device to reach this Mac" : "Ready. Your paired devices can reach this Mac"
    }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { isOn }, set: { turn($0) })) {
                    Text("Remote")
                    Text(summary)
                }
                .disabled(RemoteService.unavailable != nil && !isOn)
            }
            PairingCard(remote: remote)
            if isOn {
                Section("Devices") {
                    ForEach(remote.devices) { device in
                        LabeledContent {
                            Button("Forget") { remote.forget(device.id) }
                        } label: {
                            Label {
                                Text(device.name)
                                Text(remote.visitor == device.id ? "Connected now" : "Last used \(device.lastUsed.formatted(.relative(presentation: .named)))")
                            } icon: {
                                Image(systemName: symbol(for: device.name))
                            }
                        }
                    }
                    HStack {
                        Spacer()
                        Button("Pair a device…") { Task { await remote.pairPhone() } }.disabled(remote.pairing != .idle)
                    }
                }
                Section("While a device uses this Mac") {
                    Picker(selection: $preferences.values.coverLook) {
                        ForEach(Cover.Look.allCases, id: \.self) { Text($0.rawValue) }
                    } label: {
                        rowTitle(.cover(preferences.values.coverLook))
                    }
                    LabeledContent {
                        Button("Change…") { remote.askForPassword() }.disabled(remote.pairing != .idle)
                    } label: {
                        rowTitle(.macPassword(isSaved: remote.password.isSaved))
                    }
                }
                Section { Note("No device can reach this Mac while it’s asleep. Keep this Mac awake, in General, stops it from going to sleep by itself, also when it’s locked. Closing its lid or choosing Sleep can still put it to sleep. A few strict networks block the direct link. The page on the device says so when that happens.") }
            }
        }
        .formStyle(.grouped)
    }

    private func turn(_ on: Bool) {
        guard on else { return preferences.values.isRemoteOn = false }
        Task { await remote.turnOn() }
    }
}

func symbol(for device: String) -> String {
    switch device.split(separator: " ").last {
    case "iPad": "ipad"
    case "Mac", "Windows", "Linux", "Chromebook": "laptopcomputer"
    default: "iphone"
    }
}

struct PairingCard: View {
    let remote: RemoteService

    var body: some View {
        switch remote.pairing {
        case .password(let problem): Section { PasswordCard(problem: problem, cancel: { remote.cancelPairing() }, save: { await remote.save($0) }) }
        case .showing(let link, let until): Section { Scan(link: link, until: until, cancel: { remote.cancelPairing() }) }
        case .confirming(let phone, let code): Section { Confirm(phone: phone, code: code, answer: { remote.confirm($0) }) }
        case .idle: EmptyView()
        }
    }
}

private struct PasswordCard: View {
    let problem: String?
    let cancel: () -> Void
    let save: (String) async -> Void
    @State private var typed = ""
    @State private var isChecking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your Mac’s password").font(.headline)
            Text("So you can unlock this Mac from another device, once that device confirms it’s you. It is sealed by this Mac’s security chip and never leaves this Mac.").foregroundStyle(.secondary)
            SecureField("Password", text: $typed).labelsHidden().textFieldStyle(.roundedBorder).onSubmit(go)
            if let problem, !isChecking { Text(problem).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Cancel", action: cancel)
                Button("Continue", action: go).buttonStyle(.borderedProminent).disabled(typed.isEmpty || isChecking)
            }
        }
        .padding(.vertical, 6)
    }

    private func go() {
        guard !typed.isEmpty, !isChecking else { return }
        isChecking = true
        Task {
            await save(typed)
            (typed, isChecking) = ("", false)
        }
    }
}

private struct Scan: View {
    let link: URL
    let until: Date
    let cancel: () -> Void
    @State private var isCopied = false

    var body: some View {
        HStack(spacing: 20) {
            if let code = Self.code(link.absoluteString) {
                Image(nsImage: code).interpolation(.none).resizable().frame(width: 168, height: 168)
                    .padding(10).background(.white, in: .rect(cornerRadius: 10))
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Scan with your device’s camera").font(.headline)
                Text("Or open the link on it. Works once, for 2 minutes").foregroundStyle(.secondary)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    ProgressView(value: max(0, until.timeIntervalSince(context.date)), total: SignIn.invitationLife)
                }
                HStack {
                    Button(isCopied ? "Link copied" : "Copy link", action: copy)
                    Button("Cancel", action: cancel)
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func copy() {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(link.absoluteString, forType: .string)
        board.setString("", forType: .init("org.nspasteboard.ConcealedType"))
        isCopied = true
    }

    private static func code(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage, let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: image, size: output.extent.size)
    }
}

private struct Confirm: View {
    let phone: String
    let code: String
    let answer: (Bool) -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol(for: phone)).font(.title)
            Text("“\(phone)” wants to pair").font(.headline)
            Text("Pair only if your device shows this number").foregroundStyle(.secondary).multilineTextAlignment(.center)
            Text(code).font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit()).tracking(6)
            HStack {
                Button("Don’t pair") { answer(false) }
                Button("Pair") { answer(true) }.buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }
}
