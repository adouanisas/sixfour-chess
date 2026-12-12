/// Shared facts for live feedback and analysis of a finished game.
/// Keep localization, user preferences and positional heuristics out of the engine.
nonisolated enum MoveHighlight {
    case check
    case promotion(PieceType)
    case enPassant
    case castle

    static func classify(_ move: Move, inCheck: Bool) -> Self? {
        if inCheck { return .check }
        if move.isCastling { return .castle }
        if move.isEnPassant { return .enPassant }
        if let piece = move.promotionType { return .promotion(piece) }
        return nil
    }
}

extension ChessState {
    /// The caller can reuse legal replies for the following ply.
    nonisolated func gameResult(inCheck: Bool, hasLegalMoves: Bool) -> GameResult? {
        if !hasLegalMoves {
            return inCheck ? .checkmate(winner: currentPlayer.opposite) : .stalemate
        }
        if isThreefoldRepetition() { return .drawByRepetition }
        if isFiftyMoveRule() { return .drawByFiftyMoves }
        return nil
    }
}
