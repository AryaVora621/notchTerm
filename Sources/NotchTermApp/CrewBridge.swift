import Foundation
import NotchTermCore

/// Serialized IO runs on this actor, never the UI executor. Terminal polling is independent.
actor CrewBridge {
    static let defaultRoot = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Desktop/Personal Projects/freefall").path
    private let root: URL
    private let registry: URL
    private var frames: [String: CachedFrame] = [:]

    struct Snapshot: Sendable {
        let buddy: CrewBuddy
        let actions: [String]
        let frame: Data?
    }

    private struct CachedFrame {
        let modified: Date
        let data: Data
    }

    enum BridgeError: LocalizedError {
        case unavailable, timedOut, commandFailed, invalidName
        var errorDescription: String? {
            switch self {
            case .unavailable: return "Crew unavailable. Check the Freefall path and Python 3."
            case .timedOut: return "Crew command timed out. Status may be out of date."
            case .commandFailed: return "Crew command failed. Check Freefall and permissions."
            case .invalidName: return "Invalid buddy name."
            }
        }
    }

    init(root: URL? = nil, registry: URL? = nil) {
        self.root = root ?? URL(fileURLWithPath: ProcessInfo.processInfo.environment["NOTCHTERM_FREEFALL_ROOT"] ?? Self.defaultRoot)
        self.registry = registry ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".freefall/crew")
    }

    func snapshots() throws -> [Snapshot] {
        let buddies = try CrewBuddy.decodeList(run(["list", "--json"], timeout: 15))
        frames = frames.filter { key, _ in buddies.contains { $0.name == key } }
        return buddies.map { buddy in
            let folder = registry.appendingPathComponent(buddy.name)
            // Registry paths are derived from validated names, never JSON log paths.
            guard (try? folder.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false else {
                return Snapshot(buddy: buddy, actions: [], frame: nil)
            }
            let log = readTail(folder.appendingPathComponent("client.log"))
            let frameURL = folder.appendingPathComponent("frame.jpg")
            if let values = try? frameURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isSymbolicLinkKey]),
               values.isSymbolicLink == false, let modified = values.contentModificationDate,
               let size = values.fileSize, size > 0, size <= 16_000_000 {
                if frames[buddy.name]?.modified != modified,
                   let data = try? Data(contentsOf: frameURL) {
                    frames[buddy.name] = CachedFrame(modified: modified, data: data)
                }
            } else {
                frames[buddy.name] = nil
            }
            return Snapshot(buddy: buddy, actions: CrewTranscriptParser.actions(from: log), frame: frames[buddy.name]?.data)
        }
    }

    func stop(name: String) throws {
        guard CrewBuddy.validName(name) else { throw BridgeError.invalidName }
        _ = try run(["stop", name, "--json"], timeout: 30)
    }

    func prune() throws {
        // The CLI deliberately prunes every finished buddy and preserves live ones.
        _ = try run(["prune", "--json"], timeout: 120)
    }

    private func readTail(_ url: URL) -> String {
        guard (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
              let handle = try? FileHandle(forReadingFrom: url) else { return "" }
        defer { try? handle.close() }
        do {
            let length = try handle.seekToEnd()
            let offset = length > 262_144 ? length - 262_144 : 0
            try handle.seek(toOffset: offset)
            let data = try handle.readToEnd() ?? Data()
            var text = String(decoding: data, as: UTF8.self)
            if offset > 0 { text = text.firstIndex(of: "\n").map { String(text[text.index(after: $0)...]) } ?? "" }
            return text
        } catch { return "" }
    }

    private func run(_ arguments: [String], timeout: TimeInterval) throws -> Data {
        let script = root.appendingPathComponent("scripts/crew.py")
        guard FileManager.default.fileExists(atPath: script.path) else { throw BridgeError.unavailable }
        // File-backed output avoids pipe-buffer deadlocks on large crew listings.
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("notch-crew-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: outputURL.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw BridgeError.unavailable
        }
        defer { try? FileManager.default.removeItem(at: outputURL) }
        let output = try FileHandle(forWritingTo: outputURL)
        defer { try? output.close() }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", "-I", script.path] + arguments
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { throw BridgeError.unavailable }
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if process.isRunning {
            process.terminate()
            throw BridgeError.timedOut
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw BridgeError.commandFailed }
        return try Data(contentsOf: outputURL)
    }
}
