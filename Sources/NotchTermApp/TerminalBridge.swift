import Foundation
import NotchTermCore

/// A read/write bridge to live Terminal.app sessions via AppleScript.
///
/// notchTerm does not own the `claude` / `codex` processes; it attaches to
/// whatever tab is already running them and acts as a viewer/controller. The
/// type is a stateless value so it can be passed across concurrency domains.
struct TerminalBridge: Sendable {
    struct Snapshot: Sendable {
        let sessionID: CLISessionID
        let tty: String?
        let busy: Bool
        let contents: String
    }

    /// Reads both agents synchronously. Call off the main thread.
    func snapshotSync() -> [CLISessionID: Snapshot] {
        var result: [CLISessionID: Snapshot] = [:]
        for id in CLISessionID.allCases {
            result[id] = snapshot(for: id)
        }
        return result
    }

    /// Sends a message and actually submits it. `do script` delivers text as a
    /// bracketed paste, and TUIs like Claude/Codex treat the pasted newline as a
    /// literal newline rather than Enter, so the message just sits in the input
    /// box. Instead we focus the matching tab and drive real keystrokes through
    /// System Events, then a discrete Return (key code 36) to submit.
    func send(_ message: String, toTTY tty: String) {
        let line = message.replacingOccurrences(of: "\n", with: " ")
        let script = """
        tell application "Terminal"
          activate
          repeat with wi from 1 to (count of windows)
            repeat with ti from 1 to (count of tabs of window wi)
              if (tty of tab ti of window wi) is "\(escape(tty))" then
                set selected of tab ti of window wi to true
                set index of window wi to 1
              end if
            end repeat
          end repeat
        end tell
        delay 0.12
        tell application "System Events"
          keystroke "\(escape(line))"
          delay 0.05
          key code 36
        end tell
        """
        _ = runOSA(script)
    }

    /// Sends a raw Escape keystroke (the E-stop) to the matching tab. This needs
    /// to bring Terminal forward because Escape can only be delivered through
    /// System Events, which targets the frontmost app.
    func sendEscape(toTTY tty: String) {
        let script = """
        tell application "Terminal"
          activate
          repeat with wi from 1 to (count of windows)
            repeat with ti from 1 to (count of tabs of window wi)
              if (tty of tab ti of window wi) is "\(escape(tty))" then
                set selected of tab ti of window wi to true
                set index of window wi to 1
              end if
            end repeat
          end repeat
        end tell
        delay 0.08
        tell application "System Events" to key code 53
        """
        _ = runOSA(script)
    }

    // MARK: - Per-agent read

    private func snapshot(for id: CLISessionID) -> Snapshot {
        let key = id.rawValue
        guard let (tty, busy) = locateTab(processKeyword: key) else {
            return Snapshot(sessionID: id, tty: nil, busy: false, contents: "")
        }
        let contents = readContents(tty: tty)
        return Snapshot(sessionID: id, tty: tty, busy: busy, contents: contents)
    }

    /// Finds the best tab whose foreground process list contains `keyword`,
    /// preferring a tab that is currently selected (the "most recent active"
    /// one the user is looking at). Only the tty and busy flag are returned;
    /// the raw process list is never surfaced because it can contain secrets
    /// such as tokens passed as CLI arguments.
    private func locateTab(processKeyword keyword: String) -> (tty: String, busy: Bool)? {
        let script = """
        tell application "Terminal"
          set bestTTY to ""
          set bestBusy to false
          set haveSelected to false
          repeat with wi from 1 to (count of windows)
            repeat with ti from 1 to (count of tabs of window wi)
              if ((processes of tab ti of window wi) as string) contains "\(escape(keyword))" then
                set thisTTY to (tty of tab ti of window wi) as string
                set thisBusy to (busy of tab ti of window wi)
                set thisSel to (selected of tab ti of window wi)
                if bestTTY is "" or (thisSel and not haveSelected) then
                  set bestTTY to thisTTY
                  set bestBusy to thisBusy
                  set haveSelected to thisSel
                end if
              end if
            end repeat
          end repeat
          return bestTTY & "|" & (bestBusy as string)
        end tell
        """
        guard let raw = runOSA(script)?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return nil
        }
        let parts = raw.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        guard let ttyPart = parts.first, !ttyPart.isEmpty else {
            return nil
        }
        let busy = parts.count > 1 && parts[1].contains("true")
        return (String(ttyPart), busy)
    }

    private func readContents(tty: String) -> String {
        let script = """
        tell application "Terminal"
          repeat with wi from 1 to (count of windows)
            repeat with ti from 1 to (count of tabs of window wi)
              if (tty of tab ti of window wi) is "\(escape(tty))" then
                set theText to contents of tab ti of window wi
                set L to count of theText
                if L > 2000 then set theText to text (L - 2000) thru L of theText
                return theText
              end if
            end repeat
          end repeat
          return ""
        end tell
        """
        return runOSA(script) ?? ""
    }

    // MARK: - osascript plumbing

    private func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    private func runOSA(_ script: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-"]

        let input = Pipe()
        let output = Pipe()
        let errorPipe = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errorPipe

        do {
            try process.run()
        } catch {
            return nil
        }

        if let data = script.data(using: .utf8) {
            input.fileHandleForWriting.write(data)
        }
        input.fileHandleForWriting.closeFile()

        let outData = output.fileHandleForReading.readDataToEndOfFile()
        _ = errorPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            return nil
        }
        return String(data: outData, encoding: .utf8)
    }
}
