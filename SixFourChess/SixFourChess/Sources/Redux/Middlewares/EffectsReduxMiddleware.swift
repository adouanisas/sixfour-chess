//
//  EffectsReduxMiddleware.swift
//  SixFourChess
//
//  Post-action effects middleware (auto-trigger AI, undo, persistence)
//

import Foundation
import UIKit

/// Triggers AI turns and persists the game after the reducer has applied each action.
final class EffectsReduxMiddleware: ReduxMiddleware {
    private let persistence: GamePersistenceProtocol
    private let dispatchContext: DispatchContext

    init(
        dispatchContext: DispatchContext,
        persistence: GamePersistenceProtocol = DependencyValues.current.persistence
    ) {
        self.dispatchContext = dispatchContext
        self.persistence = persistence
    }

    func invoke(action: ReduxAction, state: AppState) -> ReduxFlow<Mutation> {
        guard let appAction = action as? AppAction,
            case .game(let gameAction) = appAction
        else {
            return emptyFlow()
        }

        let gameState = state.gameState

        // Auto-trigger AI effect.
        autoTriggerAIEffect(gameAction: gameAction, gameState: gameState)

        // Persistence effect.
        persistenceEffect(gameAction: gameAction, gameState: gameState)

        // Played games history effect.
        playedGamesHistoryEffect(gameAction: gameAction, gameState: gameState)

        return emptyFlow()
    }

    // MARK: - Auto-trigger AI Effect

    private func autoTriggerAIEffect(gameAction: GameAction, gameState: GameState) {
        switch gameAction {
        case .makeMove, .newGame, .resetGame, .restoreSnapshot:
            guard gameState.isActive, gameState.isCurrentPlayerAI, !gameState.isThinking else { return }

            // Add a delay so VoiceOver can finish announcements.
            let delay: UInt64 = UIAccessibility.isVoiceOverRunning ? 2_000_000_000 : 0 // 2 seconds if VoiceOver

            Task { @MainActor in
                if delay > 0 {
                    try? await Task.sleep(nanoseconds: delay)
                }
                dispatchContext.dispatch(AppAction.game(.triggerAIMove))
            }
        default:
            break
        }
    }

    // MARK: - Persistence Effect

    private func persistenceEffect(gameAction: GameAction, gameState: GameState) {
        switch gameAction {
        case .makeMove, .resetGame, .newGame, .changeGameMode, .changeDifficulty, .continueOffline,
            .endGame, .setHint, .setArchivedInHistory, .restoreSnapshot:
            // Snapshot now, while the shared board still belongs to this action.
            persistence.save(gameState: gameState)
        default:
            break
        }
    }

    private func playedGamesHistoryEffect(gameAction: GameAction, gameState: GameState) {
        guard !gameState.isArchivedInHistory, gameState.gameResult != nil else { return }
        switch gameAction {
        case .makeMove, .endGame, .restoreSnapshot:
            // A failed write must remain retryable. Mark this game before any reset can run.
            guard persistence.archivePlayedGame(gameState) else { return }
            dispatchContext.dispatchNow(AppAction.game(.setArchivedInHistory(true)))
        default:
            break
        }
    }
}
