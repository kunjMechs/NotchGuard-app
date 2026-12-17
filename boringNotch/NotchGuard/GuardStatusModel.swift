import AppKit
import FocusCore
import GuardCore

/// Read-only view of the NotchGuard daemon's state. The app never changes blocking.
@MainActor
final class GuardStatusModel: ObservableObject {
    static let shared = GuardStatusModel()
    static let statePath = "/Library/Application Support/NotchGuard/state.json"

    @Published private(set) var display = GuardStatusDisplay(headline: .unknown, tamperWarning: false)
    private var awakeSince = Date()
    private var timer: Timer?

    private init() {
        refresh()
        TabGuard.shared.start()
        SpotifyCat.shared.start()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.awakeSince = Date()
                self?.refresh()
            }
        }
    }

    func refresh() {
        let read: StateRead
        if !FileManager.default.fileExists(atPath: Self.statePath) {
            read = .missing
        } else if let data = FileManager.default.contents(atPath: Self.statePath),
                  let state = try? GuardState.decode(data) {
            read = .ok(state)
        } else {
            read = .unreadable
        }
        display = GuardStatusPresenter.display(read, now: Date(), awakeSince: awakeSince)
    }
}
