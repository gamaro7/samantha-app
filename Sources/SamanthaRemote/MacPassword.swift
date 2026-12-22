import Foundation
import OpenDirectory
import SamanthaCore

package struct MacPassword: Sendable {
    package enum Check: Equatable, Sendable { case right, wrong, failed(String) }

    package enum Problem: LocalizedError, Equatable {
        case wrong, changed, notSaved, cantSeal, cantOpen, unchecked(String)

        package var errorDescription: String? {
            switch self {
            case .wrong: "That isn’t this Mac’s password."
            case .changed: "This Mac’s password has changed. Save the new one at the Mac, in Settings, Remote."
            case .notSaved: "This Mac’s password isn’t saved. Save it at the Mac, in Settings, Remote."
            case .cantSeal: "This Mac’s security chip couldn’t seal the password."
            case .cantOpen: "The saved password couldn’t be opened. Save it again at the Mac, in Settings, Remote."
            case .unchecked(let why): "This Mac couldn’t check the password: \(why)"
            }
        }
    }

    private static let label = "Mac password"
    private let sealer: Sealer, file: URL, check: @Sendable (String) -> Check

    package init(sealer: Sealer = Sealer(), file: URL = Samantha.folder.appending(path: "MacPassword"), check: @escaping @Sendable (String) -> Check = Self.askTheMac) {
        (self.sealer, self.file, self.check) = (sealer, file, check)
    }

    package var isSaved: Bool { FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) }

    package func save(_ password: String) async throws(Problem) {
        switch await checked(password) {
        case .right: break
        case .wrong: throw .wrong
        case .failed(let why): throw .unchecked(why)
        }
        do { try OwnFile.save(sealer.seal(Data(password.utf8), for: Self.label), to: file) } catch { throw .cantSeal }
    }

    package func opened() async throws(Problem) -> String {
        guard isSaved else { throw .notSaved }
        guard let sealed = try? Data(contentsOf: file), let opened = sealer.open(sealed, for: Self.label) else { throw .cantOpen }
        let password = String(decoding: opened, as: UTF8.self)
        switch await checked(password) {
        case .right: return password
        case .wrong:
            forget()
            throw .changed
        case .failed(let why): throw .unchecked(why)
        }
    }

    package func forget() { try? FileManager.default.removeItem(at: file) }

    private func checked(_ password: String) async -> Check { await Task.detached { [check] in check(password) }.value }

    package static let askTheMac: @Sendable (String) -> Check = { password in
        do {
            let users = try ODNode(session: ODSession.default(), type: ODNodeType(kODNodeTypeLocalNodes))
            try users.record(withRecordType: kODRecordTypeUsers, name: NSUserName(), attributes: nil).verifyPassword(password)
            return .right
        } catch let error as NSError {
            return error.domain == ODFrameworkErrorDomain && error.code == Int(kODErrorCredentialsInvalid.rawValue) ? .wrong : .failed(error.localizedDescription)
        }
    }
}
