import AppKit
import SwiftUI
import FocusCore

/// Settings › Guard. The app can't change blocking; it hands out the Terminal commands (sudo asks for the password).
struct GuardSettingsView: View {
    @ObservedObject var guardStatus = GuardStatusModel.shared

    private let commands: [(command: String, note: String)] = [
        ("sudo notchguardctl off", "Blocking stays on for 24 hours of Mac time first."),
        ("sudo notchguardctl cancel", "Stops a pending off or uninstall."),
        ("sudo notchguardctl on", "Turns blocking back on at once."),
        ("sudo notchguardctl uninstall", "Removes NotchGuard after 24 hours of Mac time."),
    ]

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Status")
                    Spacer()
                    Text(guardStatus.display.text)
                        .foregroundStyle(guardStatus.display.needsAttention ? .red : .secondary)
                }
            }
            Section {
                ForEach(commands, id: \.command) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.command).font(.system(.body, design: .monospaced))
                            Text(item.note).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(item.command, forType: .string)
                        }
                    }
                }
            } header: {
                Text("Controls")
            } footer: {
                Text("Paste in Terminal. It asks for your Mac password.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Guard")
        .onAppear { guardStatus.refresh() }
    }
}
