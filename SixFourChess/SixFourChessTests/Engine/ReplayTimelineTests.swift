import Foundation
import SwiftData
import Testing

@testable import SixFour

@MainActor
@Suite struct ReplayTimelineTests {
    private func replay(_ game: PlayedGameRecord) throws -> ReplayTimeline {
        try ReplayTimeline.build(
            notation: game.moveHistory, details: game.moveHistoryDetailed, result: game.result
        )
    }

    private func play(_ move: String, from fen: String, result: GameResult? = nil) throws -> ReplayFrame {
        let board = try ChessBoard(fen: fen)
        let before = board.state
        let replay = try ReplayTimeline.build(notation: [move], details: [], result: result, initial: before)
        #expect(board.state == before)
        #expect(replay.stoppedAt == nil)
        #expect(!replay.resultMismatch)
        #expect(replay.moments.map(\.ply) == [1])
        try #require(replay.frames.count == 2)
        return replay.frames[1]
    }

    // MARK: - Archived games

    @Test(arguments: [0, 10, 13])
    func checkReplyAndMateWithMissingPartialOrFullDetails(detailCount: Int) throws {
        let games = try ScreenshotScenario.replay.playedGames()
        let game = try #require(games.first)
        let timeline = try ReplayTimeline.build(
            notation: game.moveHistory, details: Array(game.moveHistoryDetailed.prefix(detailCount)),
            result: game.result
        )
        #expect(timeline.recordedCount == 13)
        #expect(timeline.stoppedAt == nil)
        #expect(!timeline.resultMismatch)
        #expect(timeline.moments.map(\.ply) == [11, 13])
        #expect(timeline.moments.map(\.san) == ["Bxf7+", "Nd5#"])
        #expect(timeline.moments.map(\.kind) == [.check, .checkmate])

        let frames = timeline.frames
        try #require(frames.count == 14)
        #expect(frames[0].state == ChessState())
        #expect(frames[0].san.isEmpty)
        #expect(frames.compactMap { $0.moment?.ply } == [11, 13])
        #expect(frames.allSatisfy { $0.state.moveHistory.isEmpty && $0.state.moveHistoryDetailed.isEmpty })
        let check = try #require(frames[11].moment)
        #expect(check.move.piece.color == .white)
        #expect(check.move.capturedPiece?.type == .pawn)
        #expect(check.isDirectCheck)
        #expect(frames[11].state.piece(at: pos("f7"))?.type == .bishop)
        #expect(frames[11].state.isInCheck(color: .black))
        #expect(frames[12].san == "Ke7")
        #expect(frames[12].state.kingPosition(for: .black) == pos("e7"))
        #expect(!frames[12].state.isInCheck(color: .black))
        #expect(frames[13].state.isCheckmate(for: .black))
    }

    @Test func blackCheckmateAndBothCastlesBeforeRepetition() throws {
        let games = try ScreenshotScenario.replay.playedGames()
        try #require(games.count == 3)
        let blackWins = try replay(games[1])
        #expect(blackWins.moments.map(\.ply) == [12, 14])
        #expect(blackWins.moments.map(\.san) == ["Qxe4+", "Nf3#"])
        #expect(blackWins.moments.map(\.kind) == [.check, .checkmate])
        #expect(blackWins.moments.map(\.move.piece.color) == [.black, .black])

        let drawn = try replay(games[2])
        #expect(drawn.moments.map(\.ply) == [8, 17, 29])
        #expect(drawn.moments.map(\.kind) == [.kingSideCastle, .kingSideCastle, .repetition])
        #expect(drawn.moments.map(\.move.piece.color) == [.black, .white, .white])
        #expect(!drawn.resultMismatch)
    }

    @Test func legacyMasterArchiveAndActiveGameRemainUnchanged() throws {
        let storage = AppStorageConfiguration(arguments: ["--uitesting"])
        let container = try storage.makeContainer()
        let persistence = GamePersistenceController(container: container)
        var active = GameState.initial
        active.board = try ChessBoard.fromMoveHistory(["d4", "d5"])
        active.hintsRemaining = 1
        persistence.save(gameState: active)

        // Legacy record with no moveHistoryDetailed field and a mixture of SAN and LAN.
        let data = Data(
            """
            {"id":"legacy","startedAt":0,"finishedAt":60,"difficulty":"master",
             "moveHistory":["f2f3","e5","g4","Qd8h4"],"result":{"type":"checkmate","winner":"black"}}
            """.utf8)
        let context = container.mainContext
        let start = Date(timeIntervalSinceReferenceDate: 0)
        context.insert(
            PlayedGameEntity(
                id: "legacy", data: data, startedAt: start, finishedAt: start.addingTimeInterval(60),
                moveCount: 4, resultText: ""
            ))
        try context.save()
        let saved = try context.fetch(FetchDescriptor<SavedGameEntity>())
        let snapshot = try #require(saved.first?.data)
        let game = try #require(persistence.loadPlayedGames().first)
        #expect(game.difficulty == .master)
        #expect(game.moveHistoryDetailed.isEmpty)
        let timeline = try replay(game)
        #expect(try ReplayTactics.analyze(timeline).map(\.kind) == [.allowed])
        #expect(timeline.frames.map(\.san) == ["", "f3", "e5", "g4", "Qh4#"])
        #expect(timeline.moments.map(\.kind) == [.checkmate])

        let reader = ModelContext(container)
        let archives = try reader.fetch(FetchDescriptor<PlayedGameEntity>())
        let current = try reader.fetch(FetchDescriptor<SavedGameEntity>())
        #expect(archives.map(\.data) == [data])
        #expect(current.map(\.data) == [snapshot])
    }

    // MARK: - Validation and incomplete histories

    @Test(arguments: ["", "=", "e5", "Nb1f3", "e4=Q", "O-O"])
    func invalidFirstMoveLeavesTheInitialPosition(move: String) throws {
        let timeline = try ReplayTimeline.build(notation: [move, "e5"], details: [], result: nil)
        #expect(timeline.stoppedAt == 1)
        #expect(timeline.frames.map(\.state) == [ChessState()])
        #expect(timeline.moments.isEmpty)
    }

    @Test func emptyGameAndMissingNotationStayWithinTheRecordedList() throws {
        let empty = try ReplayTimeline.build(notation: [], details: [], result: nil)
        #expect(empty.frames.count == 1)
        #expect(empty.moments.isEmpty)
        #expect(empty.stoppedAt == nil)
        #expect(!empty.resultMismatch)

        let game = try ChessBoard.fromMoveHistory(["e4", "e5"])
        let truncated = try ReplayTimeline.build(notation: ["e4"], details: game.moveHistoryDetailed, result: nil)
        #expect(truncated.frames.map(\.san) == ["", "e4"])
        #expect(truncated.stoppedAt == 2)
        #expect(truncated.recordedCount == 1)
    }

    @Test func invalidCoordinatesAndContradictoryFlagsCannotOverrideLegalNotation() throws {
        let pawn = Piece(type: .pawn, color: .white)
        let moves = [
            Move(from: Position(row: -1, col: 8), to: pos("e4"), piece: pawn),
            Move(from: pos("e2"), to: pos("e4"), piece: pawn, isEnPassant: true),
            Move(from: pos("e2"), to: pos("e4"), piece: pawn, isCastling: true),
            Move(from: pos("e2"), to: pos("e4"), piece: pawn, promotionType: .queen),
        ]
        for detail in moves {
            let timeline = try ReplayTimeline.build(notation: ["e4"], details: [detail], result: nil)
            #expect(timeline.stoppedAt == 1)
            #expect(timeline.frames.count == 1)
        }
    }

    @Test func falseCheckOrMateSuffixStopsBeforeTheOffendingMove() throws {
        for last in ["e5+", "e5#", "e5++"] {
            let timeline = try ReplayTimeline.build(notation: ["e4", last], details: [], result: nil)
            #expect(timeline.stoppedAt == 2)
            #expect(timeline.frames.map(\.san) == ["", "e4"])
        }
    }

    @Test func reconstructionHonoursCancellation() async throws {
        let task = Task { @MainActor in
            try ReplayTimeline.build(notation: ["e4"], details: [], result: nil)
        }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test func ambiguousMoveNeedsTheRightOrigin() throws {
        let initial = try ChessBoard(fen: "4k3/8/8/8/8/8/8/1N2KN2 w - - 0 1").state
        for move in ["Nd2", "Nad2"] {
            let invalid = try ReplayTimeline.build(notation: [move], details: [], result: nil, initial: initial)
            #expect(invalid.stoppedAt == 1)
        }
        for move in ["Nfd2", "Nf1d2"] {
            let legal = try ReplayTimeline.build(notation: [move], details: [], result: nil, initial: initial)
            #expect(legal.frames.last?.san == "Nfd2")
            #expect(legal.frames.last?.state.piece(at: pos("f1")) == nil)
        }
    }

    @Test func validNotationCannotOverrideContradictoryOrIllegalDetails() throws {
        let board = try ChessBoard.fromMoveHistory(["e4", "c5"])
        let first = try #require(board.moveHistoryDetailed.first)
        let otherReply = try #require(board.moveHistoryDetailed.last)
        let illegal = Move(from: pos("e7"), to: pos("e4"), piece: otherReply.piece)
        for reply in [otherReply, illegal] {
            let timeline = try ReplayTimeline.build(
                notation: ["e4", "e5", "Nf3"], details: [first, reply], result: nil
            )
            #expect(timeline.stoppedAt == 2)
            #expect(timeline.frames.map(\.san) == ["", "e4"])
        }
    }

    @Test func invalidReplyKeepsTheCheckAndDiscardsTheRemainingGame() throws {
        let games = try ScreenshotScenario.replay.playedGames()
        let game = try #require(games.first)
        var notation = game.moveHistory
        try #require(notation.count == 13)
        notation[11] = "Ke9"
        let timeline = try ReplayTimeline.build(notation: notation, details: [], result: game.result)
        #expect(timeline.recordedCount == 13)
        #expect(timeline.stoppedAt == 12)
        #expect(timeline.frames.count == 12)
        #expect(timeline.frames.last?.san == "Bxf7+")
        #expect(timeline.moments.map(\.kind) == [.check])
    }

    @Test func abandonmentAndUnconfirmedResultsProduceNoEnding() throws {
        let moves = ["e4", "d5", "exd5"]
        let abandoned = try ReplayTimeline.build(notation: moves, details: [], result: nil)
        #expect(abandoned.frames.count == 4)
        #expect(abandoned.moments.isEmpty)
        #expect(!abandoned.resultMismatch)

        let premature = try ReplayTimeline.build(notation: moves, details: [], result: .drawByRepetition)
        #expect(premature.resultMismatch)
        #expect(premature.moments.isEmpty)
        let wrongWinner = try ReplayTimeline.build(
            notation: ["f3", "e5", "g4", "Qh4#"], details: [], result: .checkmate(winner: .white)
        )
        #expect(wrongWinner.resultMismatch)
        #expect(!wrongWinner.moments.contains { $0.kind == .checkmate })
    }

    @Test func noMoveCanFollowAnAutomaticDrawEvenIfLegallyPlayable() throws {
        let cycle = ["Nf3", "Nf6", "Ng1", "Ng8"]
        let timeline = try ReplayTimeline.build(
            notation: cycle + cycle + ["e4"], details: [], result: .drawByRepetition
        )
        #expect(timeline.stoppedAt == 9)
        #expect(timeline.frames.count == 9)
        #expect(timeline.moments.isEmpty)
    }

    // MARK: - Special moves and event priority

    @Test func stalemateRequiresNoCheckAndNoLegalMove() throws {
        let frame = try play("Qb6", from: "k7/8/3Q4/2K5/8/8/8/8 w - - 0 1", result: .stalemate)
        #expect(frame.moment?.kind == .stalemate)
        #expect(frame.moment?.isCheck == false)
        #expect(frame.state.getAllLegalMoves(for: .black).isEmpty)
    }

    @Test func fiftyMoveDrawTakesPriorityOverCheck() throws {
        let frame = try play("Ra8+", from: TestFEN.fiftyMoveNearLimit, result: .drawByFiftyMoves)
        #expect(frame.state.halfMoveClock == 100)
        #expect(frame.moment?.kind == .fiftyMoves)
        #expect(frame.moment?.isCheck == true)
    }

    @Test func queenSideCastleMovesBothPieces() throws {
        let frame = try play("O-O-O", from: TestFEN.castlingBothSidesBlack)
        #expect(frame.moment?.kind == .queenSideCastle)
        #expect(frame.state.kingPosition(for: .black) == pos("c8"))
        #expect(frame.state.piece(at: pos("d8"))?.type == .rook)
        #expect(frame.state.piece(at: pos("a8")) == nil)
    }

    @Test func promotionCanAlsoCaptureCheckOrMate() throws {
        let quiet = try play("e1=N", from: TestFEN.promotionBlackReady)
        #expect(quiet.moment?.kind == .promotion)
        #expect(quiet.state.piece(at: pos("e1"))?.type == .knight)

        let capture = try play("exd8=Q+", from: TestFEN.promotionWithCapture)
        #expect(capture.moment?.kind == .check)
        #expect(capture.moment?.isDirectCheck == true)
        #expect(capture.moment?.move.promotionType == .queen)
        #expect(capture.moment?.move.capturedPiece?.type == .rook)

        let mate = try play("b8=Q#", from: "7k/1P4pp/8/8/8/8/8/4K3 w - - 0 1", result: .checkmate(winner: .white))
        #expect(mate.moment?.kind == .checkmate)
        #expect(mate.moment?.move.promotionType == .queen)
    }

    @Test func enPassantCanUncoverARookCheck() throws {
        let quiet = try play("e5xd6", from: TestFEN.enPassantWhiteReady)
        #expect(quiet.moment?.kind == .enPassant)
        #expect(quiet.state.piece(at: pos("d5")) == nil)

        // Removing both pawns from the fifth rank opens a5–h5.
        let discovered = try play("exd6+", from: "8/8/8/R2pP2k/8/8/8/4K3 w - d6 0 2")
        #expect(discovered.moment?.kind == .check)
        #expect(discovered.moment?.move.isEnPassant == true)
        #expect(discovered.moment?.isDirectCheck == false)
        #expect(discovered.state.piece(at: pos("d6"))?.type == .pawn)
        #expect(discovered.state.piece(at: pos("d5")) == nil)
    }
}
