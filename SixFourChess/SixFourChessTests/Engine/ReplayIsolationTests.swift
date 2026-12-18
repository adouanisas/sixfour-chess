import Foundation
import SwiftData
import Testing

@testable import SixFour

@MainActor
@Suite struct ReplayIsolationTests {
    @Test func longGameReachesItsFirstThreefoldRepetitionAtPly178() throws {
        // Each side visits all 16 pairs of knight positions before returning home.
        // A pawn move separates the tours and resets the half-move clock.
        let tour = [
            "Na3", "Na6", "Nb5", "Nb4", "Nc3", "Nc6", "Nf3", "Nf6",
            "Nb1", "Nb8", "Na3", "Na6", "Nb5", "Nb4", "Ng5", "Ng4",
            "Nc3", "Nc6", "Nb1", "Nb8", "Na3", "Na6", "Nh3", "Nh6",
            "Nb5", "Nb4", "Nc3", "Nc6", "Nb1", "Nb8", "Ng1", "Ng8",
        ]
        let pawns = [["d3", "d6"], ["d4", "d5"], ["e3", "e6"], ["e4", "e5"], ["b3", "b6"]]
        var notation = pawns.flatMap { $0 + tour }
        notation += ["Na3", "Na6", "Nb5", "Nb4", "Nc3", "Nc6", "Nb1", "Nb8"]

        let start = ContinuousClock.now
        let timeline = try ReplayTimeline.build(notation: notation, details: [], result: .drawByRepetition)
        let analysisStart = ContinuousClock.now
        _ = try ReplayTactics.analyze(timeline)
        print("Analyzed 178 plies in \(analysisStart.duration(to: .now))")
        let elapsed = start.duration(to: analysisStart)
        print("Reconstructed \(notation.count) plies from notation in \(elapsed)")

        #expect(timeline.stoppedAt == nil)
        #expect(!timeline.resultMismatch)
        #expect(timeline.recordedCount == 178)
        #expect(timeline.moments.map(\.ply) == [178])
        #expect(timeline.moments.map(\.kind) == [.repetition])
        let frames = timeline.frames
        try #require(frames.count == 179)
        #expect(frames.map(\.san) == [""] + notation)
        #expect(frames.allSatisfy { $0.state.moveHistory.isEmpty && $0.state.moveHistoryDetailed.isEmpty })

        func fen(_ ply: Int) -> String { ChessBoard(state: frames[ply].state).toFEN() }
        #expect(fen(10) == "r1bqkb1r/ppp1pppp/2np1n2/8/8/2NP1N2/PPP1PPPP/R1BQKB1R w KQkq - 8 6")
        let repeated = "rnbqkbnr/p1p2ppp/1p6/3pp3/3PP3/1P6/P1P2PPP/RNBQKBNR w KQkq -"
        #expect(fen(138) == "\(repeated) 0 70")
        #expect(fen(170) == "\(repeated) 32 86")
        #expect(fen(178) == "\(repeated) 40 90")
    }

    @Test func masterReplayLeavesLiveGameHintsAndPreferencesAlone() async throws {
        try #require(AppStorageConfiguration.current.isInMemory)
        let game = try ScreenshotScenario.finishedGame(
            moves: ["f3", "e5", "g4", "Qh4#"], difficulty: .master,
            finishedAt: Date(timeIntervalSinceReferenceDate: 900)
        )
        let store = AppReduxStore.shared
        let active = store.state.gameState
        let board = active.board.state
        let settings = UserSettingsStorage.shared
        let mode = settings.load()
        let comments = settings.loadMoveCommentsEnabled()
        let sound = settings.loadSoundEnabled()
        let context = GamePersistenceController.shared.container.mainContext
        let observer = NotificationCenter.default.addObserver(
            forName: ModelContext.willSave, object: context, queue: nil
        ) { _ in
            Issue.record("Replay triggered a save on the live game context")
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        let timeline = try ReplayTimeline.build(
            notation: game.moveHistory, details: game.moveHistoryDetailed, result: game.result
        )
        let request = UUID()
        store.dispatch(AppAction.ui(.analyzeReplay(request, timeline)))
        defer { store.dispatch(AppAction.ui(.dismissAnalysis(request))) }
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while store.state.uiState.replayAnalysis?.findings == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        let analysis = try #require(store.state.uiState.replayAnalysis)
        #expect(analysis.id == request && analysis.findings?.map(\.kind) == [.allowed])
        #expect(timeline.moments.map(\.san) == ["Qh4#"])
        let current = store.state.gameState
        #expect(current.board.state == board)
        #expect(current.mode == active.mode)
        #expect(current.hintsRemaining == active.hintsRemaining)
        #expect(current.suggestedMove == active.suggestedMove)
        #expect(current.isCalculatingHint == active.isCalculatingHint)
        #expect(settings.load()?.gameMode == mode?.gameMode)
        #expect(settings.load()?.difficulty == mode?.difficulty)
        #expect(settings.loadMoveCommentsEnabled() == comments)
        #expect(settings.loadSoundEnabled() == sound)
    }
}
