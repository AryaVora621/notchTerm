# notchTerm

macOS-first SwiftUI notch companion for Claude CLI, Codex CLI and Freefall crew buddies.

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

## Crew

Freefall buddies appear automatically beside the Terminal chips, with up to five
tinted pixel Clawds and an overflow count. Hover to expand and select a buddy's
name to see its status, model, target app/window, elapsed time, latest masked
frame and last eight action events. Speech and planning labels are not included
in the action transcript. Failed actions stay visibly marked as failed.

The app runs `python3 -I <freefall>/scripts/crew.py list --json` once per second
on a separate IO actor, without overlapping polls. The default Freefall checkout
is `~/Desktop/Personal Projects/freefall`; set `NOTCHTERM_FREEFALL_ROOT` to
override it. Local logs and frames are read from `~/.freefall/crew/<name>/`.
Frames reload only when their modification time changes. Poll failures leave the
last snapshot visible with an error message.

**Stop** targets only the selected buddy. **Remove** asks for confirmation before
running `crew.py prune`, which removes **all finished buddies** and their logs and
frames, not just the selected buddy. Active buddies are preserved by Freefall.
No buddies are launched from the notch. Terminal previews, send and Esc controls
remain available on the Claude/Codex tabs.

For deterministic UI snapshots without polling or controlling live sessions:

```sh
swift run notchTerm --render-snapshots
```

This writes collapsed, idle, crew, finished-crew and Terminal PNG fixtures to
`$TMPDIR/notch-shots`. Use `--scratch-path "$TMPDIR/notch-build"` before the
product name to keep Swift build output outside the checkout.

## Permissions

The viewer drives Terminal.app through AppleScript, so on first run macOS will
prompt for **Automation** access (System Settings → Privacy & Security →
Automation → notchTerm → Terminal). The Esc / E-stop button also uses System
Events, which needs **Accessibility** access. Without these grants the panes
show "Offline" and sends are disabled, but the UI still runs.

Detection matches a tab whose foreground process list contains `claude` or
`codex`. If a CLI shows up under a different process name, adjust the keyword in
`TerminalBridge.locateTab`.
