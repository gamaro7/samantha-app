import Foundation
import SamanthaCore

package struct ModelFile: Sendable {
    package let path: String
    package let bytes: Int
    let sha256: String
}

package struct ModelFolder: Sendable {
    package let name: String
    let source: URL
    package let files: [ModelFile]

    init(name: String, repository: String, commit: String, path: String = "", table: String) {
        self.name = name
        source = URL(string: "https://huggingface.co/\(repository)/resolve/\(commit)/\(path)")!
        files = table.split(separator: "\n").map { line in
            let parts = line.split(separator: " ", maxSplits: 2)
            return ModelFile(path: String(parts[2]), bytes: Int(parts[0])!, sha256: String(parts[1]))
        }
    }

    package func missing(in root: URL, deep: Bool = false) -> [ModelFile] {
        let folder = root.appending(path: name)
        return files.filter { file in
            if let end = file.path.range(of: ".mlpackage/") {
                let compiled = folder.appending(path: file.path[..<end.lowerBound] + ".mlmodelc/coremldata.bin")
                if FileManager.default.fileExists(atPath: compiled.path) { return false }
            }
            let place = folder.appending(path: file.path)
            let size = (try? FileManager.default.attributesOfItem(atPath: place.path)[.size] as? Int) ?? -1
            return size != file.bytes || (deep && Download.checksum(place) != file.sha256)
        }
    }
}
