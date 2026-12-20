import Foundation
import SamanthaCore

enum RequestsBench {
    static func run(_ options: Options) throws {
        let folder = Samantha.folder.appending(path: "History")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "jsonl" }.sorted { $0.path < $1.path }
        var orders = 0, questions: [String] = []
        let showsAll = options.string("show", "") == "all"
        for file in files {
            for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
                guard let moment = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any], moment["kind"] as? String == "you",
                    moment["detail"] as? String != "Typed", let said = moment["text"] as? String
                else { continue }
                let onlyAsks = RequestKind.onlyAsks(said)
                if onlyAsks { questions.append(said) } else { orders += 1 }
                if showsAll { print("\(onlyAsks ? "question" : "order   ")  \(said)") }
            }
        }
        if !showsAll { questions.forEach { print("question  \($0)") } }
        print("\n\(orders + questions.count) spoken requests in \(files.count) days: \(orders) orders, \(questions.count) only asking")
    }
}
