import Foundation
import XCTest
@testable import JarvisCore

/// Taking the mouse pauses the task instead of killing it.
final class AgentCorePauseTests: XCTestCase {

    func testMouseBetweenClicksPausesOnlyTheForegroundTaskOnce() {
        let id = UUID(), start = CGPoint(x: 20, y: 10), far = CGPoint(x: 200, y: 10)
        var mouse = InputInjector.MouseTakeover(taskID: id, betweenActions: true)
        mouse.begin(at: start)
        mouse.record(start, at: 1, acting: true)
        mouse.end()
        XCTAssertNil(mouse.takeover(at: far, now: 1.01))
        XCTAssertNil(mouse.takeover(at: CGPoint(x: 24, y: 10), now: 1.1))
        XCTAssertEqual(mouse.takeover(at: far, now: 1.2), id)
        XCTAssertNil(mouse.takeover(at: far, now: 1.3))

        mouse = InputInjector.MouseTakeover(taskID: id, betweenActions: false)
        mouse.record(start, at: 2, acting: true)
        mouse.end()
        XCTAssertNil(mouse.takeover(at: far, now: 2.2))
    }

    func testPointerRestoreCannotRearmAConfirmationOrFinishedTask() {
        let id = UUID(), origin = CGPoint.zero, far = CGPoint(x: 200, y: 10)
        var mouse = InputInjector.MouseTakeover(taskID: id, betweenActions: true)
        mouse.begin(at: origin)
        mouse.end()
        mouse.record(far, at: 1, acting: false)
        XCTAssertNil(mouse.takeover(at: far, now: 1.1))
        mouse.disarm()
        mouse.record(origin, at: 2, acting: false)
        XCTAssertNil(mouse.takeover(at: far, now: 2.1))
        mouse.begin(at: far)
        mouse.end()
        XCTAssertEqual(mouse.takeover(at: origin, now: 3), id)
        mouse = InputInjector.MouseTakeover()
        mouse.begin(at: origin)
        mouse.record(origin, at: 4, acting: true)
        XCTAssertNil(mouse.takeover(at: far, now: 4.1))
    }

    func testContinueStyleCommandsResume() {
        for phrase in ["continue", "Continue.", "resume", "keep going", "go ahead", "carry on", "proceed",
                       "ok continue", "okay, keep going please", "Benson, continue", "yes go on",
                       "continue where you left off", "you can continue now"] {
            XCTAssertTrue(PausePolicy.isResumeCommand(phrase, wakeWord: "benson"), phrase)
        }
        // A custom wake word is stripped the same way.
        XCTAssertTrue(PausePolicy.isResumeCommand("Friday, resume", wakeWord: "Friday"))
    }

    func testMultiWordCustomWakeWordsAreStrippedInResumeCommand() {
        XCTAssertTrue(PausePolicy.isResumeCommand("Hey Friday, continue", wakeWord: "hey friday"))
        XCTAssertTrue(PausePolicy.isResumeCommand("hey friday keep going please", wakeWord: "Hey Friday"))
        XCTAssertTrue(PausePolicy.isResumeCommand("Friday, resume", wakeWord: "hey friday"))
        XCTAssertTrue(PausePolicy.isResumeCommand("My computer, carry on", wakeWord: "my computer"))
        XCTAssertTrue(PausePolicy.isResumeCommand("ok, hey friday, proceed", wakeWord: "hey friday"))
        XCTAssertFalse(PausePolicy.isResumeCommand("hey friday", wakeWord: "hey friday"))
        XCTAssertFalse(PausePolicy.isResumeCommand("hey friday, go ahead and delete it", wakeWord: "hey friday"))
    }

    func testRealInstructionsAreNotMistakenForResume() {
        for phrase in ["continue to the next page and export it", "open Spotify", "stop", "wait",
                       "resume the download in Safari and then quit", "what are you doing", "",
                       "continue reading the second article", "go ahead and delete it"] {
            XCTAssertFalse(PausePolicy.isResumeCommand(phrase, wakeWord: "benson"), phrase)
        }
    }

    func testStepsSkippedByAPauseAreReportedAsNotExecuted() {
        let lines = PausePolicy.notExecutedLines(for: [
            ActionStep(op: "type_text", text: "hello"),
            ActionStep(op: "key", key: "return")
        ])
        XCTAssertEqual(lines, [
            "ERR type_text: not executed: paused because the user took the mouse",
            "ERR key: not executed: paused because the user took the mouse"
        ])
    }

    func testPausedLabelIsInThePillVocabularyAndHasNoEmDash() {
        XCTAssertEqual(PausePolicy.pausedStatusLabel, "Paused")
        XCTAssertTrue(StatusPillController.allowedActingLabels.contains(PausePolicy.pausedStatusLabel))
        XCTAssertEqual(
            StatusPillController.resolvedStatusTitle(
                phase: .acting,
                liveStatusText: PausePolicy.pausedStatusLabel,
                isScreenRecording: false,
                recordingCountdown: nil,
                isGuideActive: false,
                guideProgressLabel: ""
            ),
            "Paused"
        )
        XCTAssertFalse(PausePolicy.pausedStatusLabel.contains("\u{2014}"))
        XCTAssertFalse(PausePolicy.resumeNote.contains("\u{2014}"))
        XCTAssertGreaterThanOrEqual(PausePolicy.expirySeconds, 60)
    }

    @MainActor
    func testPauseWithNoRunningTaskDoesNothingAndResumeIsSafe() {
        // No task is running in tests: taking the mouse must not leave a paused state behind.
        let orchestrator = JarvisOrchestrator.shared
        XCTAssertFalse(orchestrator.hasRunningTask)
        orchestrator.pauseForUserTakeover()
        XCTAssertFalse(orchestrator.isPausedByUser)
        XCTAssertFalse(AppState.shared.pausedByUserTakeover)
        orchestrator.resumeFromUserPause()
        XCTAssertFalse(orchestrator.isPausedByUser)
    }

}
