import Testing
@testable import SixFour

@MainActor
@Suite struct AIReduxMiddlewareTests {
    private func makeStore(
        humanTurn: Bool,
        cloudSearch: @escaping AIReduxMiddleware.CloudSearch
    ) throws -> (ReduxStore<AppState>, AIReduxMiddleware) {
        var game = GameState.initial
        game.mode = .ai(AIConfig(whiteEnabled: false, blackEnabled: true, difficulty: .master))
        game.board = try ChessBoard.fromMoveHistory(humanTurn ? ["e4", "e5"] : ["e4"])
        let context = SynchronousDispatchContext(dispatcher: nil)
        let middleware = AIReduxMiddleware(dispatchContext: context, cloudSearch: cloudSearch)
        let store = ReduxStore(
            initialState: AppState(gameState: game, uiState: .initial),
            reducer: appMutationReducer(),
            actionReducer: appActionReducer(),
            middlewares: [middleware]
        )
        context.dispatcher = store
        return (store, middleware)
    }

    @Test(arguments: [true, false])
    func retryRepeatsOnlyTheFailedOperation(hint: Bool) async throws {
        var attempts = 0
        let (store, middleware) = try makeStore(humanTurn: hint) { _, board in
            attempts += 1
            if attempts == 1 { return hint ? .networkError : .apiError }
            guard let move = board.getAllLegalMoves(for: board.currentPlayer).first else {
                return .apiError
            }
            return .success(move)
        }
        let before = store.state.gameState.board.toFEN()
        store.dispatch(AppAction.game(hint ? .requestHint : .triggerAIMove))
        await middleware.searchTask?.value

        let failure = try #require(store.state.uiState.cloudError)
        #expect(failure.operation == (hint ? .hint : .aiMove))
        #expect(failure.isNetwork == hint)
        #expect(!store.state.gameState.isThinking)
        #expect(!store.state.gameState.isCalculatingHint)
        #expect(store.state.gameState.hintsRemaining == 3)

        store.dispatch(failure.recoveryActions(offline: false))
        await middleware.searchTask?.value
        #expect(attempts == 2)
        #expect(store.state.uiState.cloudError == nil)
        #expect(store.state.gameState.difficulty == .master)
        #expect(store.state.gameState.board.toFEN() == before)
        #expect(store.state.gameState.hintsRemaining == (hint ? 2 : 3))
        #expect((store.state.gameState.suggestedMove != nil) == hint)
        #expect(store.state.uiState.showHintAlert == hint)
        #expect((store.state.uiState.animatingMove != nil) == !hint)
    }

    @Test(arguments: [true, false])
    func localRecoveryStartsExpertSearchOnSamePosition(hint: Bool) throws {
        let (store, middleware) = try makeStore(humanTurn: hint) { _, _ in
            Issue.record("Local recovery must not contact Stockfish")
            return .networkError
        }
        let failure = CloudAIFailure(operation: hint ? .hint : .aiMove, isNetwork: true)
        store.dispatch(AppAction.ui(.setCloudError(failure)))
        let before = store.state.gameState.board.toFEN()
        let history = store.state.gameState.board.moveHistory

        store.dispatch(failure.recoveryActions(offline: true))
        // Verify the search that was started, without running a full Expert search.
        defer { middleware.searchTask?.cancel() }
        #expect(middleware.searchTask != nil)
        #expect(store.state.uiState.cloudError == nil)
        #expect(store.state.gameState.difficulty == .expert)
        #expect(store.state.gameState.board.toFEN() == before)
        #expect(store.state.gameState.board.moveHistory == history)
        #expect(store.state.gameState.isCalculatingHint == hint)
        #expect(store.state.gameState.isThinking == !hint)
        #expect(store.state.gameState.hintsRemaining == 3)
    }

    @Test func resetClearsErrorAndCancelsPendingHint() async throws {
        let (store, middleware) = try makeStore(humanTurn: true) { _, _ in .networkError }
        store.dispatch(AppAction.game(.requestHint))
        await middleware.searchTask?.value
        #expect(store.state.uiState.cloudError != nil)
        store.dispatch(AppAction.game(.resetGame))
        #expect(store.state.uiState.cloudError == nil)

        store.dispatch(AppAction.game(.requestHint))
        let pending = try #require(middleware.searchTask)
        store.dispatch(AppAction.game(.resetGame))
        await pending.value
        #expect(pending.isCancelled)
        #expect(!store.state.gameState.isCalculatingHint)
        #expect(store.state.uiState.cloudError == nil)
        #expect(store.state.gameState.hintsRemaining == 3)
    }
}
