import Foundation
import Testing

@testable import SixFour

@MainActor
@Suite struct ReplayTacticsTests {
    private func analyze(_ moves: [String], fen: String? = nil) throws -> [TacticalFinding] {
        let start = try fen.map { try ChessBoard(fen: $0).state } ?? ChessState()
        let replay = try ReplayTimeline.build(notation: moves, details: [], result: nil, initial: start)
        try #require(replay.stoppedAt == nil)
        let findings = try ReplayTactics.analyze(replay)
        for finding in findings {
            guard let example = finding.solution else { continue }
            var board = replay.frames[finding.ply - 1].state
            let legal = board.getAllLegalMoves(for: board.currentPlayer)
            #expect(
                legal.contains {
                    $0.from == example.from && $0.to == example.to && $0.promotionType == example.promotionType
                })
            let applied = board.makeMove(example)
            try #require(applied)
            if finding.kind == .missed {
                #expect(board.isCheckmate(for: board.currentPlayer))
            } else {
                for reply in board.getAllLegalMoves(for: board.currentPlayer) {
                    var copy = board
                    copy.makeMove(reply)
                    #expect(!copy.isCheckmate(for: copy.currentPlayer))
                    if finding.kind == .exposed, reply.capturedPiece != nil {
                        #expect(copy.getAllLegalMoves(for: copy.currentPlayer).contains { $0.to == reply.to })
                    }
                }
            }
        }
        return findings
    }

    @Test func quietDecisionsForBothSides() throws {
        for (line, square) in [
            (["f3", "e5", "g4", "Nc6"], "h4"),
            (["e4", "f6", "d4", "g5", "Nc3"], "h5"),
        ] {
            let findings = try analyze(line)
            let allowed = try #require(findings.first { $0.kind == .allowed })
            let missed = try #require(findings.first { $0.kind == .missed })
            #expect(allowed.ply == line.count - 1 && missed.ply == line.count)
            #expect(allowed.side == missed.side.opposite)
            #expect(allowed.threat?.to.notation == square)
            #expect(allowed.solution != nil)
            #expect(missed.solution?.to.notation == square)
            #expect(missed.played.piece.type == .knight)
        }
    }

    @Test func matePlayedOrMissedWithSeveralSolutions() throws {
        let fen = "7k/1P4pp/8/8/8/8/8/4K3 w - - 0 1"
        for move in ["b8=Q#", "b8=R#"] {
            #expect(try analyze([move], fen: fen).isEmpty)
        }
        for _ in 0..<2 {
            let findings = try analyze(["Ke2"], fen: fen).filter { $0.kind == .missed }
            #expect(findings.count == 1)
            #expect(findings.first?.solution?.promotionType == .queen)
        }
        let knight = try analyze(["Ka2"], fen: "6br/5Ppk/7p/8/8/8/8/K7 w - - 0 1")
        #expect(knight.first { $0.kind == .missed }?.solution?.promotionType == .knight)
    }

    @Test func exposureAlongsideCheck() throws {
        let findings = try analyze(["e4", "e5", "Qh5", "Nc6", "Qxe5+"])
        let queen = try #require(findings.first { $0.kind == .exposed && $0.ply == 5 })
        #expect(queen.exposedSquare?.notation == "e5")
        #expect(queen.threat?.piece.type == .knight)
        #expect(queen.threat?.capturedPiece?.type == .queen)
        #expect(queen.solution != nil)
        #expect(try analyze(["e4", "e5", "Nf3", "Nc6", "Nxe5", "Nxe5"]).last?.ply != 6)
    }

    @Test func stationaryPieceAndNoRepeatedWarning() throws {
        let position = "r6k/8/8/8/8/8/N7/R6K w - - 0 1"
        let lost = try analyze(["Rb1", "Kg7", "Kh2"], fen: position)
        let exposed = lost.filter { $0.kind == .exposed && $0.side == .white }
        #expect(exposed.map(\.ply) == [1])
        #expect(exposed.first?.exposedSquare?.notation == "a2")
        #expect(try analyze(["Kh2"], fen: position).isEmpty)
        let black = try analyze(["Rb8"], fen: "r6k/n7/8/8/8/8/8/R6K b - - 0 1")
        #expect(black.first?.exposedSquare?.notation == "a7")
    }

    @Test func pinnedAttackerAndPinnedDefender() throws {
        // A rook pinned to its king cannot take the knight on a2.
        let pinned = try analyze(["Na2"], fen: "4k3/8/8/8/8/2N5/4r3/K3R3 w - - 0 1")
        #expect(!pinned.contains { $0.exposedSquare?.notation == "a2" })
        let defender = try analyze(["Na2"], fen: "r3r2k/8/8/8/8/2N5/4R3/4K3 w - - 0 1")
        #expect(defender.contains { $0.exposedSquare?.notation == "a2" })
    }

    @Test func specialMovesAndEndedGame() throws {
        let ep = try analyze(["a4"], fen: "7k/8/8/8/1p6/8/P7/7K w - - 0 1")
        #expect(ep.first?.threat?.isEnPassant == true)
        #expect(ep.first?.exposedSquare?.notation == "a4")
        #expect(try analyze(["O-O"], fen: "4k3/8/8/8/8/8/8/4K2R w K - 0 1").isEmpty)
        #expect(try analyze(["Qb6"], fen: "k7/8/3Q4/2K5/8/8/8/8 w - - 0 1").isEmpty)
        #expect(try analyze(["Rb1"], fen: "r6k/8/8/8/8/8/N7/R6K w - - 99 1").isEmpty)
    }

    @Test func forcedMateAndOnlyDefenseAgainstTwoRooks() throws {
        // The black king and bishop cover all flights. Neither pawn push stops Rb1#.
        let forced = try analyze(["a3"], fen: "1r6/8/8/8/8/6b1/P4k2/7K w - - 0 1")
        #expect(!forced.contains { $0.kind == .allowed })
        // Nb5 only stops Rb1. Nc2 can interpose on e1 against either rook.
        let both = try analyze(["Nc4"], fen: "rr6/7p/8/8/8/N5b1/5k2/7K w - - 0 1")
        let threat = try #require(both.first { $0.kind == .allowed })
        #expect(threat.solution?.to.notation == "c2")
    }

    @Test func multipleAttackersProduceOneObservationAndNoUnsafeAlternative() throws {
        // Either rook can take a3. Every other legal pawn move also leaves it exposed.
        let findings = try analyze(["a3"], fen: "r7/8/8/8/8/4r1b1/P4k2/7K w - - 0 1")
        let captures = findings.filter { $0.kind == .exposed }
        #expect(captures.count == 1)
        #expect(captures.first?.solution == nil)
    }

    @Test func replacementRookCannotCastleToMate() throws {
        let start = try ChessBoard(fen: "4rkr1/p3p1p1/8/8/8/8/6b1/4K1RR b K - 0 1").state
        let replay = try ReplayTimeline.build(
            notation: ["Bxh1", "Rxh1", "a6", "Ke2"], details: [], result: nil, initial: start
        )
        try #require(replay.stoppedAt == nil)
        #expect(replay.frames[1].state.isWhiteRookRightMoved)
        let findings = try ReplayTactics.analyze(replay)
        let missed = try #require(findings.first { $0.ply == 4 && $0.kind == .missed })
        #expect(missed.solution?.isCastling == false)
        #expect(missed.solution?.to.notation == "f1")
        let pair = try #require(ReplayComparison(missed, in: replay))
        #expect(pair.alternative.isCheckmate(for: .black))
    }

    @Test func noRepeatWhenASecondAttackerAppears() throws {
        let line = try analyze(["Be3"], fen: "r6k/8/8/8/8/8/N2B3r/6K1 w - - 0 1")
        #expect(!line.contains { $0.exposedSquare?.notation == "a2" })
    }

    @Test func truncatedAndCancelled() async throws {
        let replay = try ReplayTimeline.build(notation: ["f3", "e5", "g4", "???", "Nc6"], details: [], result: nil)
        #expect(try ReplayTactics.analyze(replay).map(\.ply) == [3])
        let task = Task { try ReplayTactics.analyze(replay) }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
