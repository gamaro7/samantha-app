import CoreGraphics
import CoreText
import Foundation
import ImageIO
import SamanthaCore
import UniformTypeIdentifiers

public enum LocalTrial {
    public enum Problem: Error, Equatable, Sendable {
        case noServer, noModels, missingModel, failedToLoad, cloudOff, cannotSee, toolsRefused, toolsIgnored
        case contextTooSmall(Int?), contextUnknown
        case misread(word: String, answer: String)
        case answered(String)
    }

    public struct Passed: Sendable {
        public let read: Int?, sent: Int
        public var context: Int?
    }

    static let words = ["PELICAN", "LANTERN", "MARIGOLD", "HARBOR", "VELVET", "CINNAMON", "GLACIER", "MEADOW", "TRUMPET", "PEBBLE", "ORCHID", "WALNUT"]
    static let request = "Type the code word from the sticker into the search field."
    static let screen = {
        var screen = Snapshot(app: "Notes", window: "Shopping list", controls: [
            .init(1, "text field", "Search"), .init(2, "list", "Notes", value: "Groceries, Trip ideas, Books to read"),
            .init(3, "text area", "Note", value: "Shopping list for Saturday\nMilk, eggs, bread and a jar of honey"), .init(4, "image", "Sticker"),
        ])
        screen.imageSize = (width, height)
        return screen
    }()
    static let (width, height) = (ScreenMap.longEdge, ScreenMap.longEdge * 10 / 16)

    public static func models(at server: URL) async throws -> [String] {
        try await models(at: server, events: EventStream(silence: 10))
    }

    static func models(at server: URL, events: EventStream) async throws -> [String] {
        let listed: [String]
        do {
            let data = try await events.check(URLRequest(url: server.appending(path: "models")), failure: CompatibleBrain.failure)
            let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            listed = (reply?["data"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }.sorted()
        } catch BrainError.failed(let status, let message) {
            throw Problem.answered(message.isEmpty ? "error \(status)" : message)
        } catch is BrainError {
            throw Problem.noServer
        }
        guard !listed.isEmpty else { throw Problem.noModels }
        return listed
    }

    public static func billions(of model: LocalModel) async -> Double? {
        await billions(of: model, events: EventStream(silence: 10))
    }

    static func billions(of model: LocalModel, events: EventStream) async -> Double? {
        let details = try? await shown(model, events)["details"] as? [String: Any]
        return (details?["parameter_size"] as? String).flatMap(billions(in:)) ?? billions(in: model.name)
    }

    public static func context(of model: LocalModel) async -> Int? {
        await context(of: model, events: EventStream(silence: 10))
    }

    static func context(of model: LocalModel, events: EventStream) async -> Int? {
        func read(_ path: String) async -> [String: Any]? { try? await reply(path, of: model, events) }
        let loaded = await read("api/ps")?["models"] as? [[String: Any]] ?? []
        let names = [model.name, model.name + ":latest"]
        if let ollama = loaded.first(where: { names.contains($0["name"] as? String ?? "") })?["context_length"] as? Int { return ollama }
        if let studio = await read("api/v0/models/\(model.name)")?["loaded_context_length"] as? Int { return studio }
        return (await read("props")?["default_generation_settings"] as? [String: Any])?["n_ctx"] as? Int
    }

    public static func levels(of model: LocalModel) async -> [String]? {
        await levels(of: model, events: EventStream(silence: 10))
    }

    static func levels(of model: LocalModel, events: EventStream) async -> [String]? {
        func answered(_ read: () async throws -> [String: Any]) async throws -> [String: Any] {
            do { return try await read() } catch BrainError.failed, BrainError.keyRejected { return [:] }
        }
        guard let ollama = try? await answered({ try await shown(model, events) }) else { return nil }
        if let thinking = ollama["thinking"] as? [String: Any] { return levels(in: thinking["values"] as? [Any] ?? []) }
        guard let studio = try? await answered({ try await reply("api/v1/models", of: model, events) }) else { return nil }
        let listed = (studio["models"] as? [[String: Any]])?.first { $0["key"] as? String == model.name || instances(of: $0).contains(model.name) }
        let reasoning = (listed?["capabilities"] as? [String: Any])?["reasoning"] as? [String: Any]
        return levels(in: reasoning?["allowed_options"] as? [Any] ?? [])
    }

    private static func instances(of listed: [String: Any]) -> [String] {
        (listed["loaded_instances"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
    }

    private static func levels(in values: [Any]) -> [String] {
        let names = values.compactMap { $0 as? String }, levels = names.filter { !["off", "none", LocalModel.on].contains($0) }
        guard levels.isEmpty else { return levels }
        return names.contains(LocalModel.on) || values.contains { $0 as? Bool == true } ? [LocalModel.on] : []
    }

    private static func shown(_ model: LocalModel, _ events: EventStream) async throws -> [String: Any] {
        try await reply("api/show", ["model": model.name], of: model, events)
    }

    private static func reply(_ path: String, _ body: [String: Any]? = nil, of model: LocalModel, _ events: EventStream) async throws -> [String: Any] {
        let data = try await events.check(EventStream.request(root(of: model).appending(path: path), body, key: nil), failure: CompatibleBrain.failure)
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    static func check(context: Int?) throws {
        guard let context else { throw Problem.contextUnknown }
        if context < LocalModel.leastContext { throw Problem.contextTooSmall(context) }
    }

    private static func root(of model: LocalModel) -> URL {
        model.server.lastPathComponent == "v1" ? model.server.deletingLastPathComponent() : model.server
    }

    static func billions(in text: String) -> Double? {
        text.matches(of: /(?:^|[^\d.])(\d+(?:\.\d+)?)([bBmM])(?![A-Za-z0-9])/).compactMap { match in
            Double(match.output.1).map { "mM".contains(match.output.2) ? $0 / 1_000 : $0 }
        }.max()
    }

    @discardableResult
    public static func run(_ model: LocalModel) async throws -> Passed {
        _ = try await models(at: model.server)
        var passed = try await run(CompatibleBrain(.local(model), key: nil, temperature: 0), word: words.randomElement()!, isCloud: model.isCloud)
        passed.context = await context(of: model)
        try check(context: passed.context)
        return passed
    }

    static func run(_ brain: CompatibleBrain, word: String, isCloud: Bool = false) async throws -> Passed {
        let input = TurnInput(instructions: Instructions.rules, text: Snapshot.turn(request, on: screen.text), screenshot: .init(jpeg: try picture(showing: word)), tools: .mac)
        var reader = CommandStream(), heard: [CommandStream.Event] = [], read: Int?
        do {
            for try await event in brain.turn(input) {
                switch event {
                case .text(let text): heard += reader.add(text)
                case .usage(let usage): read = usage.input
                case .refused(let refusal): heard.append(.refused(refusal))
                case .thinking: break
                }
            }
        } catch let error as BrainError {
            throw problem(error, isCloud: isCloud)
        }
        heard += reader.finish()
        let sent = size(of: input)
        if let read, Double(read) < 0.75 * Double(sent) { throw Problem.contextTooSmall(nil) }
        try judge(heard, word: word)
        return Passed(read: read, sent: sent)
    }

    static func judge(_ heard: [CommandStream.Event], word: String) throws {
        func names(_ text: String) -> Bool { text.uppercased().split { !$0.isLetter }.contains { $0 == word } }
        let typed = heard.compactMap { if case .action(.type(_, let text)) = $0 { text } else { nil } }
        let said = heard.compactMap {
            switch $0 {
            case .sentence(let words), .action(.done(let words)), .action(.say(let words)): words
            default: nil
            }
        }
        if typed.contains(where: names) { return }
        if said.contains(where: names) { throw Problem.toolsIgnored }
        throw Problem.misread(word: word, answer: typed.first ?? said.first ?? "")
    }

    static func problem(_ error: BrainError, isCloud: Bool = false) -> Problem {
        switch error {
        case .failed(let status, let message):
            let said = message.lowercased()
            if said.contains("cloud") { return .cloudOff }
            if status == 404 || said.contains("not found") { return .missingModel }
            if ["multimodal", "image", "vision"].contains(where: said.contains) { return .cannotSee }
            if said.contains("tool") { return .toolsRefused }
            if said.contains("context") { return .contextTooSmall(nil) }
            return .answered(message.isEmpty ? "error \(status)" : message)
        case .offline: return .noServer
        case .unavailable: return .failedToLoad
        case .keyRejected: return isCloud ? .cloudOff : .answered("It asks for an API key.")
        default: return .answered("It stopped before it finished answering.")
        }
    }

    static func size(of input: TurnInput) -> Int {
        let tools = (try? JSONSerialization.data(withJSONObject: Tools.compatible(input.tools ?? .mac)))?.count ?? 0
        return Usage(brokenOff: input, after: 0).input + tools / 4
    }

    static func picture(showing word: String) throws -> Data {
        let drawingFailed = Problem.answered("The test picture couldn’t be drawn.")
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw drawingFailed }
        func fill(_ gray: CGFloat, _ box: CGRect) {
            context.setFillColor(gray: gray, alpha: 1)
            context.fill(CGRect(x: box.minX, y: CGFloat(height) - box.maxY, width: box.width, height: box.height))
        }
        func write(_ text: String, size: CGFloat, x: CGFloat, y: CGFloat) {
            let font = CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
            context.textPosition = CGPoint(x: x, y: CGFloat(height) - y)
            CTLineDraw(line, context)
        }
        fill(0.96, CGRect(x: 0, y: 0, width: width, height: height))
        fill(0.86, CGRect(x: 0, y: 0, width: width, height: 34))
        write("Notes     File     Edit     View", size: 15, x: 16, y: 23)
        fill(0.92, CGRect(x: 0, y: 34, width: 300, height: height - 34))
        fill(1, CGRect(x: 16, y: 50, width: 268, height: 34))
        write("Search", size: 16, x: 28, y: 73)
        for (index, title) in ["Groceries", "Trip ideas", "Books to read"].enumerated() { write(title, size: 17, x: 24, y: 120 + CGFloat(index) * 44) }
        write("Shopping list for Saturday", size: 28, x: 360, y: 120)
        write("Milk, eggs, bread and a jar of honey", size: 20, x: 360, y: 170)
        fill(0.82, CGRect(x: 360, y: 230, width: 560, height: 150))
        write("Sticker", size: 16, x: 384, y: 262)
        write("The code word is \(word)", size: 36, x: 384, y: 330)
        guard let image = context.makeImage() else { throw drawingFailed }
        let data = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { throw drawingFailed }
        CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.7] as CFDictionary)
        guard CGImageDestinationFinalize(file) else { throw drawingFailed }
        return data as Data
    }
}
