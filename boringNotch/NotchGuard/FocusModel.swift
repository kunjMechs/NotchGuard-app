import AppKit
import FocusCore

/// Focus rounds. While a round runs, Spotify is quit, and quit again whenever it is reopened.
@MainActor
final class FocusModel: ObservableObject {
    static let shared = FocusModel()

    @Published private(set) var timer = FocusTimer()
    @Published private(set) var musicOffUntil: Date?
    private var ticker: Timer?

    var isRunning: Bool { timer.isRunning }

    private init() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            Task { @MainActor in self?.quitIfNeeded(app) }
        }
    }

    func start(minutes: Int) {
        timer.start(minutes: minutes, now: Date())
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.timer.tick(now: Date()) { self.stop() }
            }
        }
        NSWorkspace.shared.runningApplications.forEach(quitIfNeeded)
    }

    func stop() {
        timer.stop()
        ticker?.invalidate()
        ticker = nil
    }

    private func quitIfNeeded(_ app: NSRunningApplication?) {
        guard let app, SpotifyRule.shouldQuit(bundleID: app.bundleIdentifier, roundRunning: timer.isRunning) else { return }
        app.terminate()
        musicOffUntil = Date().addingTimeInterval(3)
        // A just-launched app can ignore the polite quit; try harder after 5 s, only if the round still runs.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, self.timer.isRunning, !app.isTerminated else { return }
            if !app.forceTerminate() {
                var error: NSDictionary?
                NSAppleScript(source: "tell application id \"\(SpotifyRule.bundleID)\" to quit")?
                    .executeAndReturnError(&error)
            }
        }
    }
}
