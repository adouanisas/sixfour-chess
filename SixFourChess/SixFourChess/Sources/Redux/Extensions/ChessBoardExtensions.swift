//
//  ChessBoardExtensions.swift
//  SixFourChess
//
//  Redux extensions for ChessBoard
//

import Foundation

extension ChessBoard {
    /// Check if the game has ended and return the result
    func checkGameEnd() -> GameResult? {
        state.gameResult(
            inCheck: state.isInCheck(color: currentPlayer),
            hasLegalMoves: !state.getAllLegalMoves(for: currentPlayer).isEmpty
        )
    }

    /// Check if king is in check
    func isKingInCheck(_ color: PieceColor) -> Bool {
        return isInCheck(color: color)
    }
}
