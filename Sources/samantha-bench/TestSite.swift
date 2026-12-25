import Foundation
import Network
import Synchronization

final class TestSite: Sendable {
    struct Trace: Decodable { let wide: Double, tall: Double, at: [[Double]] }

    private struct Visits { var loads: [String: Int] = [:], held: [NWConnection] = [], traces: [Trace] = [] }

    private let listener: NWListener, visits = Mutex(Visits())
    var address: String { "http://localhost:\(listener.port?.rawValue ?? 0)" }

    init() async throws {
        let options = NWParameters.tcp
        options.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: options)
        listener.newConnectionHandler = { [weak self] in self?.answer($0) }
        listener.start(queue: .global(qos: .userInitiated))
        for _ in 0..<100 where (listener.port?.rawValue ?? 0) == 0 { try await Task.sleep(for: .milliseconds(20)) }
        guard listener.port?.rawValue ?? 0 > 0 else { throw BenchError("The test site didn't start") }
    }

    func loads(of path: String) -> Int { visits.withLock { $0.loads[path] ?? 0 } }

    func takeTraces() -> [Trace] {
        visits.withLock { visits in
            defer { visits.traces = [] }
            return visits.traces
        }
    }

    func close() {
        listener.cancel()
        visits.withLock { visits in
            visits.held.forEach { $0.cancel() }
            visits.held = []
        }
    }

    private func answer(_ connection: NWConnection) {
        connection.start(queue: .global(qos: .userInitiated))
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, _, _ in
            guard let self, let line = data.map({ String(decoding: $0, as: UTF8.self) })?.split(separator: "\r\n").first else { return connection.cancel() }
            let path = String(line.split(separator: " ").dropFirst().first ?? "/")
            if path == "/trace" { return collect(data!, on: connection) }
            let load = visits.withLock { visits in
                visits.loads[path, default: 0] += 1
                return visits.loads[path]!
            }
            reply(to: path, isFirst: load == 1, on: connection)
        }
    }

    private func collect(_ data: Data, on connection: NWConnection) {
        if let start = data.range(of: Data("\r\n\r\n".utf8))?.upperBound, let trace = try? JSONDecoder().decode(Trace.self, from: data[start...]) {
            visits.withLock { $0.traces.append(trace) }
            return send("ok", on: connection)
        }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1_000_000) { [weak self] more, _, isOver, _ in
            guard let more, !isOver || !more.isEmpty else { return connection.cancel() }
            self?.collect(data + more, on: connection)
        }
    }

    private func reply(to path: String, isFirst: Bool, on connection: NWConnection) {
        let words = (1...8).map { "<p style='height:70px;margin:8px;color:white;background:hsl(\($0 * 40) 60% 35%)'>Part \($0) of a page that has come at last</p>" }.joined()
        let page = "<!doctype html><title>Page \(path)</title><h1>This is \(path)</h1>" + words
        switch path.split(separator: "/").first {
        case "silent" where isFirst, "never": hold(connection)
        case "shell" where isFirst: send("<!doctype html><title>Loading</title><body></body>", on: connection)
        case "script" where isFirst: send("<!doctype html><title>Loading</title><body><script src=/never></script>" + words, on: connection)
        case "long": send(Self.long(isBox: false), on: connection)
        case "box": send(Self.long(isBox: true), on: connection)
        case "zoom": send("<!doctype html><title>Zoom</title><p id=at></p><script>const full=innerWidth,show=()=>at.textContent='Zoomed to '+Math.round(full/innerWidth*100);onresize=show;show()</script>", on: connection)
        case "link": send(Self.link(to: "/late/\(path.split(separator: "/").last ?? "")"), on: connection)
        case "download": send(Self.link(to: "/file"), on: connection)
        case "count": send(Self.link(to: "/late", "onclick='event.preventDefault();number.textContent++'"), on: connection)
        case "chat": send(Self.chat(with: path.split(separator: "/").last.map { String($0).replacing(",", with: ", ") } ?? ""), on: connection)
        case "form": send(Self.form(to: path.dropFirst("/form".count)), on: connection)
        case "soon": DispatchQueue.global().asyncAfter(deadline: .now() + 2) { self.send(page, on: connection) }
        case "late": DispatchQueue.global().asyncAfter(deadline: .now() + 6) { self.send(page, on: connection) }
        case "file": send("a file", as: "application/octet-stream\r\nContent-Disposition: attachment; filename=samantha-test.bin", on: connection)
        default: send(page, on: connection)
        }
    }

    private static func chat(with people: String) -> String {
        "<!doctype html><title>Chat</title><h1>\(people)</h1><p>Are you close?</p><p id=sent></p><div id=box contenteditable role=textbox aria-label='Type a message to \(people)' "
            + "style='padding:8px;border:1px solid'></div><button onclick='sent.textContent=`Sent: `+box.textContent;box.textContent=``'>Send</button>"
    }

    private static func form(to address: Substring) -> String {
        """
        <!doctype html><title>Library</title><h1>Library</h1>
        <form action='\(address)' onsubmit="ideas.hidden = true; go.textContent = 'Searching'"><input name=q aria-label='Book title' oninput='ideas.hidden = false'><button id=go>Go!</button></form>
        <ul id=ideas hidden><li>whales of the north<li>whales and dolphins<li>whales for children<li>whales at night</ul>
        <button>Copy the address</button> <button onclick='number.textContent++'>Add one</button> <b id=number>1</b>
        """
    }

    private static func link(to address: String, _ extra: String = "") -> String {
        "<!doctype html><title>Links</title><h1>Reports</h1><p><a href='\(address)' \(extra)>Read the report</a> <b id=number>1</b>"
    }

    private static func long(isBox: Bool) -> String {
        let card = "<span style='display:block;width:640px;height:120px;overflow:hidden;background:#0003'>\((1...9).map { "Line \($0) of a card that shows only a few of its lines<br>" }.joined())</span>"
        let parts = (1...60).map { "<p style='height:180px;width:4000px;margin:10px;color:white;background:hsl(\($0 * 23) 60% 35%)'>Part \($0) of 60\(card)</p>" }.joined()
        let box = "<div id=box style='height:500px;width:700px;overflow:auto'>\(parts)</div>"
        return "<!doctype html><title>Long page</title><body>\(isBox ? box : parts)</body><script>\(watching)</script>"
    }

    private static let watching = """
        let at=[],idle
        addEventListener('scroll',()=>{
          const b=document.getElementById('box')||document.scrollingElement
          at.push([performance.now(),b.scrollLeft,b.scrollTop])
          clearTimeout(idle)
          idle=setTimeout(()=>{fetch('/trace',{method:'POST',body:JSON.stringify({wide:b.scrollWidth-b.clientWidth,tall:b.scrollHeight-b.clientHeight,at})});at=[]},500)
        },true)
        """

    private func hold(_ connection: NWConnection) { visits.withLock { $0.held.append(connection) } }

    private func send(_ body: String, as kind: String = "text/html", on connection: NWConnection) {
        connection.send(content: Data((Self.head(kind, length: body.utf8.count) + body).utf8), completion: .contentProcessed { _ in connection.cancel() })
    }

    private static func head(_ kind: String, length: Int) -> String {
        "HTTP/1.1 200 OK\r\nContent-Type: \(kind)\r\nContent-Length: \(length)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
    }
}
