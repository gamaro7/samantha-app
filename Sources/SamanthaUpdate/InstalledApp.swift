import Foundation
import SamanthaCore
import Security

package struct InstalledApp: Sendable {
    static let releaseCertificate = "c06d446a37a5e4c4012052d0a095cb56611ef8a2"
    static let publisher = "identifier \"\(Samantha.identifier)\" and certificate leaf = H\"\(releaseCertificate)\""

    package let place: URL, identifier: String, version: String
    let requirement: Data

    package static func running() throws(Refusal) -> InstalledApp {
        var code: SecCode?, onDisk: SecStaticCode?, place: CFURL?, publisher: SecRequirement?
        guard SecRequirementCreateWithString(Self.publisher as CFString, [], &publisher) == errSecSuccess, SecCodeCopySelf([], &code) == errSecSuccess, let code,
            SecCodeCheckValidity(code, [], publisher) == errSecSuccess, SecCodeCopyStaticCode(code, [], &onDisk) == errSecSuccess, let onDisk,
            SecCodeCopyPath(onDisk, [], &place) == errSecSuccess, let place
        else { throw .builtHere }
        return try at(place as URL, publishedBy: Self.publisher)
    }

    @concurrent package static func whyNotHere() async -> Refusal? {
        do throws(Refusal) { try running().checkPlace() } catch { return error }
        return nil
    }

    static func at(_ place: URL, publishedBy publisher: String) throws(Refusal) -> InstalledApp {
        var publishedByThem: SecRequirement?, own: SecRequirement?, requirement: CFData?
        guard SecRequirementCreateWithString(publisher as CFString, [], &publishedByThem) == errSecSuccess, let publishedByThem, let signed = SignedApp(place),
            signed.isValid(for: publishedByThem, SecCSFlags(rawValue: kSecCSDoNotValidateResources)), SecCodeCopyDesignatedRequirement(signed.code, [], &own) == errSecSuccess, let own,
            SecRequirementCopyData(own, [], &requirement) == errSecSuccess, let requirement, let identifier = signed.identifier, let version = signed.version
        else { throw .builtHere }
        return InstalledApp(place: place.resolvingSymlinksInPath(), identifier: identifier, version: version, requirement: requirement as Data)
    }

    func checkPlace() throws(Refusal) {
        var disk = statfs()
        guard statfs(place.path, &disk) == 0 else { throw .failed(String(cString: strerror(errno))) }
        guard disk.f_flags & UInt32(MNT_RDONLY) == 0 else { throw .readOnlyPlace }
        guard access(place.deletingLastPathComponent().path, W_OK) == 0, access(place.path, W_OK) == 0 else { throw .notAllowed }
        guard (try? place.resourceValues(forKeys: [.volumeSupportsSwapRenamingKey]))?.volumeSupportsSwapRenaming == true else { throw .cannotSwap }
    }

    func accept(_ new: URL, as version: AppVersion) async throws(Refusal) {
        let refusal: Refusal? = await withCheckedContinuation { done in DispatchQueue.global(qos: .userInitiated).async { done.resume(returning: self.refusal(of: new, as: version)) } }
        if let refusal { throw refusal }
    }

    private func refusal(of new: URL, as version: AppVersion) -> Refusal? {
        var requirement: SecRequirement?
        guard SecRequirementCreateWithData(self.requirement as CFData, [], &requirement) == errSecSuccess, let requirement, SignedApp.keepsToItself(new),
            let signed = SignedApp(new), signed.isValid(for: requirement), signed.identifier == identifier
        else { return .notHers }
        return signed.version.flatMap(AppVersion.init) == version ? nil : .wrongVersion
    }
}

struct SignedApp {
    static let everything = SecCSFlags(
        rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate | kSecCSRestrictSymlinks | kSecCSRestrictSidebandData | kSecCSRestrictToAppLike)

    let code: SecStaticCode

    init?(_ place: URL) {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(place as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        self.code = code
    }

    func isValid(for requirement: SecRequirement, _ checks: SecCSFlags = everything) -> Bool { SecStaticCodeCheckValidity(code, checks, requirement) == errSecSuccess }

    private var facts: [String: Any] {
        var facts: CFDictionary?
        return SecCodeCopySigningInformation(code, [], &facts) == errSecSuccess ? facts as? [String: Any] ?? [:] : [:]
    }

    private var list: [String: Any] { facts[kSecCodeInfoPList as String] as? [String: Any] ?? [:] }

    var version: String? { list["CFBundleShortVersionString"] as? String }

    var identifier: String? {
        let signed = facts[kSecCodeInfoIdentifier as String] as? String
        return signed == list["CFBundleIdentifier"] as? String ? signed : nil
    }

    static func keepsToItself(_ app: URL) -> Bool {
        let files = FileManager.default
        guard (try? files.attributesOfItem(atPath: app.path))?[.type] as? FileAttributeType == .typeDirectory, let inside = files.enumerator(atPath: app.path) else { return false }
        while let item = inside.nextObject() as? String {
            switch inside.fileAttributes?[.type] as? FileAttributeType {
            case .typeDirectory, .typeRegular: continue
            case .typeSymbolicLink:
                guard let next = try? files.destinationOfSymbolicLink(atPath: app.appending(path: item).path), !next.hasPrefix("/") else { return false }
                let steps = next.split(separator: "/"), up = steps.prefix { $0 == ".." }.count
                guard up < item.split(separator: "/").count, !steps.dropFirst(up).contains("..") else { return false }
            default: return false
            }
        }
        return true
    }
}
