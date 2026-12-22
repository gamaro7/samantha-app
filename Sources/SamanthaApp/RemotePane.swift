import CoreImage.CIFilterBuiltins
import SamanthaRemote
import SwiftUI

struct RemotePane: View {
    @Bindable var preferences: Preferences
    let remote: RemoteService
    let name: String

    private var isOn: Bool { preferences.values.isRemoteOn }
    private var canTurnOn: Bool { RemoteService.isSupported && RemoteService.page != nil }

    private var summary: String {
        if !RemoteService.isSupported { return "Needs macOS 26 or later" }
        if RemoteService.page == nil { return "Not part of this copy of Samantha" }
        if let problem = remote.problem, isOn { return problem }
        if !isOn { return "Talk to \(name) from your phone’s browser. Off until you turn it on" }
        return remote.devices.isEmpty ? "Pair a phone to reach this Mac" : "Ready. Your paired phones can reach this Mac"
    }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { isOn }, set: { turn($0) })) {
                    Text("Remote")
                    Text(summary)
                }
                .disabled(!canTurnOn && !isOn)
            }
            switch remote.pairing {
            case .showing(let link, let until): Section { Scan(link: link, until: until, cancel: { remote.cancelPairing() }) }
            case .confirming(let phone, let code): Section { Confirm(phone: phone, code: code, answer: { remote.confirm($0) }) }
            case .idle: EmptyView()
            }
            if isOn {
                Section("Phones") {
                    ForEach(remote.devices) { device in
                        LabeledContent {
                            Button("Forget") { remote.forget(device.id) }
                        } label: {
                            Label {
                                Text(device.name)
                                Text(remote.visitor == device.id ? "Connected now" : "Last used \(device.lastUsed.formatted(.relative(presentation: .named)))")
                            } icon: {
                                Image(systemName: "iphone")
                            }
                        }
                    }
                    HStack {
                        Spacer()
                        Button("Pair a phone…") { Task { await remote.pairPhone() } }.disabled(remote.pairing != .idle)
                    }
                }
                Section { Note("A few strict networks block the direct link. The phone page says so when that happens.") }
            }
        }
        .formStyle(.grouped)
    }

    private func turn(_ on: Bool) {
        guard on else { return preferences.values.isRemoteOn = false }
        Task {
            guard await RemoteService.ownerConfirms("turn on Remote") else { return }
            preferences.values.isRemoteOn = true
            if remote.devices.isEmpty { await remote.pairPhone(confirmed: true) }
        }
    }
}

private struct Scan: View {
    let link: URL
    let until: Date
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 20) {
            if let code = Self.code(link.absoluteString) {
                Image(nsImage: code).interpolation(.none).resizable().frame(width: 168, height: 168)
                    .padding(10).background(.white, in: .rect(cornerRadius: 10))
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Scan with your phone’s camera").font(.headline)
                Text("Works once, for 2 minutes").foregroundStyle(.secondary)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    ProgressView(value: max(0, until.timeIntervalSince(context.date)), total: SignIn.invitationLife)
                }
                Button("Cancel", action: cancel)
            }
        }
        .padding(.vertical, 6)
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
            Image(systemName: "iphone").font(.title)
            Text("“\(phone)” wants to pair").font(.headline)
            Text("Pair only if the phone in your hand shows this number").foregroundStyle(.secondary).multilineTextAlignment(.center)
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
