import Foundation

public struct TaskSummaryParser {
    public init() {}

    public func summary(from output: String) -> String {
        let lines = output
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }

        for line in lines.reversed() {
            guard line.hasPrefix(">") else {
                continue
            }

            let prompt = String(line.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
            if !prompt.isEmpty {
                return prompt
            }
        }

        return "Idle"
    }
}
