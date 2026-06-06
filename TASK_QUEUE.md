# TASK_QUEUE

## Open

- On-device pass: confirm flush-to-notch placement, genie animation, and that
  mouse-away / click-off / app-switch all collapse the panel.
- On-device: grant Automation + Accessibility, confirm live claude/codex output
  in the panes and that Send/Esc reach the real tab.
- Tune `TerminalBridge.locateTab` keyword if `codex` runs under another process
  name (e.g. node).
- Consider bundling a signed `.app` so TCC prompts attribute to notchTerm.
- Add iTerm2 support alongside Terminal.app.
- Add more task-summary parser coverage for errors, cancellation, and idle output.

## In-Progress

- None.

## Done

- Fixed flush-to-notch placement with a zero-safe-area hosting view (removes the below-notch offset and stray black rectangle).
- Added reliable dismissal: click-off + app-switch collapse, plus mouse-away when the field is not focused.
- Built a live Terminal.app viewer (`TerminalBridge`): autoconnects to the running claude/codex tab, streams its output into the panes, and routes Send/Esc to the real tab.
- Compacted the collapsed bar to icon-only chips that hug the real notch, with runtime notch geometry detection.
- Added a genie open/close transition (top-anchored scale + fade + blur, spring).
- Fixed the click-to-type bug: overlay now stays open while the cursor is over the expanded panel or the input is focused, with a delayed collapse; window becomes interactive and activates on focus so sends work.
- Saved the v1 project plan to `PLAN.md`.
- Built native SwiftPM scaffold with core, app, and check-runner targets.
- Implemented and verified first task-summary parsing behavior.
- Implemented and verified selected-session message and Escape routing.
- Added the first SwiftUI/AppKit overlay shell with compact and expanded states.
- Documented local verification commands in `README.md`.
- Fixed M3 MacBook Air notch placement and hover stability.
- Refactored the collapsed UI so text and pixel agents avoid the physical notch dead zone.
