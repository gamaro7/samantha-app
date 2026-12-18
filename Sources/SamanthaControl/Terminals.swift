import Darwin
import Foundation

enum Terminals {
    static let apps: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.mitchellh.ghostty", "net.kovidgoyal.kitty", "org.alacritty",
        "com.github.wez.wezterm", "co.zeit.hyper",
    ]
    private static let editors: Set<String> = [
        "com.todesktop.230313mzl4w4u92", "com.microsoft.VSCode", "com.microsoft.VSCodeInsiders", "com.vscodium", "com.exafunction.windsurf", "dev.zed.Zed", "com.panic.Nova",
    ]
    static func isEditor(_ bundle: String) -> Bool { editors.contains(bundle) || bundle.hasPrefix("com.jetbrains.") }

    private struct Running { let pid: pid_t, parent: pid_t, group: pid_t, front: pid_t, terminal: dev_t, name: String }

    struct Tab: Equatable { let program: String, folder: String }

    static func program(under app: pid_t, title: String) -> String { program(titled: title, of: tabs(under: app)) }

    static func program(titled title: String, of tabs: [Tab]) -> String {
        if tabs.count == 1 { return tabs[0].program }
        let named = Set(tabs.map(\.program).filter { names($0, in: title) })
        guard named.count == 1, let program = named.first else { return "" }
        return tabs.contains { $0.program != program && names(program, in: $0.folder) } ? "" : program
    }

    static func names(_ program: String, in title: String) -> Bool {
        title.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "-" }.contains { $0.trimmingCharacters(in: .init(charactersIn: "-")) == program.lowercased() }
    }

    static func programs(under app: pid_t) -> [String] { tabs(under: app).map(\.program) }

    private static func tabs(under app: pid_t) -> [Tab] {
        let all = running(), children = Dictionary(grouping: all, by: \.parent)
        var under: [Running] = [], queue = [app]
        while let next = queue.popLast() {
            let found = children[next] ?? []
            under += found
            queue += found.map(\.pid)
        }
        return Dictionary(grouping: under.filter { $0.terminal != -1 && $0.group == $0.front }, by: \.terminal)
            .compactMap { _, group in group.first { $0.pid == $0.group }.map { Tab(program: startedAs($0.pid) ?? $0.name, folder: folder(of: $0.pid)) } }
    }

    static func folder(of pid: pid_t) -> String {
        var info = proc_vnodepathinfo()
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, Int32(MemoryLayout<proc_vnodepathinfo>.size)) > 0 else { return "" }
        let path = withUnsafeBytes(of: &info.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return path.split(separator: "/").last.map(String.init) ?? ""
    }

    private static let interpreters: Set<String> = ["node", "bun", "deno", "python", "ruby", "bash", "zsh", "sh"]

    static func startedAs(_ pid: pid_t) -> String? {
        var query = [CTL_KERN, KERN_PROCARGS2, pid], size = 0
        guard sysctl(&query, 3, nil, &size, nil, 0) == 0, size > 4 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&query, 3, &bytes, &size, nil, 0) == 0, size > 4 else { return nil }
        let count = bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        let afterPath = bytes[4..<size].drop { $0 != 0 }.drop { $0 == 0 }
        let arguments = afterPath.split(separator: 0, maxSplits: Int(max(count, 1)), omittingEmptySubsequences: false).prefix(Int(count)).map { String(decoding: $0, as: UTF8.self) }
        func last(_ path: String) -> String { path.split(separator: "/").last.map(String.init) ?? path }
        guard let first = arguments.first.map(last), !first.isEmpty else { return nil }
        if interpreters.contains(first.lowercased().trimmingCharacters(in: .init(charactersIn: "0123456789."))), !arguments.contains("-c"), let script = arguments.dropFirst().first(where: { !$0.hasPrefix("-") }) {
            return last(script).replacing(/\.(js|mjs|cjs|py|rb|ts|sh)$/, with: "")
        }
        return first.hasPrefix("-") ? String(first.dropFirst()) : first
    }

    private static func running() -> [Running] {
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_ALL], size = 0
        guard sysctl(&query, 3, nil, &size, nil, 0) == 0 else { return [] }
        size += size / 8
        var list = [kinfo_proc](repeating: kinfo_proc(), count: size / MemoryLayout<kinfo_proc>.stride)
        guard sysctl(&query, 3, &list, &size, nil, 0) == 0 else { return [] }
        return list.prefix(size / MemoryLayout<kinfo_proc>.stride).map { info in
            var info = info
            let name = withUnsafeBytes(of: &info.kp_proc.p_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            let e = info.kp_eproc
            return Running(
                pid: info.kp_proc.p_pid, parent: e.e_ppid, group: e.e_pgid, front: e.e_tpgid, terminal: e.e_tdev,
                name: name.hasPrefix("-") ? String(name.dropFirst()) : name)
        }
    }
}
