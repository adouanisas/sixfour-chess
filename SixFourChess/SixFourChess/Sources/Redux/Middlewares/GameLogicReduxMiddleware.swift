//
//  GameLogicReduxMiddleware.swift
//  SixFourChess
//
//  Game Logic Middleware using ReduxMiddleware pattern
//

import Foundation
import UIKit

/// Computes legal destinations, handles promotion and comments on the reduced position.
final class GameLogicReduxMiddleware: ReduxMiddleware {
    private let dispatchContext: DispatchContext
    @Dependency(\.accessibilityService) private var accessibility

    private let commentsEnabled: () -> Bool
    private var commentTimer: Task<Void, Never>?

    init(
        dispatchContext: DispatchContext,
        commentsEnabled: @escaping () -> Bool = { UserSettingsStorage.shared.loadMoveCommentsEnabled() }
    ) {
        self.dispatchContext = dispatchContext
        self.commentsEnabled = commentsEnabled
    }

    func invoke(action: ReduxAction, state: AppState) -> ReduxFlow<Mutation> {
        guard let appAction = action as? AppAction,
            case .game(let gameAction) = appAction
        else {
            return emptyFlow()
        }

        let gameState = state.gameState

        switch gameAction {
        case .selectSquare(let position):
            // When a square is selected, calculate available moves
            if let piece = gameState.board.piece(at: position),
                piece.color == gameState.board.currentPlayer
            {
                let allMoves = gameState.board.getAllLegalMoves(for: piece.color)
                let movesForPiece = allMoves.filter { $0.from == position }
                Logger.debug(
                    "Selected \(piece.type) at \(position.notation) - \(movesForPiece.count) moves available", subsystem: .game)

                // Always show available move dots on the board.
                // For promotion moves, deduplicate by destination (engine generates 4 per square).
                var seenDestinations = Set<Position>()
                let dedupedMoves = movesForPiece.filter { seenDestinations.insert($0.to).inserted }
                dispatchContext.dispatch(AppAction.game(.setAvailableMoves(moves: dedupedMoves)))

                // VoiceOver: Announce available moves
                if UIAccessibility.isVoiceOverRunning {
                    let pieceName = piece.type.localizedName
                    let destinations = dedupedMoves.map { $0.to.notation }
                    accessibility.announceAvailableMoves(
                        piece: pieceName,
                        from: position.notation,
                        moves: destinations
                    )
                }
            }
            return emptyFlow()

        case .makeMove(let move):
            commentTimer?.cancel()
            guard commentsEnabled() else {
                if state.uiState.currentMoveComment != nil {
                    dispatchContext.dispatch(AppAction.ui(.clearMoveComment))
                }
                return emptyFlow()
            }

            // ReduxStore runs the reducer before delivering the action to middleware.
            let comment = MoveCommentaryService().analyze(
                move: move, stateAfter: gameState.board.state, result: gameState.gameResult
            )
            dispatchContext.dispatch(AppAction.ui(.showMoveComment(comment)))
            commentTimer = Task { [dispatchContext] in
                do {
                    try await Task.sleep(for: .seconds(3))
                    dispatchContext.dispatch(AppAction.ui(.clearMoveComment))
                } catch {
                    // A newer comment or game replaced this one.
                }
            }
            return emptyFlow()

        case .newGame, .resetGame, .restoreSnapshot:
            commentTimer?.cancel()
            if state.uiState.currentMoveComment != nil {
                dispatchContext.dispatch(AppAction.ui(.clearMoveComment))
            }
            return emptyFlow()

        case .promotePawn(let pieceType):
            // Find the promotion move with the selected piece type.
            if let moves = state.uiState.promotionMoves.first(where: { move in
                move.promotionType == pieceType
            }) {
                Logger.info("Pawn promoted to \(pieceType)", subsystem: .game)
                dispatchContext.dispatch(AppAction.ui(.setPromotionAlert(moves: [])))
                dispatchContext.dispatch(AppAction.game(.makeMove(move: moves)))
            }
            return emptyFlow()

        default:
            return emptyFlow()
        }
    }

}
