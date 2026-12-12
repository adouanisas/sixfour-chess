//
//  AccessibilityReduxMiddleware.swift
//  SixFourChess
//

import Foundation
import UIKit

final class AccessibilityReduxMiddleware: ReduxMiddleware {
    private let accessibility: AccessibilityServiceProtocol
    private let isVoiceOverRunning: () -> Bool

    init(
        accessibility: AccessibilityServiceProtocol = DependencyValues.current.accessibilityService,
        isVoiceOverRunning: @escaping () -> Bool = { UIAccessibility.isVoiceOverRunning }
    ) {
        self.accessibility = accessibility
        self.isVoiceOverRunning = isVoiceOverRunning
    }

    func invoke(action: ReduxAction, state: AppState) -> ReduxFlow<Mutation> {
        guard isVoiceOverRunning() else { return emptyFlow() }
        guard let appAction = action as? AppAction else { return emptyFlow() }

        switch appAction {
        case .game(let gameAction):
            handleGameAction(gameAction, state: state)
        case .ui(.showMoveComment(let comment)) where comment.kind == .positionalAdvice:
            // Game events already have dedicated announcements on the move itself.
            accessibility.enqueue(comment.message)
        case .ui:
            break
        }

        return emptyFlow()
    }

    private func handleGameAction(_ action: GameAction, state: AppState) {
        let gameState = state.gameState
        let mode = gameState.mode

        switch action {
        case .makeMove(let move):
            let boardAfterMove = gameState.board
            let isPlayerMove = !(mode.aiConfig?.isAIEnabled(for: move.piece.color) ?? false)

            if move.isCastling {
                accessibility.announceCastling(move: move, isPlayerMove: isPlayerMove, mode: mode)
            } else if let capturedPiece = move.capturedPiece {
                accessibility.announceCapture(move: move, capturedPiece: capturedPiece, mode: mode)
            } else {
                accessibility.announceMove(move: move, isPlayerMove: isPlayerMove, mode: mode)
            }

            if let result = gameState.gameResult {
                announceResult(result, mode: mode)
                return
            }

            if boardAfterMove.isInCheck(color: boardAfterMove.currentPlayer) {
                accessibility.announceCheck(threateningPieces: [])
            }
            accessibility.announceTurn(for: boardAfterMove.currentPlayer, mode: mode)

        case .endGame(let result):
            announceResult(result, mode: mode)

        case .promotePawn(let pieceType):
            accessibility.announcePromotion(to: pieceType.localizedName)

        default:
            break
        }
    }

    private func announceResult(_ result: GameResult, mode: GameModeState) {
        switch result {
        case .checkmate(let winner):
            accessibility.announceCheckmate(winner: winner, mode: mode)
        case .stalemate:
            accessibility.announceDraw(reason: .stalemate)
        case .drawByRepetition:
            accessibility.announceDraw(reason: .repetition)
        case .drawByFiftyMoves:
            accessibility.announceDraw(reason: .fiftyMoves)
        case .corruptedMatch:
            accessibility.announceDraw(reason: .corrupted)
        }
    }
}
