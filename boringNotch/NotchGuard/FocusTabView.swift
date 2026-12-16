import SwiftUI
import FocusCore

/// Open-notch Focus tab: round controls on the left, blocker status on the right.
struct FocusTabView: View {
    @ObservedObject var focus = FocusModel.shared
    @ObservedObject var guardStatus = GuardStatusModel.shared

    var body: some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(focus.timer.remaining(now: context.date).map(FocusLiveActivity.clock) ?? "Focus")
                        .font(.system(size: 34, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                HStack(spacing: 8) {
                    if focus.isRunning {
                        Button("Stop") { focus.stop() }
                    } else {
                        ForEach(FocusTimer.presetMinutes, id: \.self) { minutes in
                            Button("\(minutes) min") { focus.start(minutes: minutes) }
                        }
                    }
                }
                Text(focus.isRunning ? "Spotify stays closed until the round ends." : "Spotify closes during a round.")
                    .font(.caption)
                    .foregroundStyle(.gray)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Image(systemName: guardStatus.display.needsAttention ? "exclamationmark.shield.fill" : "checkmark.shield.fill")
                    .font(.title2)
                    .foregroundStyle(guardStatus.display.needsAttention ? .red : .green)
                Text(guardStatus.display.text)
                    .font(.headline)
                    .foregroundStyle(.white)
                if guardStatus.display.tamperWarning {
                    Text("Something tried to undo the block today")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { guardStatus.refresh() }
    }
}
