public protocol SessionCommandWriting: AnyObject {
    func send(_ input: String, to sessionID: CLISessionID)
    func sendEscape(to sessionID: CLISessionID)
}
