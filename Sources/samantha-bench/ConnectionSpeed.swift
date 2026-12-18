import Foundation
import SamanthaCore

enum ConnectionSpeed {
    static func show(_ options: Options) async {
        guard let server = Connections.server(options) else { return }
        print("Connection: \(await roundTrip(to: server)). \(await capacity())")
    }

    static func roundTrip(to server: URL) async -> String {
        let session = URLSession(configuration: .ephemeral)
        let name = server.host() ?? server.absoluteString
        var times = Timings()
        for attempt in 0..<6 {
            let start = ContinuousClock.now
            guard (try? await session.data(from: server)) != nil else { return "\(name) can't be reached" }
            if attempt > 0 { times.add(start.millisecondsToNow) }
        }
        return String(format: "round trip to %@ typical %.0f ms, worst %.0f ms", name, times.typical, times.worst)
    }

    static func capacity() async -> String { await Task.detached(operation: measuredCapacity).value }

    private static func measuredCapacity() -> String {
        let tool = Process(), output = Pipe()
        tool.executableURL = URL(filePath: "/usr/bin/networkQuality")
        tool.arguments = ["-c", "-M", "15"]
        tool.standardOutput = output
        tool.standardError = FileHandle.nullDevice
        guard (try? tool.run()) != nil else { return "Speed not measured" }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        tool.waitUntilExit()
        guard let measured = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let down = measured["dl_throughput"] as? Double, let up = measured["ul_throughput"] as? Double
        else { return "Speed not measured" }
        return String(format: "Download %.0f Mbit/s, upload %.0f Mbit/s", down / 1e6, up / 1e6)
    }
}
