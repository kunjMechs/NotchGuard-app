import AppKit
import FocusCore

/// Spotify may run 10 minutes per launch. At 9:40 the cat walks to the Spotify window, swats, and Spotify quits.
/// The root daemon (SpotifyLimit, 600 s) stays the hard backstop if this app is not running.
@MainActor
final class SpotifyCat {
    static let shared = SpotifyCat()
    static let catAt: TimeInterval = 580

    private var timer: Timer?
    private var handled: Set<pid_t> = []

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.check() }
        }
    }

    private func check() {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: SpotifyRule.bundleID).first,
              let launched = app.launchDate, Date().timeIntervalSince(launched) >= Self.catAt,
              !handled.contains(app.processIdentifier)
        else { return }
        let target = WindowFrames.front(of: SpotifyRule.bundleID).map { CGPoint(x: $0.midX, y: $0.maxY) }
            ?? CatStage.fallbackTarget()
        guard let swat = CatStage.shared.play(toward: target) else { return }   // cat busy: next tick
        handled.insert(app.processIdentifier)
        DispatchQueue.main.asyncAfter(deadline: .now() + swat) {
            var error: NSDictionary?
            NSAppleScript(source: "tell application id \"\(SpotifyRule.bundleID)\" to quit")?.executeAndReturnError(&error)
        }
    }
}
