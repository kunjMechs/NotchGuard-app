import AppKit
import FocusCore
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
    /// Touched only on `queue`.
    private var pending = false
    /// When the cat is already busy (e.g. with Spotify), close without it.
    static let busyDelay: TimeInterval = 0.3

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
        guard let matcher, !pending else { return }
        var hit: (browser: String, window: Int, index: Int, count: Int)?
        for id in Self.runningBrowsers() {
            let all = tabs(of: id)
            if let b = all.first(where: { matcher.isBlocked($0.url) }) {
                hit = (id, b.window, b.index, all.filter { $0.window == b.window }.count)
                break
            }
        }
        guard let hit else { return }
        // The cat walks to the tab; the close lands on its swat, on this timer, not on the animation.
        pending = true
        let swat = DispatchQueue.main.sync {
            MainActor.assumeIsolated { CatStage.shared.play(toward: Self.catTarget(hit)) }
        }
        queue.asyncAfter(deadline: .now() + (swat ?? Self.busyDelay)) { [weak self] in
            self?.closeBlocked(matcher)
            self?.pending = false
        }
    }

    /// Paw point on the blocked tab. AppleScript's window 1 is the frontmost, which is the window we can measure;
    /// tabs in other windows use the front window's strip as an estimate.
    @MainActor
    private static func catTarget(_ hit: (browser: String, window: Int, index: Int, count: Int)) -> CGPoint {
        guard let w = WindowFrames.front(of: hit.browser) else { return CatStage.fallbackTarget() }
        // Safari's tab row runs edge to edge; Chrome's starts after the window buttons and ends before its own buttons.
        let (leading, trailing) = hit.browser == "com.apple.Safari" ? (10.0, 10.0) : (80.0, 100.0)
        return CGPoint(x: TabGeometry.tabCenterX(windowX: w.minX, windowWidth: w.width, index: hit.index, count: hit.count,
                                                 leading: leading, trailing: trailing),
                       y: w.maxY)
    }

    /// Re-lists tabs at close time: indexes from before the wait may have shifted.
    private func closeBlocked(_ matcher: BlockMatcher) {
        for id in Self.runningBrowsers() {
            let blocked = tabs(of: id).filter { matcher.isBlocked($0.url) }
            for tab in blocked.sorted(by: { ($0.window, $0.index) > ($1.window, $1.index) }) {
                run("tell application id \"\(id)\" to close tab \(tab.index) of window \(tab.window)")
            }
        }
    }

    /// Only talk to a browser that is already running: "tell application" would launch it.
    private static func runningBrowsers() -> [String] {
        browsers.filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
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
