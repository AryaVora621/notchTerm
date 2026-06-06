import Combine
import Foundation
import NotchTermCore

@MainActor
final class NotchStateStore: ObservableObject {
    @Published var isExpanded = false
    /// True while the message field holds keyboard focus. The overlay must stay
    /// expanded while this is set, otherwise moving the cursor off the panel
    /// mid-sentence would collapse the window and drop focus.
    @Published var isInputActive = false
    @Published var selectedSessionID: CLISessionID = .claude
    @Published var inputDraft = ""
    @Published private(set) var sessions: [SessionPreviewState]

    /// Set by the window controller so the store can ask the overlay to collapse
    /// after a send (the message goes to Terminal, so the notch should tuck away).
    var requestCollapse: (() -> Void)?

    private let bridge = TerminalBridge()
    private var pollTimer: Timer?
    private var isPolling = false
    private var ttys: [CLISessionID: String] = [:]

    init() {
        sessions = [
            SessionPreviewState(
                id: .claude,
                displayName: "Claude",
                command: "claude",
                statusText: "Searching",
                summary: "",
                output: "Looking for a running claude terminal…\n"
            ),
            SessionPreviewState(
                id: .codex,
                displayName: "Codex",
                command: "codex",
                statusText: "Searching",
                summary: "",
                output: "Looking for a running codex terminal…\n"
            )
        ]

        startPolling()
    }

    func select(_ sessionID: CLISessionID) {
        selectedSessionID = sessionID
    }

    func sendDraft() {
        let message = inputDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else {
            return
        }
        inputDraft = ""

        if let tty = ttys[selectedSessionID] {
            let bridge = self.bridge
            Task.detached {
                bridge.send(message, toTTY: tty)
            }
            requestCollapse?()
        } else {
            appendLocal(
                "Cannot send: no \(selectedSessionID.rawValue) terminal connected.",
                to: selectedSessionID
            )
        }
    }

    func sendEscape() {
        guard let tty = ttys[selectedSessionID] else {
            return
        }
        let bridge = self.bridge
        Task.detached {
            bridge.sendEscape(toTTY: tty)
        }
    }

    func session(for sessionID: CLISessionID) -> SessionPreviewState {
        sessions.first { $0.id == sessionID } ?? sessions[0]
    }

    var hasAnyConnection: Bool {
        !ttys.isEmpty
    }

    // MARK: - Polling live terminals

    private func startPolling() {
        poll()
        let timer = Timer(timeInterval: 1.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.poll()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    private func poll() {
        guard !isPolling else {
            return
        }
        isPolling = true

        let bridge = self.bridge
        Task {
            let snapshots = await Task.detached { bridge.snapshotSync() }.value
            self.isPolling = false
            self.apply(snapshots)
        }
    }

    private func apply(_ snapshots: [CLISessionID: TerminalBridge.Snapshot]) {
        for sessionID in CLISessionID.allCases {
            guard
                let snapshot = snapshots[sessionID],
                let index = sessions.firstIndex(where: { $0.id == sessionID })
            else {
                continue
            }

            if let tty = snapshot.tty {
                ttys[sessionID] = tty
                sessions[index].statusText = snapshot.busy ? "Active" : "Idle"
                let body = tail(of: snapshot.contents, lines: 12)
                sessions[index].output = body.isEmpty ? "Connected.\n" : body
                sessions[index].summary = tty
            } else {
                ttys[sessionID] = nil
                sessions[index].statusText = "Offline"
                sessions[index].output = "No \(sessionID.rawValue) terminal found.\nStart one in Terminal and it will connect.\n"
                sessions[index].summary = ""
            }
        }
    }

    private func appendLocal(_ line: String, to sessionID: CLISessionID) {
        guard let index = sessions.firstIndex(where: { $0.id == sessionID }) else {
            return
        }
        sessions[index].output += "\(line)\n"
    }

    /// Keeps the last `lines` non-trailing-blank lines so the panel shows the
    /// most recent prompt/output rather than the top of the scrollback.
    private func tail(of text: String, lines: Int) -> String {
        var all = text.components(separatedBy: "\n")
        while let last = all.last, last.trimmingCharacters(in: .whitespaces).isEmpty {
            all.removeLast()
        }
        guard all.count > lines else {
            return all.joined(separator: "\n")
        }
        return all.suffix(lines).joined(separator: "\n")
    }
}

struct SessionPreviewState: Identifiable, Equatable {
    let id: CLISessionID
    let displayName: String
    let command: String
    var statusText: String
    var summary: String
    var output: String
}
