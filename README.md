# notchTerm

macOS-first SwiftUI notch companion for Claude CLI and Codex CLI.

## Current Commands

```sh
swift build
swift run notchTermCoreChecks
swift run notchTerm
```

`swift test` is not the active verification command in this checkout because the current CommandLineTools Swift install cannot import `Testing` or `XCTest`.

## Current State

- `NotchTermCore` contains tested task-summary parsing, selected-session command
  routing, and the notch overlay layout math.
- `NotchTermApp` launches a menu-bar accessory app with a top-center floating
  notch overlay that draws flush to the physical notch (zero safe-area inset).
- The overlay hugs the notch with compact Claude/Codex icon chips, expands with a
  genie animation on hover near the notch, stays open while the cursor is over
  the panel or the message field is focused, and collapses on mouse-away,
  click-off, or app switch.
- `TerminalBridge` attaches to live `claude` / `codex` sessions running in
  Terminal.app (via AppleScript), polls their visible output into the preview
  panes, sends typed messages into the matching tab, and sends Escape (E-stop).

## Permissions

The viewer drives Terminal.app through AppleScript, so on first run macOS will
prompt for **Automation** access (System Settings → Privacy & Security →
Automation → notchTerm → Terminal). The Esc / E-stop button also uses System
Events, which needs **Accessibility** access. Without these grants the panes
show "Offline" and sends are disabled, but the UI still runs.

Detection matches a tab whose foreground process list contains `claude` or
`codex`. If a CLI shows up under a different process name, adjust the keyword in
`TerminalBridge.locateTab`.
