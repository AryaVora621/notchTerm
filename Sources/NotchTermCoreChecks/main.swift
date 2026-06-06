import CoreGraphics
import Foundation
import NotchTermCore

func expectEqual(_ actual: String, _ expected: String, _ name: String) {
    guard actual == expected else {
        fputs("FAIL \(name): expected '\(expected)', got '\(actual)'\n", stderr)
        Foundation.exit(1)
    }
}

func expectEqual<T: Equatable>(_ actual: [T], _ expected: [T], _ name: String) {
    guard actual == expected else {
        fputs("FAIL \(name): expected '\(expected)', got '\(actual)'\n", stderr)
        Foundation.exit(1)
    }
}

func expectEqual(_ actual: CGFloat, _ expected: CGFloat, _ name: String) {
    guard abs(actual - expected) < 0.001 else {
        fputs("FAIL \(name): expected '\(expected)', got '\(actual)'\n", stderr)
        Foundation.exit(1)
    }
}

final class RecordingSessionWriter: SessionCommandWriting {
    var messages: [String] = []
    var escapes: [CLISessionID] = []

    func send(_ input: String, to sessionID: CLISessionID) {
        messages.append("\(sessionID.rawValue):\(input)")
    }

    func sendEscape(to sessionID: CLISessionID) {
        escapes.append(sessionID)
    }
}

let noisyPromptOutput = """
Welcome to Codex
> refactor the overlay sizing logic
working...
> add e-stop keyboard support
"""

expectEqual(
    TaskSummaryParser().summary(from: noisyPromptOutput),
    "add e-stop keyboard support",
    "latest user prompt summary"
)

let writer = RecordingSessionWriter()
let router = SessionRouter(selectedSessionID: .codex, writer: writer)
router.sendMessage("implement the overlay shell")
router.sendEscape()
router.selectedSessionID = .claude
router.sendMessage("summarize the plan")

expectEqual(
    writer.messages,
    [
        "codex:implement the overlay shell",
        "claude:summarize the plan"
    ],
    "selected session message routing"
)
expectEqual(writer.escapes, [.codex], "selected session escape routing")

let m3AirScreenFrame = CGRect(x: 0, y: 0, width: 1470, height: 956)
let m3AirVisibleFrame = CGRect(x: 0, y: 0, width: 1470, height: 920)
let notchLayout = NotchOverlayLayout()
let collapsedFrame = notchLayout.frame(
    for: .collapsed,
    screenFrame: m3AirScreenFrame,
    visibleFrame: m3AirVisibleFrame
)
let expandedFrame = notchLayout.frame(
    for: .expanded,
    screenFrame: m3AirScreenFrame,
    visibleFrame: m3AirVisibleFrame
)
let notchDeadZone = notchLayout.notchExclusionFrame(in: collapsedFrame)
let collapsedContentBand = notchLayout.collapsedContentBandFrame(in: collapsedFrame)
let activationFrame = notchLayout.activationFrame(screenFrame: m3AirScreenFrame)

expectEqual(collapsedFrame.maxY, m3AirScreenFrame.maxY, "collapsed overlay anchors to physical screen top")
expectEqual(expandedFrame.maxY, collapsedFrame.maxY, "expanded overlay keeps the same top edge")
expectEqual(collapsedFrame.midX, m3AirScreenFrame.midX, "collapsed overlay stays centered on notch")
expectEqual(collapsedFrame.width, 360, "collapsed overlay hugs the notch instead of spanning wide")
expectEqual(collapsedFrame.height, 72, "collapsed overlay includes notch dead zone and a compact base")
expectEqual(collapsedContentBand.maxY, notchDeadZone.minY, "collapsed icons sit below notch dead zone")
expectEqual(activationFrame.width, 224, "activation zone is narrow near notch")
expectEqual(activationFrame.height, 40, "activation zone is shallow near menu bar")

let notchPoint = CGPoint(x: m3AirScreenFrame.midX, y: m3AirScreenFrame.maxY - 8)
let bubbleEdgePoint = CGPoint(x: collapsedFrame.minX + 12, y: m3AirScreenFrame.maxY - 8)
let terminalPoint = CGPoint(x: m3AirScreenFrame.midX, y: expandedFrame.minY + 24)

guard notchLayout.isActivationPoint(notchPoint, screenFrame: m3AirScreenFrame) else {
    fputs("FAIL notch activation point should expand overlay\n", stderr)
    Foundation.exit(1)
}

guard !notchLayout.isActivationPoint(bubbleEdgePoint, screenFrame: m3AirScreenFrame) else {
    fputs("FAIL bubble edge should not expand overlay\n", stderr)
    Foundation.exit(1)
}

guard !notchLayout.isActivationPoint(terminalPoint, screenFrame: m3AirScreenFrame) else {
    fputs("FAIL terminal area should not re-trigger activation\n", stderr)
    Foundation.exit(1)
}

// Once expanded, the cursor must keep the overlay open anywhere over the
// expanded panel, not just inside the tiny notch activation zone. This is the
// regression guard for "moving down to the text field collapses the panel".
guard notchLayout.isWithinExpanded(terminalPoint, screenFrame: m3AirScreenFrame) else {
    fputs("FAIL expanded panel area should keep overlay open while typing\n", stderr)
    Foundation.exit(1)
}

let inputRowPoint = CGPoint(x: m3AirScreenFrame.midX, y: expandedFrame.minY + 16)
guard notchLayout.isWithinExpanded(inputRowPoint, screenFrame: m3AirScreenFrame) else {
    fputs("FAIL input row should keep overlay open\n", stderr)
    Foundation.exit(1)
}

let farBelowPoint = CGPoint(x: m3AirScreenFrame.midX, y: expandedFrame.minY - 120)
guard !notchLayout.isWithinExpanded(farBelowPoint, screenFrame: m3AirScreenFrame) else {
    fputs("FAIL cursor far below the panel should allow collapse\n", stderr)
    Foundation.exit(1)
}

print("notchTermCoreChecks passed")
