import Foundation
import SamanthaCore
import SamanthaRemote

final class HelperProcess: @unchecked Sendable {
    private let process = Process(), input = Pipe(), output = Pipe()
    private var iterator: AsyncStream<HelperWire.Event>.Iterator
    var pid: Int32 { process.processIdentifier }
    var isRunning: Bool { process.isRunning }

    init(_ file: URL, echo: Bool) throws {
        process.executableURL = file
        process.standardInput = input
        process.standardOutput = output
        let (events, continuation) = AsyncStream<HelperWire.Event>.makeStream()
        iterator = events.makeAsyncIterator()
        try process.run()
        let handle = output.fileHandleForReading
        Task { [weak self] in
            for try await line in handle.bytes.lines {
                guard let event = try? JSONDecoder().decode(HelperWire.Event.self, from: Data(line.utf8)) else { continue }
                if echo, let heard = event.heard { self?.answer(heard) } else { continuation.yield(event) }
            }
            continuation.finish()
        }
    }

    func send(_ command: HelperWire.Command) {
        guard let line = HelperWire.line(command) else { return }
        try? input.fileHandleForWriting.write(contentsOf: line)
    }

    @discardableResult
    func next(seconds: Int = 20, _ wanted: @Sendable (HelperWire.Event) -> Bool) async throws -> HelperWire.Event {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            guard let event = await iterator.next() else { throw BenchError("the helper stopped") }
            if wanted(event) { return event }
        }
        throw BenchError("the helper didn't answer in \(seconds) s")
    }

    func services(atLeast count: Int, seconds: Int) async throws -> Int {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            send(.init(status: true))
            if let status = try await next(seconds: 5, { $0.status != nil }).status, status.services >= count { return status.services }
            try await Task.sleep(for: .milliseconds(300))
        }
        throw BenchError("no introduction service reached in \(seconds) s")
    }

    private func answer(_ heard: HelperWire.Message) {
        guard let text = heard.text else { return }
        if text == "trust" { send(.init(trust: heard.link)) }
        if text.hasPrefix("ping") { send(.init(send: .init(link: heard.link, text: text))) }
        if text == "picture" { send(.init(send: .init(link: heard.link, kind: HelperWire.Message.picture, data: Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })))) }
    }

    func stop() { end(process) }
}

private func processes(in folder: URL) -> [Int32] {
    shell("/usr/bin/pgrep", ["-f", folder.pathComponents.suffix(2).joined(separator: "/")]).split(separator: "\n").compactMap { Int32($0) }.filter { $0 != getpid() }
}

func endAll(in folder: URL) {
    for pid in processes(in: folder) { kill(pid, SIGKILL) }
    for _ in 0..<30 where !processes(in: folder).isEmpty { usleep(100_000) }
}

func end(_ process: Process) {
    guard process.isRunning else { return }
    process.terminate()
    for _ in 0..<30 where process.isRunning { usleep(100_000) }
    if process.isRunning { kill(process.processIdentifier, SIGKILL) }
}

func serveDocs(of repo: URL, on port: Int) async throws -> Process {
    let server = Process()
    server.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
    server.arguments = ["-m", "http.server", String(port), "--bind", "127.0.0.1", "--directory", repo.appending(path: "docs").path]
    server.standardOutput = FileHandle.nullDevice
    server.standardError = FileHandle.nullDevice
    try server.run()
    try await Task.sleep(for: .seconds(1))
    return server
}

final class ChromePhone: @unchecked Sendable {
    private let process = Process(), folder: URL
    private var socket: URLSessionWebSocketTask?
    private var number = 0

    init(page: String?, address: String?, folder: URL, microphone: URL? = nil) async throws {
        self.folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "phone.html")
        try page?.write(to: file, atomically: true, encoding: .utf8)
        let start = address ?? file.absoluteString
        process.executableURL = URL(fileURLWithPath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
        let fakeMicrophone = microphone.map { ["--use-fake-ui-for-media-stream", "--use-fake-device-for-media-stream", "--disable-features=AudioServiceSandbox", "--use-file-for-fake-audio-capture=\($0.path)"] } ?? []
        process.arguments = ["--headless=new", "--mute-audio", "--remote-debugging-port=0", "--user-data-dir=\(folder.appending(path: "profile").path)", "--no-first-run", "--no-default-browser-check"] + fakeMicrophone + [start]
        process.standardError = FileHandle.nullDevice
        try process.run()
        let portFile = folder.appending(path: "profile/DevToolsActivePort")
        for _ in 0..<100 where !FileManager.default.fileExists(atPath: portFile.path) { try await Task.sleep(for: .milliseconds(100)) }
        guard let port = try String(contentsOf: portFile, encoding: .utf8).split(separator: "\n").first else { throw BenchError("Chrome gave no port") }
        for _ in 0..<50 {
            let (data, _) = try await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)/json/list")!)
            let targets = (try JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
            if let page = targets.first(where: { $0["type"] as? String == "page" && ($0["url"] as? String)?.hasPrefix(String(start.prefix(24))) == true }),
                let address = page["webSocketDebuggerUrl"] as? String
            {
                socket = URLSession.shared.webSocketTask(with: URL(string: address)!)
                socket?.maximumMessageSize = 16 << 20
                socket?.resume()
                try await when("document.readyState === 'complete'")
                return
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw BenchError("Chrome didn't open the page")
    }

    func evaluate(_ expression: String) async throws -> [String: Any] {
        let reply = try await command("Runtime.evaluate", ["expression": expression, "awaitPromise": true, "returnByValue": true])
        if let thrown = reply["exceptionDetails"] { throw BenchError("the page threw: \(thrown)") }
        return (reply["result"] as? [String: Any])?["value"] as? [String: Any] ?? [:]
    }

    func command(_ method: String, _ params: [String: Any]) async throws -> [String: Any] {
        number += 1
        let id = number
        let request: [String: Any] = ["id": id, "method": method, "params": params]
        try await socket?.send(.string(String(decoding: try JSONSerialization.data(withJSONObject: request), as: UTF8.self)))
        while let message = try await socket?.receive() {
            guard case .string(let text) = message, let reply = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], reply["id"] as? Int == id else { continue }
            if let error = reply["error"] { throw BenchError("Chrome refused \(method): \(error)") }
            return reply["result"] as? [String: Any] ?? [:]
        }
        throw BenchError("Chrome closed")
    }

    func reload(running script: String) async throws {
        _ = try await command("Page.enable", [:])
        _ = try await command("Page.addScriptToEvaluateOnNewDocument", ["source": script + "\nwindow.isPrepared = true"])
        _ = try await command("Page.reload", [:])
        try await when("window.isPrepared && document.readyState === 'complete'")
    }

    func addPasskeys() async throws {
        _ = try await command("WebAuthn.enable", [:])
        _ = try await command("WebAuthn.addVirtualAuthenticator", ["options": ["protocol": "ctap2", "ctap2Version": "ctap2_1", "transport": "internal", "hasResidentKey": true, "hasUserVerification": true, "isUserVerified": true, "automaticPresenceSimulation": true, "hasPrf": true]])
    }

    func when(_ test: String, seconds: Int = 30) async throws {
        for _ in 0..<(seconds * 10) {
            if try await evaluate("(() => ({ok: !!(\(test))}))()")["ok"] as? Bool == true { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw BenchError("the page never showed \(test): \(try await evaluate("({text: document.body.innerText.slice(0, 300)})")["text"] ?? "")")
    }

    func click(_ selector: String) async throws {
        try await when("document.querySelector('\(selector)')")
        let box = try await evaluate("(() => { const e = document.querySelector('\(selector)'); e.scrollIntoView({block: 'center'}); const r = e.getBoundingClientRect(); return {x: r.x + r.width / 2, y: r.y + r.height / 2} })()")
        for type in ["mousePressed", "mouseReleased"] {
            _ = try await command("Input.dispatchMouseEvent", ["type": type, "x": box["x"] ?? 0, "y": box["y"] ?? 0, "button": "left", "clickCount": 1])
        }
    }

    func shoot(_ name: String, to folder: String, isDark: Bool = false, isWide: Bool = false) async throws {
        guard !folder.isEmpty else { return }
        let pictures = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
        try await picture(isDark: isDark, isWide: isWide).write(to: pictures.appending(path: "\(name).png"))
    }

    func picture(isDark: Bool, isWide: Bool, clip: [String: Any]? = nil) async throws -> Data {
        _ = try await command("Emulation.setDeviceMetricsOverride", ["width": isWide ? 1_280 : 390, "height": isWide ? 800 : 844, "deviceScaleFactor": 2, "mobile": !isWide])
        _ = try await command("Emulation.setEmulatedMedia", ["features": [["name": "prefers-color-scheme", "value": isDark ? "dark" : "light"]]])
        try await Task.sleep(for: .milliseconds(500))
        let shot = try await command("Page.captureScreenshot", ["format": "png"].merging(clip.map { ["clip": $0] } ?? [:]) { $1 })
        guard let data = (shot["data"] as? String).flatMap({ Data(base64Encoded: $0) }) else { throw BenchError("Chrome gave no picture") }
        return data
    }

    func freeze(_ on: Bool) { for pid in processes(in: folder) { kill(pid, on ? SIGSTOP : SIGCONT) } }

    func stop() {
        socket?.cancel()
        end(process)
    }
}

func shell(_ tool: String, _ arguments: [String]) -> String {
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = arguments
    process.standardOutput = pipe
    try? process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(decoding: data, as: UTF8.self)
}
