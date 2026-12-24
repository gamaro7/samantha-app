import CryptoKit
import Foundation
import Testing
@testable import SamanthaUpdate

@Suite struct ReleaseTests {
    private let sum = String(repeating: "a1", count: 32)

    private func read(
        _ tag: String = "v2.0.0", page: String = "https://github.com/someone/samantha/releases/tag/v2.0.0",
        file: String = "https://github.com/someone/samantha/releases/download/v2.0.0/Samantha.dmg", digest: String? = nil, size: Int = 9
    ) -> Release? {
        let answer = #"{"tag_name": "\#(tag)", "html_url": "\#(page)", "assets": [{"name": "Samantha.dmg", "size": \#(size), "digest": "\#(digest ?? "sha256:" + sum)", "browser_download_url": "\#(file)"}]}"#
        return Release.read(Data(answer.utf8), repository: "Someone/samantha")
    }

    @Test func theAnswerOfGitHubGivesTheFileItsSizeAndItsDigest() {
        let release = read()
        #expect(release?.version == "2.0.0" && release?.image?.bytes == 9 && release?.image?.sha256 == sum)
        #expect(release?.image?.source.absoluteString == "https://github.com/someone/samantha/releases/download/v2.0.0/Samantha.dmg")
    }

    @Test func aReleaseFromAnotherRepositoryIsRefused() {
        #expect(read(page: "https://github.com/another/samantha/releases/tag/v2.0.0") == nil)
        #expect(read(page: "https://github.com/someone/samantha-2/releases/tag/v2.0.0") == nil)
        #expect(read(page: "http://github.com/someone/samantha/releases/tag/v2.0.0") == nil)
    }

    @Test(arguments: [
        "https://github.com/another/samantha/releases/download/v2.0.0/Samantha.dmg", "https://github.com/someone/samantha/releases/download/v1.0.0/Samantha.dmg",
        "https://github.com/someone/samantha/releases/download/v2.0.0/../../../../../another/samantha/releases/download/v2.0.0/Samantha.dmg",
        "http://github.com/someone/samantha/releases/download/v2.0.0/Samantha.dmg", "https://example.com/Samantha.dmg",
    ]) func aFileFromAnywhereElseIsNeverFetched(file: String) {
        #expect(read(file: file) != nil && read(file: file)?.image == nil)
    }

    @Test func aFileWithoutAUsableDigestIsNeverFetched() {
        #expect(read(digest: "")?.image == nil && read(digest: "md5:" + sum)?.image == nil && read(digest: "sha256:a1")?.image == nil && read(size: 0)?.image == nil)
        #expect(Release.read(Data(#"{"tag_name": "v2.0.0", "html_url": "https://github.com/someone/samantha/releases/tag/v2.0.0"}"#.utf8), repository: "someone/samantha")?.image == nil)
    }

    @Test func aStrangeVersionIsNoRelease() { #expect(read("latest") == nil && read("v2.0-beta") == nil && read("") == nil) }

    @Test func theReleaseCertificateIsTheOneInTheRepository() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let lines = try String(contentsOf: root.appending(path: "Support/release-certificate.pem"), encoding: .utf8).split(separator: "\n").filter { !$0.hasPrefix("-") }
        let certificate = try #require(Data(base64Encoded: lines.joined()))
        #expect(Insecure.SHA1.hash(data: certificate).map { String(format: "%02x", $0) }.joined() == InstalledApp.releaseCertificate)
    }

    @Test func onlyGitHubMaySendTheFile() {
        func isAllowed(_ next: String) -> Bool { Updater.isGitHubs(URL(string: next)!) }
        #expect(isAllowed("https://release-assets.githubusercontent.com/file") && isAllowed("https://github.com/file"))
        #expect(!isAllowed("http://release-assets.githubusercontent.com/file") && !isAllowed("https://githubusercontent.com.example.com/file"))
        #expect(!isAllowed("https://examplegithubusercontent.com/file") && !isAllowed("https://example.com/github.com") && !isAllowed("file:///etc/hosts"))
    }
}
