import Foundation
import Testing

@testable import SixFour

@MainActor
@Suite struct MoveFeedbackTests {
    private func makeStore(
        moves: [String] = [],
        commentsEnabled: Bool = true,
        persistence: MockPersistence = MockPersistence()
    ) throws -> ReduxStore<AppState> {
        var game = GameState.initial
        game.board = try ChessBoard.fromMoveHistory(moves)
        game.mode = .ai(AIConfig(whiteEnabled: false, blackEnabled: false, difficulty: .medium))
        let context = SynchronousDispatchContext(dispatcher: nil)
        let store = ReduxStore(
            initialState: AppState(gameState: game, uiState: .initial),
            reducer: appMutationReducer(),
            actionReducer: appActionReducer(),
            middlewares: [
                GameLogicReduxMiddleware(dispatchContext: context, commentsEnabled: { commentsEnabled }),
                EffectsReduxMiddleware(dispatchContext: context, persistence: persistence),
            ]
        )
        context.dispatcher = store
        return store
    }

    private func play(_ from: String, _ to: String, in store: ReduxStore<AppState>) throws {
        let board = store.state.gameState.board
        let moves = board.getAllLegalMoves(for: board.currentPlayer)
        let move = try #require(findMove(from: pos(from), to: pos(to), in: moves))
        store.dispatch(AppAction.game(.makeMove(move: move)))
    }

    @Test func centralPawnMoveGetsOneCommentAndResetClearsIt() throws {
        let store = try makeStore()
        try play("e2", "e4", in: store)
        #expect(store.state.gameState.board.moveHistory == ["e4"])
        #expect(store.state.uiState.currentMoveComment?.message == "moveComment.center".localized)
        store.dispatch(AppAction.game(.resetGame))
        #expect(store.state.uiState.currentMoveComment == nil)
    }

    @Test func captureWithCheckGetsLocalizedComment() throws {
        let store = try makeStore(moves: ["e4", "e5", "Bc4", "Nc6"])
        try play("c4", "f7", in: store)
        let message = store.state.uiState.currentMoveComment?.message
        #expect(message == "moveComment.checkCapture".localized)
        #expect(message != "moveComment.checkCapture")
    }

    @Test func queenCapturingAnUndefendedPawnGetsAFactualComment() throws {
        let store = try makeStore(moves: ["e4", "d5", "exd5"])
        try play("d8", "d5", in: store)
        let board = store.state.gameState.board
        let replies = board.getAllLegalMoves(for: .white)
        #expect(!replies.contains { $0.to == pos("d5") })
        let comment = try #require(store.state.uiState.currentMoveComment)
        #expect(comment.quality == .neutral)
        #expect(comment.message.contains(PieceType.queen.localizedName))
        #expect(comment.message.contains(PieceType.pawn.localizedName.localizedLowercase))
        #expect(comment.message.contains("d5"))
    }

    @Test func kingTakingAnUnprotectedQueenGetsANeutralComment() throws {
        let store = try makeStore()
        let board = store.state.gameState.board
        board.state = try ChessBoard(fen: "4k3/8/8/8/8/8/P3q3/4K3 w - - 0 42").state
        try play("e1", "e2", in: store)
        let comment = try #require(store.state.uiState.currentMoveComment)
        #expect(comment.quality == .neutral)
        #expect(comment.message.contains(PieceType.queen.localizedName.localizedLowercase))
    }

    @Test func checkmateIsCommentedAndArchivedOnlyOnce() throws {
        let persistence = MockPersistence()
        let store = try makeStore(moves: ["f3", "e5", "g4"], persistence: persistence)
        try play("d8", "h4", in: store)
        let result = GameResult.checkmate(winner: .black)
        #expect(store.state.gameState.gameResult == result)
        #expect(store.state.uiState.currentMoveComment?.message == "moveComment.checkmate".localized)
        #expect(persistence.archivedGames.first?.moveCount == 4)
        #expect(persistence.archivedGames.first?.result == result)
        #expect(persistence.savedSnapshot?.isArchivedInHistory == true)
        store.dispatch(AppAction.game(.endGame(result: result)))
        #expect(persistence.archivedGames.count == 1)
    }

    @Test func failedHistoryWriteIsRetriedWhenRestoringTheFinishedGame() throws {
        let persistence = MockPersistence()
        persistence.failArchive = true
        let store = try makeStore(moves: ["f3", "e5", "g4"], persistence: persistence)
        try play("d8", "h4", in: store)
        let pending = try #require(persistence.savedSnapshot)
        #expect(persistence.archivedGames.isEmpty)
        #expect(!pending.isArchivedInHistory)
        #expect(!store.state.gameState.isArchivedInHistory)

        persistence.failArchive = false
        let restored = try makeStore(persistence: persistence)
        restored.dispatch(AppAction.game(.restoreSnapshot(snapshot: pending)))
        #expect(persistence.archivedGames.count == 1)
        #expect(persistence.archivedGames.first?.moveHistory == pending.board.moveHistory)
        let saved = try #require(persistence.savedSnapshot)
        #expect(saved.isArchivedInHistory)
        restored.dispatch(AppAction.game(.restoreSnapshot(snapshot: saved)))
        #expect(persistence.archivedGames.count == 1)
    }

    @Test func commentsRespectSettings() throws {
        let store = try makeStore(commentsEnabled: false)
        try play("e2", "e4", in: store)
        #expect(store.state.uiState.currentMoveComment == nil)
    }

    @Test func hintQuotaIsSavedBeforeNextMove() throws {
        let persistence = MockPersistence()
        let store = try makeStore(persistence: persistence)
        let move = try #require(store.state.gameState.board.getAllLegalMoves(for: .white).first)
        store.dispatch(AppAction.game(.setHint(move: move)))
        #expect(persistence.savedSnapshot?.hintsRemaining == 2)
        #expect(persistence.savedSnapshot?.board.moveHistory.isEmpty == true)
    }
}
