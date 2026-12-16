import SwiftUI
import FocusCore

/// Closed-notch content: focus time left (or "music off") on the left, a red dot when the blocker needs attention.
struct FocusLiveActivity: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var focus = FocusModel.shared
    @ObservedObject var guardStatus = GuardStatusModel.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 0) {
                HStack(spacing: 4) {
                    if let until = focus.musicOffUntil, until > context.date {
                        Image(systemName: "speaker.slash.fill")
                        Text("music off")
                    } else if let left = focus.timer.remaining(now: context.date) {
                        Image(systemName: "timer")
                        Text(Self.clock(left)).monospacedDigit()
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.white)
                .frame(width: 76, alignment: .leading)

                Rectangle()
                    .fill(.black)
                    .frame(width: vm.closedNotchSize.width + 10)

                HStack {
                    if guardStatus.display.needsAttention {
                        Circle().fill(.red).frame(width: 8, height: 8)
                            .help(guardStatus.display.text)
                    }
                }
                .frame(width: 76, alignment: .trailing)
            }
            .frame(height: vm.effectiveClosedNotchHeight, alignment: .center)
        }
    }

    static func clock(_ t: TimeInterval) -> String {
        let s = Int(t.rounded(.up))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}
