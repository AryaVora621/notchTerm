import Foundation

/// Crew currently publishes status but no completion timestamp. Retain the first
/// observed finish time across polls; an active status resets it for a new task.
public struct CrewBarLifetime {
    public private(set) var finishedAt: [String: Date] = [:]
    public init() {}

    public mutating func update(_ buddies: [CrewBuddy], now: Date) {
        let names = Set(buddies.map(\.name))
        finishedAt = finishedAt.filter { names.contains($0.key) }
        for buddy in buddies {
            if buddy.status.isActive { finishedAt[buddy.name] = nil }
            else if finishedAt[buddy.name] == nil { finishedAt[buddy.name] = now }
        }
    }

    public func isVisible(_ buddy: CrewBuddy, now: Date) -> Bool {
        buddy.status.isActive || now.timeIntervalSince(finishedAt[buddy.name] ?? now) < 120
    }
}
