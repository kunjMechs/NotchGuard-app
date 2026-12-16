import AppKit
import GuardCore

/// Closes Chrome and Safari tabs whose site is on the NotchGuard blocklist, every 3 s.
/// The system-wide DNS/hosts block stays underneath; this only removes the tab itself.
final class TabGuard {
    static let shared = TabGuard()
    static let blocklistPath = "/Library/Application Support/NotchGuard/blocklist.txt"
    static let browsers = ["com.google.Chrome", "com.apple.Safari"]

    private let queue = DispatchQueue(label: "notchguard.tabguard")
    private var matcher: BlockMatcher?
    private var matcherLoadedAt = Date.distantPast
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            self?.queue.async { self?.sweep() }
        }
    }

    private func sweep() {
        if matcher == nil || Date().timeIntervalSince(matcherLoadedAt) > 3600 {
            guard let text = try? String(contentsOfFile: Self.blocklistPath, encoding: .utf8) else { return }
            matcher = BlockMatcher(domains: text.split(separator: "\n").map(String.init))
            matcherLoadedAt = Date()
        }
        guard let matcher else { return }
        for id in Self.browsers where !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
            // Only talk to a browser that is already running: "tell application" would launch it.
            let blocked = tabs(of: id).filter { matcher.isBlocked($0.url) }
            for tab in blocked.sorted(by: { ($0.window, $0.index) > ($1.window, $1.index) }) {
                run("tell application id \"\(id)\" to close tab \(tab.index) of window \(tab.window)")
            }
        }
    }

    private func tabs(of id: String) -> [(window: Int, index: Int, url: String)] {
        let script = """
        tell application id "\(id)"
            set out to ""
            set wi to 0
            repeat with w in windows
                set wi to wi + 1
                set ti to 0
                repeat with t in tabs of w
                    set ti to ti + 1
                    set u to ""
                    try
                        set u to URL of t
                    end try
                    set out to out & wi & (ASCII character 9) & ti & (ASCII character 9) & u & linefeed
                end repeat
            end repeat
            return out
        end tell
        """
        guard let out = run(script) else { return [] }
        return out.split(separator: "\n").compactMap { line in
            let f = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard f.count == 3, let w = Int(f[0]), let t = Int(f[1]) else { return nil }
            return (w, t, String(f[2]))
        }
    }

    @discardableResult
    private func run(_ source: String) -> String? {
        var error: NSDictionary?
        return NSAppleScript(source: source)?.executeAndReturnError(&error).stringValue
    }
}
