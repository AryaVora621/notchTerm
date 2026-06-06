# BLOCKED

## Resolved: SwiftPM test frameworks unavailable

Timestamp: 2026-06-02 12:41:00 EDT
Agent: Codex

### Failed Approaches

- Tried a Swift Testing based `testTarget`; the local CommandLineTools Swift toolchain could not import `Testing`.
- Tried an XCTest based `testTarget`; the same toolchain could not import `XCTest`.

### Best Hypothesis

The active developer directory is `/Library/Developer/CommandLineTools`, and this install exposes `swift build` and `swift run` but not the Swift test framework modules normally available with full Xcode.

### Resolution

- Replaced framework-dependent tests with the executable check runner `notchTermCoreChecks`.
- Current verification command: `swift run notchTermCoreChecks`.
- `swift test` is expected to report no tests until a full Xcode toolchain is selected or a supported test framework is available.

### Human Input Needed

- No.
