import Foundation

public enum CrewStatus: String, Codable, Sendable {
    case starting, working, done, failed, stopped

    public var isActive: Bool { self == .starting || self == .working }
    public var isFinished: Bool { !isActive }
}

public struct CrewBuddy: Decodable, Identifiable, Equatable, Sendable {
    public var id: String { name }
    public let name: String
    public let task: String
    public let app: String
    public let window: String?
    public let model: String
    public let tint: String
    public let mode: String
    public let status: CrewStatus
    public let elapsed: Double
    public let lastLabel: String?
    public let lastSay: String?
    public let lastError: String?
    public let commandsOK: Int
    public let commandsFailed: Int

    enum CodingKeys: String, CodingKey {
        case name, task, app, window, model, tint, mode, status, elapsed
        case lastLabel = "last_label", lastSay = "last_say", lastError = "last_error"
        case commandsOK = "commands_ok", commandsFailed = "commands_failed"
    }

    public static func validName(_ name: String) -> Bool {
        name.range(of: #"^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$"#, options: .regularExpression) != nil
    }

    public static func decodeList(_ data: Data) throws -> [CrewBuddy] {
        let buddies = try JSONDecoder().decode([CrewBuddy].self, from: data)
        var seen: Set<String> = []
        return buddies.filter { validName($0.name) && seen.insert($0.name).inserted }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public var elapsedText: String {
        let seconds = Int(min(max(elapsed.isFinite ? elapsed : 0, 0), 315_360_000))
        if seconds >= 3600 { return "\(seconds / 3600)h \(seconds % 3600 / 60)m" }
        return "\(seconds / 60)m \(seconds % 60)s"
    }
}

/// Only acknowledged actions and explicit safety/error/task events belong here.
/// Speech and labels can contain model narration, so they never enter this feed.
public enum CrewTranscriptParser {
    public static func actions(from log: String, limit: Int = 8) -> [String] {
        guard limit > 0 else { return [] }
        return Array(log.split(whereSeparator: \.isNewline).compactMap { action(String($0)) }.suffix(limit))
    }

    private static func capture(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).map { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
        }
    }

    private static func action(_ raw: String) -> String? {
        let line = raw.replacingOccurrences(of: #"^\[\s*[0-9.]+\]\s*"#, with: "", options: .regularExpression)
        if let fields = capture(#"^cmd \S+ (ok|FAIL) (.+)$"#, in: line) {
            let command = stripMetadata(fields[1])
            let parts = command.split(separator: " ", maxSplits: 1)
            guard let verb = parts.first else { return nil }
            let argument = parts.count > 1 ? String(parts[1]) : ""
            // A failed acknowledgement must not look like a successful action.
            let prefix = fields[0] == "FAIL" ? "failed: " : ""
            switch verb {
            case "type": return prefix + "typed " + argument
            case "click": return prefix + "clicked " + argument
            case "double": return prefix + "double-clicked " + argument
            case "press": return prefix + "pressed " + argument
            case "say", "note", "label", "think": return nil
            default: return prefix + command
            }
        }
        if let fields = capture(#"^safety \S+ confirm: (.+)$"#, in: line) { return "asked: " + fields[0] }
        if let fields = capture(#"^error [^:]+: (.+)$"#, in: line) { return "error: " + fields[0] }
        if let fields = capture(#"^task (\S+) (done|stopped|failed)(?:\s|$)"#, in: line) {
            return "task \(fields[0]) \(fields[1])"
        }
        return nil
    }

    /// Metadata markers inside quoted typed text are literal content, not suffixes.
    private static func stripMetadata(_ text: String) -> String {
        var quoted = false
        var escaped = false
        for index in text.indices {
            let char = text[index]
            if escaped { escaped = false; continue }
            if char == "\\" { escaped = true; continue }
            if char == "\"" { quoted.toggle() }
            if !quoted && char.isWhitespace {
                let rest = text[index...].drop(while: \.isWhitespace)
                if rest.hasPrefix("via=") || rest.hasPrefix("observed=") || rest.hasPrefix("observed:") {
                    return text[..<index].trimmingCharacters(in: .whitespaces)
                }
            }
        }
        return text.trimmingCharacters(in: .whitespaces)
    }
}
