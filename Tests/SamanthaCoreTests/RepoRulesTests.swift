import Foundation
import Testing

@Suite struct RepoRulesTests {
    static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test func swiftHasNoComments() throws {
        var found: [String] = []
        for file in files(in: ["Sources", "Tests"], ending: ".swift") + [Self.root.appending(path: "Package.swift")] {
            let text = try String(contentsOf: file, encoding: .utf8)
            var finder = SwiftCommentFinder(text)
            finder.code(insideInterpolation: false)
            let isToolsVersion = { (offset: Int) in file.lastPathComponent == "Package.swift" && offset == 0 }
            for offset in finder.found where !isToolsVersion(offset) {
                found.append("\(name(of: file)):\(finder.line(of: offset))")
            }
        }
        #expect(found.isEmpty, "Comments in \(found.prefix(20).joined(separator: ", "))")
    }

    @Test func scriptsHaveNoComments() throws {
        let scripts = files(in: ["scripts"], ending: ".sh") + files(in: [".github/workflows"], ending: ".yml") + [Self.root.appending(path: "Makefile")]
        var found: [String] = []
        for file in scripts {
            let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false)
            for (number, line) in lines.enumerated() where !(number == 0 && line.hasPrefix("#!")) {
                if line.firstMatch(of: /(^|\s)#(\s|$)/) != nil {
                    found.append("\(name(of: file)):\(number + 1)")
                }
            }
        }
        for file in files(in: ["Support"], ending: ".plist") + files(in: ["Support"], ending: ".entitlements") {
            if try String(contentsOf: file, encoding: .utf8).contains("<!--") { found.append(name(of: file)) }
        }
        #expect(found.isEmpty, "Comments in \(found.joined(separator: ", "))")
    }

    @Test func findsEveryKindOfSwiftComment() {
        let text = """
            let a = "not // a comment" + #"nor /* this */"# + "\\("x" + "// inside")"
            let b = 1 // one
            /* two /* nested */ */
            let c = "url://host"
            """
        var finder = SwiftCommentFinder(text)
        finder.code(insideInterpolation: false)
        #expect(finder.found.map(finder.line(of:)) == [2, 3])
    }

    @Test func onlyTheProjectsOwnRepositoryPointsAtItsPageAndAForkAtItsOwn() throws {
        let holder = try #require(String(contentsOf: Self.root.appending(path: "LICENSE"), encoding: .utf8).firstMatch(of: /Copyright \(c\) \d+ (\S+)/)?.1)
        #expect(try page(of: "\(holder)/samantha-mac") == "https://samantha-mac.github.io/remote/")
        #expect(try page(of: "\(holder.uppercased())/samantha-mac") == "https://samantha-mac.github.io/remote/")
        #expect(try page(of: "Someone/samantha-mac") == "https://someone.github.io/samantha-mac/remote/")
        #expect(try page(of: "\(holder)2/Samantha.app") == "https://\(holder.lowercased())2.github.io/Samantha.app/remote/")
    }

    private func page(of repository: String) throws -> String {
        let script = Process(), output = Pipe()
        script.executableURL = Self.root.appending(path: "scripts/page.sh")
        script.arguments = [repository]
        script.standardOutput = output
        try script.run()
        script.waitUntilExit()
        return String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .newlines)
    }

    private func files(in folders: [String], ending: String) -> [URL] {
        folders.flatMap { folder -> [URL] in
            let enumerator = FileManager.default.enumerator(at: Self.root.appending(path: folder), includingPropertiesForKeys: nil)
            return (enumerator?.allObjects as? [URL] ?? []).filter { $0.lastPathComponent.hasSuffix(ending) }
        }
    }

    private func name(of file: URL) -> String { String(file.path.dropFirst(Self.root.path.count)) }
}

struct SwiftCommentFinder {
    let bytes: [UInt8]
    var index = 0
    var found: [Int] = []

    init(_ text: String) { bytes = Array(text.utf8) }

    func line(of offset: Int) -> Int { bytes[..<offset].filter { $0 == UInt8(ascii: "\n") }.count + 1 }

    private func has(_ text: String, at offset: Int) -> Bool {
        let pattern = Array(text.utf8)
        return offset >= 0 && offset + pattern.count <= bytes.count && Array(bytes[offset..<offset + pattern.count]) == pattern
    }

    private func hashes(at offset: Int) -> Int {
        var count = 0
        while offset + count < bytes.count, bytes[offset + count] == UInt8(ascii: "#") { count += 1 }
        return count
    }

    mutating func code(insideInterpolation: Bool) {
        var depth = 0
        while index < bytes.count {
            if has("//", at: index) {
                found.append(index)
                while index < bytes.count, bytes[index] != UInt8(ascii: "\n") { index += 1 }
            } else if has("/*", at: index) {
                found.append(index)
                index += 2
                var nesting = 1
                while index < bytes.count, nesting > 0 {
                    if has("/*", at: index) {
                        (nesting, index) = (nesting + 1, index + 2)
                    } else if has("*/", at: index) {
                        (nesting, index) = (nesting - 1, index + 2)
                    } else {
                        index += 1
                    }
                }
            } else if has("#/", at: index) {
                index += 2
                while index < bytes.count, !has("/#", at: index) { index += 1 }
                index += 2
            } else if bytes[index] == UInt8(ascii: "\"") || bytes[index] == UInt8(ascii: "#") && has("\"", at: index + hashes(at: index)) {
                string()
            } else {
                if insideInterpolation, bytes[index] == UInt8(ascii: "(") { depth += 1 }
                if insideInterpolation, bytes[index] == UInt8(ascii: ")") {
                    if depth == 0 {
                        index += 1
                        return
                    }
                    depth -= 1
                }
                index += 1
            }
        }
    }

    private mutating func string() {
        let count = hashes(at: index)
        index += count
        let isMultiline = has("\"\"\"", at: index)
        index += isMultiline ? 3 : 1
        let close = (isMultiline ? "\"\"\"" : "\"") + String(repeating: "#", count: count)
        let escape = "\\" + String(repeating: "#", count: count)
        while index < bytes.count {
            if has(close, at: index) {
                index += close.utf8.count
                return
            }
            if has(escape, at: index) {
                index += escape.utf8.count
                if index < bytes.count, bytes[index] == UInt8(ascii: "(") {
                    index += 1
                    code(insideInterpolation: true)
                } else {
                    index += 1
                }
            } else {
                index += 1
            }
        }
    }
}
