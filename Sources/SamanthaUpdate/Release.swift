import Foundation
import SamanthaCore

package struct Release: Equatable, Sendable {
    package struct Image: Equatable, Sendable { package let source: URL, bytes: Int, sha256: String }

    static let imageName = "Samantha.dmg"

    package let version: String, page: URL, image: Image?

    package init(version: String, page: URL, image: Image?) { (self.version, self.page, self.image) = (version, page, image) }

    package static func read(_ answer: Data, repository: String) -> Release? {
        struct Answer: Decodable {
            struct File: Decodable { let name: String, size: Int, digest: String?, browser_download_url: URL }
            let tag_name: String, html_url: URL, assets: [File]?
        }
        let home = "https://github.com/\(repository)/releases/".lowercased()
        guard let release = try? JSONDecoder().decode(Answer.self, from: answer), AppVersion(release.tag_name) != nil, release.html_url.absoluteString.lowercased().hasPrefix(home)
        else { return nil }
        let image = release.assets?.first { $0.name == imageName }.flatMap { file -> Image? in
            guard file.browser_download_url.absoluteString.lowercased() == home + "download/\(release.tag_name)/\(imageName)".lowercased(), file.size > 0,
                let sum = file.digest?.wholeMatch(of: /sha256:([0-9a-f]{64})/)?.1
            else { return nil }
            return Image(source: file.browser_download_url, bytes: file.size, sha256: String(sum))
        }
        return Release(version: String(release.tag_name.drop { $0 == "v" }), page: release.html_url, image: image)
    }
}
