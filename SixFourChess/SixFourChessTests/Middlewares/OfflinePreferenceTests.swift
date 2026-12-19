import Foundation
import Testing

@testable import SixFour

@MainActor
@Suite struct OfflinePreferenceTests {
    @Test func whiteAIControlsTheFirstMoveEvenWhenAwaitingRetry() {
        var game = GameState.initial
        game.mode = .from(legacyMode: .playerVsAI, difficulty: .master)
        #expect(!game.isDifficultyLocked)
        game.mode = .ai(AIConfig(whiteEnabled: true, blackEnabled: false, difficulty: .master))
        #expect(game.isDifficultyLocked)
        game.isThinking = true
        #expect(game.isDifficultyLocked)
    }

    @Test(arguments: [CloudAIFailure.Operation.hint, .aiMove])
    func expertAppliesOnlyToTheCurrentGame(operation: CloudAIFailure.Operation) throws {
        let config = AppStorageConfiguration(arguments: ["--isolated-storage"])
        let settings = UserSettingsStorage(defaults: config.preferences)
        settings.save(gameMode: .playerVsAI, difficulty: .master)
        let persistence = MockPersistence()
        let context = DispatchContext(dispatcher: nil)
        var game = GameState.initial
        game.mode = .from(legacyMode: .playerVsAI, difficulty: .master)
        game.board = try ChessBoard.fromMoveHistory(operation == .hint ? ["e4", "e5"] : ["e4"])
        let store = ReduxStore(
            initialState: AppState(gameState: game, uiState: .initial),
            reducer: appMutationReducer(), actionReducer: appActionReducer(),
            middlewares: [
                SettingsReduxMiddleware(storage: settings),
                EffectsReduxMiddleware(dispatchContext: context, persistence: persistence),
            ]
        )
        context.dispatcher = store
        let error = CloudAIFailure(operation: operation, isNetwork: true)
        store.dispatch(AppAction.ui(.setCloudError(error)))
        store.dispatch(error.recoveryActions(offline: true))
        #expect(store.state.gameState.difficulty == .expert)
        #expect(settings.load()?.difficulty == .master)

        let snapshot = try #require(persistence.savedSnapshot)
        let data = try JSONEncoder().encode(snapshot)
        let restored = try JSONDecoder().decode(GameStateSnapshot.self, from: data)
        store.dispatch(AppAction.game(.restoreSnapshot(snapshot: restored)))
        #expect(store.state.gameState.difficulty == .expert)
        store.dispatch(AppAction.game(.resetGame))
        #expect(store.state.gameState.difficulty == .master)
        #expect(store.state.gameState.mode.aiConfig?.nextGameDifficulty == nil)
        #expect(persistence.savedSnapshot?.mode.aiConfig?.difficulty == .master)

        // An explicit choice in Settings still changes the following games.
        store.dispatch(AppAction.game(.restoreSnapshot(snapshot: restored)))
        store.dispatch(AppAction.game(.endGame(result: .stalemate)))
        #expect(!store.state.gameState.isDifficultyLocked)
        store.dispatch(AppAction.game(.changeDifficulty(difficulty: .easy)))
        store.dispatch(AppAction.game(.resetGame))
        #expect(store.state.gameState.difficulty == .easy)
        #expect(settings.load()?.difficulty == .easy)
    }
}
