# notchTerm v1 Plan

## Summary

Build a macOS-first SwiftUI notch companion for Claude CLI and Codex CLI. The app runs both CLIs inside owned pseudo-terminal sessions, shows a compact boringNotch-style status pill near the notch, and expands on hover into a 2x1 terminal preview with Claude on the left and Codex on the right.

The notch includes a small text input that sends messages to the currently selected session, plus an E-stop button that sends `Esc` to cancel the selected CLI action. Pixel agents are original Claude/Codex-inspired companions, not exact brand mascot copies.

## Key Changes

- Create a native SwiftUI macOS menu-bar/background app with an AppKit floating overlay window anchored to the notch/menu-bar area.
- Add a PTY session manager that launches `claude` and `codex` from the user's shell environment, keeps both sessions alive, captures terminal output, and writes user input back to the selected process.
- Build the collapsed notch view with:
  - current selected agent status
  - short parsed task summary from recent terminal output
  - animated pixel agent indicator
  - activity/error state
- Build the expanded hover view with:
  - 2x1 terminal preview panel, Claude left and Codex right
  - selected-session focus styling
  - shared notch message input routed to the selected session
  - E-stop button that sends Escape to the selected session
  - controls to restart a session if its process exits
- Add a conservative task-summary parser that reads recent visible terminal text and extracts the most likely current prompt/task/status without requiring Claude or Codex internals.
- Add original pixel sprite assets and simple animations for idle, thinking, active, cancelled, and error states.

## Interfaces

- `CLISession`: represents one owned terminal process with `id`, `displayName`, `command`, `status`, `recentOutput`, `currentSummary`, and `focused` state.
- `PTYSessionManager`: starts, stops, restarts, reads from, and writes to Claude/Codex PTYs.
- `TaskSummaryParser`: converts recent terminal output into a compact summary for the collapsed notch.
- `NotchStateStore`: central observable state for selected session, hover expansion, input draft, session health, and pixel-agent animation state.
- Config defaults:
  - Claude command: `claude`
  - Codex command: `codex`
  - Input routing: selected session only
  - Escape routing: selected session only
  - Preview layout: Claude left, Codex right

## Test Plan

- Unit test task-summary parsing against typical Claude/Codex prompt, streaming, idle, cancellation, and error output.
- Unit test input routing so message sends and Escape only target the selected session.
- Integration test PTY lifecycle with simple shell commands before wiring to real CLIs.
- Manual macOS verification:
  - app launches as a background/menu-bar app
  - notch overlay appears in the correct screen position
  - hover expands and collapses reliably
  - both terminal previews render live output
  - Claude and Codex can receive typed input
  - E-stop cancels the selected CLI
  - exited sessions can be restarted
- Visual QA on light/dark desktop backgrounds, different menu-bar heights, and no-notch Macs.

## Assumptions

- v1 is macOS-only and SwiftUI native.
- The app owns the Claude/Codex terminal sessions instead of observing existing Terminal windows.
- Both sessions can run at the same time, but the notch input controls one selected session at a time.
- Task summaries come from visible terminal text, not private Claude/Codex APIs.
- Pixel agents are original designs inspired by the user example image and each CLI personality.
- No implementation starts until the user gives further instructions.
