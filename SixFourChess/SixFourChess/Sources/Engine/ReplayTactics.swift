import Foundation

/// One finding may share a ply with a check, a second category or a second exposed piece.
nonisolated struct TacticalFinding: Sendable, Equatable {
    enum Kind: String, Sendable, CaseIterable {
        case missed, allowed, exposed
    }

    let ply: Int
    let played: Move
    let kind: Kind
    let threat: Move?
    let solution: Move?

    var side: PieceColor { played.piece.color }
    var exposedSquare: Position? { threat.map(Self.target) }

    static func target(_ capture: Move) -> Position {
        capture.isEnPassant ? Position(row: capture.from.row, col: capture.to.col) : capture.to
    }
}

/// All calculations use validated archive moves and value copies of the board.
/// The generator's board order breaks ties, never a timestamp, hash or Set order.
nonisolated enum ReplayTactics {
    static func analyze(_ replay: ReplayTimeline) throws -> [TacticalFinding] {
        try Task.checkCancellation()
        var state = replay.frames[0].state
        var findings: [TacticalFinding] = []
        var legal = state.getAllLegalMoves(for: state.currentPlayer)
        var mate = try matingMove(in: state, legal: legal)
        for ply in replay.frames.indices.dropFirst() {
            try Task.checkCancellation()
            guard let played = replay.frames[ply].state.lastMove else { break }
            var next = state
            guard next.makeMove(played) else { break }
            let replies = next.getAllLegalMoves(for: next.currentPlayer)
            let end = next.gameResult(inCheck: next.isInCheck(color: next.currentPlayer),
                                      hasLegalMoves: !replies.isEmpty)
            if let mate, end != .checkmate(winner: state.currentPlayer) {
                findings.append(.init(ply: ply, played: played, kind: .missed, threat: nil, solution: mate))
            }
            guard end == nil else { break }

            let threat = try matingMove(in: next, legal: replies)
            let captures = try unprotected(in: next, legal: replies)
            if threat != nil || !captures.isEmpty {
                // In the before-position compare the opponent's attacks, without
                // granting them the mover's en passant right.
                var before = state
                before.currentPlayer = next.currentPlayer
                before.enPassantTarget = nil
                let old = try unprotected(in: before, legal: before.getAllLegalMoves(for: before.currentPlayer))
                let new = captures.filter { capture in
                    !old.contains { sameThreat($0, capture) }
                }
                if threat != nil || !new.isEmpty {
                    let choices = try alternatives(in: state, legal: legal, played: played,
                                                   needCaptureDefense: !new.isEmpty)
                    if let threat, let defense = choices.defense {
                        findings.append(.init(ply: ply, played: played, kind: .allowed,
                                              threat: threat, solution: defense))
                    }
                    var seen = Set<Position>()
                    for capture in new where seen.insert(TacticalFinding.target(capture)).inserted {
                        findings.append(.init(ply: ply, played: played, kind: .exposed,
                                              threat: capture, solution: choices.safe))
                    }
                }
            }
            state = next
            legal = replies
            mate = threat
        }
        try Task.checkCancellation()
        return findings
    }

    private static func sameThreat(_ lhs: Move, _ rhs: Move) -> Bool {
        lhs.from == rhs.from && lhs.to == rhs.to && lhs.isEnPassant == rhs.isEnPassant &&
            lhs.capturedPiece?.type == rhs.capturedPiece?.type && lhs.promotionType == rhs.promotionType
    }

    private static func matingMove(in state: ChessState, legal: [Move]) throws -> Move? {
        for move in legal {
            try Task.checkCancellation()
            var copy = state
            if copy.makeMove(move), copy.isCheckmate(for: copy.currentPlayer) { return move }
        }
        return nil
    }

    private static func unprotected(in state: ChessState, legal: [Move]) throws -> [Move] {
        try legal.filter { move in
            guard let victim = move.capturedPiece, victim.type != .king else { return false }
            try Task.checkCancellation()
            var copy = state
            guard copy.makeMove(move) else { return false }
            return !copy.getAllLegalMoves(for: copy.currentPlayer).contains {
                $0.capturedPiece != nil && TacticalFinding.target($0) == move.to
            }
        }
    }

    private static func alternatives(
        in state: ChessState, legal: [Move], played: Move, needCaptureDefense: Bool
    ) throws -> (defense: Move?, safe: Move?) {
        var defense: Move?
        for move in legal {
            try Task.checkCancellation()
            if move.from == played.from && move.to == played.to && move.promotionType == played.promotionType {
                continue
            }
            var copy = state
            guard copy.makeMove(move) else { continue }
            let replies = copy.getAllLegalMoves(for: copy.currentPlayer)
            let end = copy.gameResult(inCheck: copy.isInCheck(color: copy.currentPlayer),
                                      hasLegalMoves: !replies.isEmpty)
            if end != nil { return (defense ?? move, move) }
            guard try matingMove(in: copy, legal: replies) == nil else { continue }
            defense = defense ?? move
            if !needCaptureDefense { break }
            // Conservative: offer an example only if no unreciprocated capture remains.
            if try unprotected(in: copy, legal: replies).isEmpty { return (defense, move) }
        }
        return (defense, nil)
    }
}

/// Both snapshots are immutable. Repeated switches only change which one is shown.
nonisolated struct ReplayComparison: Identifiable, Sendable {
    let id: Int
    let recorded: ChessState
    let alternative: ChessState
    let played: Move
    let solution: Move

    init?(_ finding: TacticalFinding, in timeline: ReplayTimeline) {
        let ply = finding.ply
        guard ply > 0, timeline.frames.indices.contains(ply),
              let solution = finding.solution,
              timeline.frames[ply].state.lastMove == finding.played else { return nil }
        var copy = timeline.frames[ply - 1].state
        guard copy.makeMove(solution) else { return nil }
        self.id = ply
        self.recorded = timeline.frames[ply].state
        self.alternative = copy
        self.played = finding.played
        self.solution = solution
    }
}
