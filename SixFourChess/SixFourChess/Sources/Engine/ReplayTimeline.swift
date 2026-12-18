import Foundation

/// A display-only snapshot. Index zero always represents the starting position.
nonisolated struct ReplayFrame: Sendable {
    let state: ChessState
    let san: String
    let moment: ReplayMoment?
}

nonisolated struct ReplayMoment: Identifiable, Sendable {
    enum Kind: Sendable {
        case checkmate, stalemate, repetition, fiftyMoves
        case check, promotion, enPassant, kingSideCastle, queenSideCastle
    }

    var id: Int { ply }
    let ply: Int
    let move: Move
    let san: String
    let kind: Kind
    let isCheck: Bool
    let isDirectCheck: Bool

    static func classify(_ move: Move, inCheck: Bool, end: GameResult?) -> Kind? {
        switch end {
        case .checkmate: return .checkmate
        case .stalemate: return .stalemate
        case .drawByRepetition: return .repetition
        case .drawByFiftyMoves: return .fiftyMoves
        case .corruptedMatch: return nil
        case nil: break
        }
        switch MoveHighlight.classify(move, inCheck: inCheck) {
        case .check: return .check
        case .promotion: return .promotion
        case .enPassant: return .enPassant
        case .castle: return move.to.col > move.from.col ? .kingSideCastle : .queenSideCastle
        case nil: return nil
        }
    }
}

/// Pure reconstruction from archive values. Never reuse the live board or stored undo data.
nonisolated struct ReplayTimeline: Sendable {
    let frames: [ReplayFrame]
    let recordedCount: Int
    let stoppedAt: Int?
    let resultMismatch: Bool
    let moments: [ReplayMoment]

    static func build(
        notation: [String], details: [Move], result: GameResult?, initial: ChessState = ChessState()
    ) throws -> Self {
        try Task.checkCancellation()
        var state = initial
        var frames = [ReplayFrame(state: state.replayPosition, san: "", moment: nil)]
        var legal = state.getAllLegalMoves(for: state.currentPlayer)
        var end: GameResult?
        var mismatch = false

        for (index, text) in notation.enumerated() {
            try Task.checkCancellation()
            let detail = details.indices.contains(index) ? details[index] : nil
            guard end == nil,
                let resolved = ReplayNotation.resolve(text, detail: detail, legal: legal, state: state),
                state.makeMove(resolved.move)
            else { break }

            let ply = index + 1
            let move = resolved.move
            let position = state.replayPosition
            let inCheck = position.isInCheck(color: position.currentPlayer)
            legal = position.getAllLegalMoves(for: position.currentPlayer)
            end = state.gameResult(inCheck: inCheck, hasLegalMoves: !legal.isEmpty)
            let suffix = inCheck ? (legal.isEmpty ? "#" : "+") : ""
            guard resolved.suffix.isEmpty || resolved.suffix == suffix else { break }

            let complete = ply == notation.count && details.count <= notation.count
            let confirmedEnd = complete && end == result
            mismatch = complete && end != result
            // A terminal position followed by more moves is a truncated game, not a
            // confirmed ending. Keep the board available but never infer a result.
            let unconfirmed = end != nil && !confirmedEnd
            let san = resolved.base + (unconfirmed ? "" : suffix)
            let kind = unconfirmed ? nil : ReplayMoment.classify(move, inCheck: inCheck, end: end)
            let moment = kind.map {
                ReplayMoment(
                    ply: ply, move: move, san: san, kind: $0, isCheck: inCheck,
                    isDirectCheck: inCheck && position.checkDelivered(from: move.to))
            }
            frames.append(ReplayFrame(state: position, san: san, moment: moment))
        }

        let stopped = frames.count - 1 < max(notation.count, details.count)
        return Self(
            frames: frames, recordedCount: notation.count, stoppedAt: stopped ? frames.count : nil,
            resultMismatch: !stopped && (mismatch || (notation.isEmpty && result != nil)),
            moments: frames.compactMap(\.moment)
        )
    }
}

private extension ChessState {
    /// Keep a single growing history for repetition checks, not a copy per frame.
    nonisolated var replayPosition: ChessState {
        var copy = self
        copy.moveHistory = []
        copy.moveHistoryDetailed = []
        return copy
    }

    nonisolated func checkDelivered(from square: Position) -> Bool {
        guard let king = kingPosition(for: currentPlayer), let piece = piece(at: square) else { return false }
        return MoveGenerator.generatePseudoLegalMoves(for: piece, at: square, on: self)
            .contains { $0.to == king }
    }
}
