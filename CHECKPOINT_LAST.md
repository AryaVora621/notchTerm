# CHECKPOINT_LAST

Timestamp: 2026-06-02 22:05:00 EDT
Agent: Claude (Opus 4.8)

## Latest round (feedback 5) — ROOT CAUSE of "displays lower than it should"

- Researched boringNotch (TheBoredTeam/boring.notch): it anchors identically
  (screenFrame.height - window.height, top-center), uses window level
  `.mainMenu + 3`, and a private SkyLight window for menu-bar-region drawing.
- Added a SwiftUI GeometryReader diagnostic. It proved the real bug: the
  SwiftUI content frame was 295x76 (the COLLAPSED BAR size), not 720x320 (the
  window). safeArea was 0. So the NSHostingView was sizing to its content's
  intrinsic size and floating inside the correctly-top-anchored window, making
  the bar appear ~well below the screen top. Safe area / window position were
  never the cause.
- Fix: pin the NoSafeAreaHostingView to a container content view on all four
  edges so it fills the window. Diagnostic after fix: global=(0,0,720,320) — the
  SwiftUI top now aligns with the screen top. Diagnostic removed.
- Also set window level to `.mainMenu + 3` (boringNotch's proven value) instead
  of the extreme CGShieldingWindowLevel.
- Build + checks green; app launches and stops clean.
- If, after this, the very top ~32px is still clipped by the menu bar, the next
  step is the SkyLight window approach (boringNotch's BoringNotchSkyLightWindow +
  CGSSpace private APIs). Not done yet; waiting on the screenshot.

## Latest round (feedback 4)

- Send now confirmed working end to end by user (auto-submits).
- Added collapse-after-send: `NotchStateStore.requestCollapse` closure, set by
  the controller, invoked right after a message is dispatched so the notch tucks
  away once sent.
- Position still reported below the notch. Added runtime diagnostics and proved:
  window IS flush to the top (frame top == screen.frame.maxY == 956),
  contentView.safeAreaInsets == 0, and notch detection is correct
  (notchWidth=179, notchHeight=32, centered at x=735). So neither window
  placement nor safe area is the cause.
- New hypothesis: the system menu bar was drawing OVER the top of the overlay
  (it sits above .statusBar level on notched displays), clipping the bar's top
  so only the part below the menu bar showed. Raised the panel level to
  `CGShieldingWindowLevel()` so it renders above the menu bar. NEEDS a fresh
  on-device screenshot to confirm; could not verify headlessly.
- Removed the temporary diagnostics after capturing values. Build + checks green.

## Latest round (feedback 3)

- Send pasted but did not submit: `do script` delivers text as a bracketed paste
  and the TUI treats the newline as literal. Rewrote `TerminalBridge.send` to
  focus the matching tab and drive real System Events keystrokes + a discrete
  Return (key code 36) so the message actually submits. This briefly focuses
  Terminal (and the overlay then collapses via didResignActive, which is fine).
- Bubble still sat too low: the real cause is AppKit constraining a borderless
  window out of the menu-bar region. Added `constrainFrameRect` override on the
  panel (returns the rect unchanged) plus `.ignoresSafeArea(.all)` on the root,
  on top of the existing NoSafeAreaHostingView. Should now sit flush to the top.
- Confirmed working from user: reading the claude terminal and sending text both
  work (user sent their message via notchTerm). Codex still untested.
- Rebuilt clean, checks pass, app runs ~8s and stops clean.

## Completed

- Addressed the on-device feedback round (screenshot review):
  - Bar sat below the notch + stray black rectangle: caused by the
    `NSHostingView` applying the menu-bar/notch safe-area inset. Added
    `NoSafeAreaHostingView` (overrides `safeAreaInsets` to zero) so content
    draws flush to the physical top and the black notch tab merges with the
    real notch.
  - Would not minimize: pointer-only collapse plus a possibly-stuck
    `isInputActive` left it open. Added global + local left/right mouse-down
    monitors that collapse on any click outside the expanded frame (clearing
    focus), and a `didResignActive` observer that collapses on app switch.
    Pointer polling still collapses on mouse-away when the field is not focused.
- Implemented the live-terminal viewer (the "autoconnect to the most recent
  active claude/codex terminal" request):
  - New `TerminalBridge` (AppleScript via `osascript`) that locates the best tab
    whose process list contains `claude` / `codex` (preferring the selected
    one), reads its visible contents, sends typed messages with `do script` into
    the matching tab, and sends Escape via System Events.
  - `NotchStateStore` is now `@MainActor`, polls the bridge every 1.2s off the
    main thread, and drives each pane's output + status (Active / Idle /
    Offline) from the real session. Sends route to the connected tty; with no
    connection the pane shows an explicit "no terminal connected" line.
  - Validated the exact locate + read AppleScript out-of-band: returns
    `/dev/ttys002|true` and live claude TUI text. Did NOT test `send` against the
    user's real claude session (would inject text).
  - Security note: process lists can contain secrets (saw a Supabase token in
    args); the bridge only ever reads tty/busy/contents, never surfaces the
    process arg string.
- Made `CLISessionID` `Sendable` to satisfy Swift 6 strict concurrency for the
  cross-actor snapshot hand-off.
- Verified `swift build` clean, `swift run notchTermCoreChecks` passes, and
  `swift run notchTerm` runs ~9s with live polling then stops cleanly.

## Current In-Progress State

- No active implementation in progress.

## Next Action

- User on-device pass on the M3 Air:
  - Confirm the bar is now flush with the notch and the stray black rectangle is
    gone.
  - Grant Automation (Terminal) and Accessibility (System Events) when prompted,
    then confirm panes show live claude/codex output and Send delivers a message
    into the real tab; Esc cancels.
  - Confirm mouse-away, click-off, and app-switch all collapse the panel, and
    that typing no longer collapses it.
- If `codex` is detected under a different process name, tune the keyword in
  `TerminalBridge.locateTab`.

## Human Decisions Needed

- TCC permissions (Automation + Accessibility) must be granted on-device; cannot
  be done headlessly.
- `swift run` binaries can make TCC prompts attribute to the launching Terminal
  rather than notchTerm. If permissions behave oddly, we may need to bundle a
  signed `.app`. Flagging as a possible follow-up.
