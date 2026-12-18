import Testing

@testable import SixFour

@MainActor
@Suite struct CastlingTests {

    @Test func kingsideCastlingGenerated() throws {
        let board = try ChessBoard(fen: TestFEN.castlingBothSides)
        let moves = board.getAllLegalMoves(for: .white)
        let castling = findMove(from: pos("e1"), to: pos("g1"), in: moves)
        #expect(castling != nil)
        #expect(castling!.isCastling)
    }

    @Test func queensideCastlingGenerated() throws {
        let board = try ChessBoard(fen: TestFEN.castlingBothSides)
        let moves = board.getAllLegalMoves(for: .white)
        let castling = findMove(from: pos("e1"), to: pos("c1"), in: moves)
        #expect(castling != nil)
        #expect(castling!.isCastling)
    }

    @Test func kingsideCastlingExecution() throws {
        let board = try ChessBoard(fen: TestFEN.castlingBothSides)
        let moves = board.getAllLegalMoves(for: .white)
        let castling = findMove(from: pos("e1"), to: pos("g1"), in: moves)!
        board.makeMove(castling)

        #expect(board.piece(at: pos("g1"))?.type == .king)
        #expect(board.piece(at: pos("f1"))?.type == .rook)
        #expect(board.piece(at: pos("e1")) == nil)
        #expect(board.piece(at: pos("h1")) == nil)
    }

    @Test func queensideCastlingExecution() throws {
        let board = try ChessBoard(fen: TestFEN.castlingBothSides)
        let moves = board.getAllLegalMoves(for: .white)
        let castling = findMove(from: pos("e1"), to: pos("c1"), in: moves)!
        board.makeMove(castling)

        #expect(board.piece(at: pos("c1"))?.type == .king)
        #expect(board.piece(at: pos("d1"))?.type == .rook)
        #expect(board.piece(at: pos("e1")) == nil)
        #expect(board.piece(at: pos("a1")) == nil)
    }

    @Test func castlingUndoRestoresKingAndRook() throws {
        let board = try ChessBoard(fen: TestFEN.castlingBothSides)
        let moves = board.getAllLegalMoves(for: .white)
        let castling = findMove(from: pos("e1"), to: pos("g1"), in: moves)!
        board.makeMove(castling)
        board.undoLastMove()

        #expect(board.piece(at: pos("e1"))?.type == .king)
        #expect(board.piece(at: pos("h1"))?.type == .rook)
        #expect(board.piece(at: pos("g1")) == nil)
        #expect(board.piece(at: pos("f1")) == nil)
        #expect(!board.state.isWhiteKingMoved)
        #expect(!board.state.isWhiteRookRightMoved)
    }

    @Test func castlingBlockedByKingMoved() throws {
        let board = try ChessBoard(fen: TestFEN.castlingNone)
        let moves = board.getAllLegalMoves(for: .white)
        let castlingMoves = moves.filter { $0.isCastling }
        #expect(castlingMoves.isEmpty)
    }

    @Test func castlingBlockedByPieceInWay() throws {
        let board = try ChessBoard(fen: TestFEN.castlingBlockedByPiece)
        let moves = board.getAllLegalMoves(for: .white)
        let kingsideCastling = findMove(from: pos("e1"), to: pos("g1"), in: moves)
        #expect(kingsideCastling == nil)
    }

    @Test func castlingBlockedThroughCheck() throws {
        let board = try ChessBoard(fen: TestFEN.castlingThroughCheck)
        let moves = board.getAllLegalMoves(for: .white)
        let kingsideCastling = findMove(from: pos("e1"), to: pos("g1"), in: moves)
        #expect(kingsideCastling == nil)
    }

    @Test(arguments: [
        // The e-pawn attacks both empty transit squares (d and f).
        ("4k3/8/8/8/8/8/4p3/R3K2R w KQ - 0 42", [String]()),
        ("r3k2r/4P3/8/8/8/8/8/4K3 b kq - 0 42", [String]()),
        // The c- and g-pawns each attack only one of the two king paths.
        ("4k3/8/8/8/8/8/2p5/R3K2R w KQ - 0 42", ["g1"]),
        ("r3k2r/2P5/8/8/8/8/8/4K3 b kq - 0 42", ["g8"]),
        ("4k3/8/8/8/8/8/6p1/R3K2R w KQ - 0 42", ["c1"]),
        ("r3k2r/6P1/8/8/8/8/8/4K3 b kq - 0 42", ["c8"]),
        // The a-pawn attacks b, which only the rook crosses.
        ("4k3/8/8/8/8/8/p7/R3K2R w KQ - 0 42", ["c1", "g1"]),
        ("r3k2r/P7/8/8/8/8/8/4K3 b kq - 0 42", ["c8", "g8"]),
    ])
    func castlingRespectsPawnAttacks(fen: String, expectedDestinations: [String]) throws {
        let board = try ChessBoard(fen: fen)
        #expect(!board.isInCheck(color: board.currentPlayer))
        let destinations = board.getAllLegalMoves(for: board.currentPlayer)
            .filter(\.isCastling)
            .map { $0.to.notation }
            .sorted()
        #expect(destinations == expectedDestinations)
    }

    @Test func castlingBlockedWhileInCheck() throws {
        let board = try ChessBoard(fen: TestFEN.castlingWhileInCheck)
        #expect(board.isInCheck(color: .white))
        let moves = board.getAllLegalMoves(for: .white)
        let castlingMoves = moves.filter { $0.isCastling }
        #expect(castlingMoves.isEmpty)
    }

    @Test func blackKingsideCastling() throws {
        let board = try ChessBoard(fen: TestFEN.castlingBothSidesBlack)
        let moves = board.getAllLegalMoves(for: .black)
        let castling = findMove(from: pos("e8"), to: pos("g8"), in: moves)
        #expect(castling != nil)
        #expect(castling!.isCastling)
    }
}

extension CastlingTests {
    @Test func captureRevokesRightsAndUndoRestoresThem() throws {
        var state = try ChessBoard(fen: "r3k3/8/8/8/8/8/8/R3K3 w Qq - 0 1").state
        let move = try #require(state.getAllLegalMoves(for: .white).first { $0.to.notation == "a8" })
        state.makeMove(move)
        #expect(state.isWhiteRookLeftMoved && state.isBlackRookLeftMoved)
        state.undoLastMove()
        #expect(!state.isWhiteRookLeftMoved && !state.isBlackRookLeftMoved)
        let castle = try #require(state.getAllLegalMoves(for: .white).first { $0.isCastling })
        state.makeMove(castle)
        state.undoLastMove()
        #expect(state.getAllLegalMoves(for: .white).contains { $0.isCastling })
        #expect(state.piece(at: pos("a1"))?.hasMoved == false)
    }
}
