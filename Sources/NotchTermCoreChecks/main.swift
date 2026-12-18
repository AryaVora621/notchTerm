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
expectEqual(collapsedFrame.height, 32, "collapsed overlay matches notch height")
expectEqual(collapsedContentBand.maxY, notchDeadZone.maxY, "collapsed icons share notch band")
expectEqual(activationFrame.width, collapsedFrame.width, "activation covers actual bar width")
expectEqual(activationFrame.height, collapsedFrame.height, "activation matches bar height")

let notchPoint = CGPoint(x: m3AirScreenFrame.midX, y: m3AirScreenFrame.maxY - 8)
let bubbleEdgePoint = CGPoint(x: collapsedFrame.minX + 12, y: m3AirScreenFrame.maxY - 8)
let terminalPoint = CGPoint(x: m3AirScreenFrame.midX, y: expandedFrame.minY + 24)

guard notchLayout.isActivationPoint(notchPoint, screenFrame: m3AirScreenFrame) else {
    fputs("FAIL notch activation point should expand overlay\n", stderr)
    Foundation.exit(1)
}

guard notchLayout.isActivationPoint(bubbleEdgePoint, screenFrame: m3AirScreenFrame) else {
    fputs("FAIL bubble edge should expand overlay\n", stderr)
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

let crewLog = #"""
[   0.01] session.created example
[   1.00] label planning something private
[   2.00] say "narration is not an action"
[   3.00] cmd a ok type "hello via=literal"  via=ax observed=hidden
[   4.00] cmd b ok click #12  via=ax ["target": "private"]
[   5.00] cmd c FAIL press Return  via=background error=blocked observed=x
[   6.00] safety c confirm: Sending needs approval
[   7.00] error off_target: Window moved
[   8.00] task 1 done "do not show summary"
"""#
expectEqual(CrewTranscriptParser.actions(from: crewLog), [
    "typed \"hello via=literal\"", "clicked #12", "failed: pressed Return",
    "asked: Sending needs approval", "error: Window moved", "task 1 done"
], "crew action-only transcript strips metadata and narration")
expectEqual(CrewTranscriptParser.actions(from: crewLog, limit: 2), ["error: Window moved", "task 1 done"], "crew transcript suffix")
expectEqual(CrewTranscriptParser.actions(from: crewLog, limit: 0), [], "zero transcript limit")
expectEqual(CrewTranscriptParser.actions(from: (1...12).map { "task \($0) stopped" }.joined(separator: "\n")),
            (5...12).map { "task \($0) stopped" }, "last eight crew actions")
expectEqual(CrewTranscriptParser.actions(from: #"cmd x ok type "escaped \" via=literal" via=ax"#),
            [#"typed "escaped \" via=literal""#], "quoted escaped metadata retained")
expectEqual(CrewTranscriptParser.actions(from: "cmd x ok say \"not an action\" via=ax\ntask x working\nrandom line"), [], "exclude narration and nonterminal task state")
let crewJSON = #"""
[{"name":"buddy-1","task":"Read","app":"TextEdit","window":"Notes","model":"test:model","tint":"#D97757","mode":"background","status":"working","elapsed":65.2,"last_label":null,"last_say":null,"last_error":null,"commands_ok":3,"commands_failed":1}]
"""#
let decodedCrew = try CrewBuddy.decodeList(Data(crewJSON.utf8))
expectEqual(decodedCrew.map(\.name), ["buddy-1"], "decode crew list")
expectEqual(decodedCrew[0].elapsedText, "1m 5s", "crew elapsed formatting")
guard decodedCrew[0].status.isActive, !decodedCrew[0].status.isFinished,
      CrewStatus.done.isFinished, CrewStatus.failed.isFinished, CrewStatus.stopped.isFinished,
      !CrewBuddy.validName("../escape"), !CrewBuddy.validName("--all"),
      !CrewBuddy.validName(String(repeating: "a", count: 65)), CrewBuddy.validName("clawd_2") else {
    fatalError("FAIL crew lifecycle and validated names")
}
expectEqual(try CrewBuddy.decodeList(Data(crewJSON.replacingOccurrences(of: "buddy-1", with: "../escape").utf8)).map(\.name), [], "reject unsafe registry paths")
let noNotch = NotchOverlayLayout(collapsedSize: CGSize(width: 240, height: 28), notchExclusionSize: .zero, activationSize: CGSize(width: 240, height: 28), topInset: 28)
expectEqual(noNotch.frame(for: .collapsed, screenFrame: m3AirScreenFrame, visibleFrame: m3AirVisibleFrame).maxY, 928, "plain screen bar below menu")
expectEqual(noNotch.activationFrame(screenFrame: m3AirScreenFrame).maxY, 928, "plain screen hit area follows bar")
let finishedCrew = try CrewBuddy.decodeList(Data(crewJSON.replacingOccurrences(of: "working", with: "done").utf8))
var lifetime = CrewBarLifetime()
let now = Date(timeIntervalSince1970: 1000)
lifetime.update(finishedCrew, now: now)
lifetime.update(finishedCrew, now: now.addingTimeInterval(119))
guard lifetime.isVisible(finishedCrew[0], now: now.addingTimeInterval(119)),
      !lifetime.isVisible(finishedCrew[0], now: now.addingTimeInterval(120)) else { fatalError("FAIL finish expiry must not reset on polling") }
lifetime.update(decodedCrew, now: now.addingTimeInterval(121))
guard lifetime.isVisible(decodedCrew[0], now: now.addingTimeInterval(500)), lifetime.finishedAt.isEmpty else { fatalError("FAIL active buddy resets expiry") }
lifetime.update(finishedCrew, now: now.addingTimeInterval(501))
lifetime.update([], now: now.addingTimeInterval(502))
guard lifetime.finishedAt.isEmpty else { fatalError("FAIL removed buddy clears expiry") }
print("notchTermCoreChecks passed")
