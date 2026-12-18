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
- Crew chips sit in the menu-bar band beside the physical notch. On screens
  without a notch, a small pill sits below the menu bar. Hover over the actual
  bar for 150 ms to expand, click its background to toggle, or click a Clawd to
  open that buddy. It stays open over the panel and collapses on mouse-away,
  click-off, or app switch. With no crew or optional Terminal sessions, the
  overlay is hidden and its window has zero size.
- `TerminalBridge` attaches to live `claude` / `codex` sessions running in
  Terminal.app (via AppleScript), polls their visible output into the preview
  panes, sends typed messages into the matching tab, and sends Escape (E-stop).

## Crew

Freefall buddies appear automatically, with up to five tinted pixel Clawds and
an overflow count. Names and colors come from crew state, with names shown in
tinted tabs and chip tooltips. Hover to expand or click a chip to see its status,
model, target app/window, elapsed time, latest masked frame and last eight action
events. Speech and planning labels are not included in the action transcript.
Failed actions stay visibly marked as failed.

Finished chips fade to 40 percent and disappear two minutes after notchTerm
first observes their finished status. Freefall does not currently publish a
completion timestamp, so already-finished buddies receive that same grace period
on launch. They remain in the expanded panel until Remove. Use the nT menu's
Show notchTerm item to reopen the panel after all chips have expired.

The app runs `python3 -I <freefall>/scripts/crew.py list --json` once per second
on a separate IO actor, without overlapping polls. The default Freefall checkout
is `~/Desktop/Personal Projects/freefall`; set `NOTCHTERM_FREEFALL_ROOT` to
override it. Local logs and frames are read from `~/.freefall/crew/<name>/`.
Frames reload only when their modification time changes. Poll failures leave the
last snapshot visible with an error message.

**Stop** targets only the selected buddy. **Remove** asks for confirmation before
running `crew.py prune`, which removes **all finished buddies** and their logs and
frames, not just the selected buddy. Active buddies are preserved by Freefall.
No buddies are launched or renamed from the notch. For one-word names, launch
Freefall with its `--name Ember` (or another single word) option. Terminal previews,
send and Esc controls remain behind the nT menu's **Show Terminal Sessions**
setting (`UserDefaults` key `showTerminalSessions`, default `false`). Disabling it
stops the Terminal timer and cancels the bridge's in-flight AppleScript processes.

For deterministic UI snapshots without polling or controlling live sessions:

```sh
swift run notchTerm --render-snapshots
```

This writes collapsed, idle, crew, finished-crew, aged-chip and no-notch PNG
fixtures to `$TMPDIR/notch-shots`. Pass `--snapshot-directory PATH` after the
snapshot flag to choose another output directory. Snapshot-only Text/shape
stand-ins replace native Buttons and ScrollViews that ImageRenderer cannot draw.
Use `--scratch-path "$TMPDIR/notch-build"` before the product name to keep Swift
build output outside the checkout.

## Permissions

The default crew-only view does not poll Terminal or request Terminal Automation.
If you enable Terminal sessions, the viewer drives Terminal.app through AppleScript
and macOS may prompt for **Automation** access (System Settings → Privacy & Security →
Automation → notchTerm → Terminal). The Esc / E-stop button also uses System
Events, which needs **Accessibility** access. Without these grants the panes
show "Offline" and sends are disabled, but the UI still runs.

Detection matches a tab whose foreground process list contains `claude` or
`codex`. If a CLI shows up under a different process name, adjust the keyword in
`TerminalBridge.locateTab`.
