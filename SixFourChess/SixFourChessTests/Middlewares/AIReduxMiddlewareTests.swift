import Testing
@testable import SixFour

@MainActor
@Suite struct AIReduxMiddlewareTests {
    private func makeStore(
        humanTurn: Bool,
        context: DispatchContext = DispatchContext(dispatcher: nil),
        persistence: MockPersistence = MockPersistence()
    ) throws -> (ReduxStore<AppState>, AIReduxMiddleware) {
        var game = GameState.initial
        game.mode = .ai(AIConfig(whiteEnabled: false, blackEnabled: true, difficulty: .expert))
        game.board = try ChessBoard.fromMoveHistory(humanTurn ? ["e4", "e5"] : ["e4"])
        let middleware = AIReduxMiddleware(dispatchContext: context)
        let store = ReduxStore(
            initialState: AppState(gameState: game, uiState: .initial),
            reducer: appMutationReducer(),
            actionReducer: appActionReducer(),
            middlewares: [middleware, EffectsReduxMiddleware(dispatchContext: context, persistence: persistence)]
        )
        context.dispatcher = store
        return (store, middleware)
    }

    @Test func resetCancelsPendingHint() async throws {
        let (store, middleware) = try makeStore(humanTurn: true)
        store.dispatch(AppAction.game(.requestHint))
        let pending = try #require(middleware.searchTask)

        store.dispatch(AppAction.game(.resetGame))
        await pending.value

        #expect(pending.isCancelled)
        #expect(!store.state.gameState.isCalculatingHint)
        #expect(store.state.gameState.hintsRemaining == 3)
    }

    @Test(arguments: [true, false])
    func immediateResetDropsQueuedBusyFlags(hint: Bool) async throws {
        let (store, middleware) = try makeStore(humanTurn: hint)
        store.dispatch(AppAction.game(hint ? .requestHint : .triggerAIMove))
        let pending = try #require(middleware.searchTask)

        store.dispatch(AppAction.game(.resetGame))
        await pending.value
        await Task { @MainActor in }.value

        #expect(pending.isCancelled)
        #expect(store.state.gameState.board.moveHistory.isEmpty)
        #expect(!store.state.gameState.isThinking)
        #expect(!store.state.gameState.isCalculatingHint)
    }

    @Test func moveAnimationCancelsPendingHintWithoutCharging() async throws {
        let persistence = MockPersistence()
        let context = DispatchContext(dispatcher: nil)
        let (store, middleware) = try makeStore(humanTurn: true, context: context, persistence: persistence)
        let move = try #require(store.state.gameState.board.getAllLegalMoves(for: .white).last)
        store.dispatch(AppAction.game(.requestHint))
        let pending = try #require(middleware.searchTask)

        // The player commits a move before the local search completes.
        store.dispatch(AppAction.ui(.animateMove(move: move)))
        await pending.value

        #expect(store.state.uiState.animatingMove != nil)
        #expect(pending.isCancelled)
        #expect(!store.state.gameState.isCalculatingHint)
        #expect(!store.state.uiState.showHintAlert)
        #expect(persistence.savedSnapshot == nil)
        store.dispatch(AppAction.game(.makeMove(move: move)))
        store.dispatch(AppAction.ui(.completeAnimatedMove))
        #expect(persistence.savedSnapshot?.hintsRemaining == 3)
    }

    @Test func openingPromotionPickerCancelsHintAndBlocksNewRequests() async throws {
        let (store, middleware) = try makeStore(humanTurn: true)
        let board = try ChessBoard(fen: TestFEN.promotionWhiteReady)
        store.state.gameState.board.state = board.state
        let promotions = board.getAllLegalMoves(for: .white).filter { $0.promotionType != nil }
        try #require(!promotions.isEmpty)
        store.dispatch(AppAction.game(.requestHint))
        let pending = try #require(middleware.searchTask)

        store.dispatch(AppAction.ui(.setPromotionAlert(moves: promotions)))
        await pending.value
        store.dispatch(AppAction.game(.requestHint))

        #expect(pending.isCancelled)
        #expect(middleware.searchTask == nil)
        #expect(!store.state.gameState.isCalculatingHint)
        #expect(store.state.gameState.hintsRemaining == 3)
        #expect(store.state.uiState.showPromotionAlert)
    }
}
