public final class SessionRouter {
    public var selectedSessionID: CLISessionID
    private weak var writer: SessionCommandWriting?

    public init(selectedSessionID: CLISessionID, writer: SessionCommandWriting) {
        self.selectedSessionID = selectedSessionID
        self.writer = writer
    }

    public func sendMessage(_ message: String) {
        writer?.send(message, to: selectedSessionID)
    }

    public func sendEscape() {
        writer?.sendEscape(to: selectedSessionID)
    }
}
