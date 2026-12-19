import Testing

@testable import SixFour

@MainActor
@Suite struct AccessibilityMiddlewareTests {
    private func makeStore(board: ChessBoard, spy: AccessibilitySpy) -> ReduxStore<AppState> {
        var game = GameState.initial
        game.mode = .ai(AIConfig(whiteEnabled: false, blackEnabled: true, difficulty: .master))
        game.board = board
        let context = SynchronousDispatchContext(dispatcher: nil)
        let store = ReduxStore(
            initialState: AppState(gameState: game, uiState: .initial),
            reducer: appMutationReducer(),
            actionReducer: appActionReducer(),
            middlewares: [
                AccessibilityReduxMiddleware(accessibility: spy, isVoiceOverRunning: { true }),
                GameLogicReduxMiddleware(dispatchContext: context, commentsEnabled: { true }),
            ]
        )
        context.dispatcher = store
        return store
    }

    private func play(_ from: String, _ to: String, in store: ReduxStore<AppState>) throws {
        let board = store.state.gameState.board
        let moves = board.getAllLegalMoves(for: board.currentPlayer)
        let move = try #require(findMove(from: pos(from), to: pos(to), in: moves))
        store.dispatch(AppAction.game(.makeMove(move: move)))
    }

    @Test func announcesMovesCheckAndTurnsUntilCheckmate() throws {
        let spy = AccessibilitySpy()
        let board = try ChessBoard(fen: "8/7k/5K2/8/6Q1/8/8/8 w - - 0 42")
        let store = makeStore(board: board, spy: spy)

        // Qg6+ Kh8 Qg7#
        try play("g4", "g6", in: store)
        try play("h7", "h8", in: store)
        let quietComment = try #require(store.state.uiState.currentMoveComment)
        try play("g6", "g7", in: store)

        #expect(store.state.gameState.gameResult == .checkmate(winner: .white))
        #expect(
            spy.events == [
                .move("g6", isPlayerMove: true), .check, .turn(.black),
                .move("h8", isPlayerMove: false), .turn(.white), .comment(quietComment.message),
                .move("g7", isPlayerMove: true), .checkmate(.white),
            ])
    }

    @Test func queenCheckAnnouncedOnceAndKnightBlockRestoresAdvice() throws {
        let spy = AccessibilitySpy()
        let board = try ChessBoard.fromMoveHistory(["d4", "Nf6", "e4", "Nxe4", "d5", "c6", "c4"])
        let store = makeStore(board: board, spy: spy)

        try play("d8", "a5", in: store)
        #expect(board.isInCheck(color: .white))
        #expect(store.state.uiState.currentMoveComment?.message == "moveComment.check".localized)
        #expect(spy.events == [.move("a5", isPlayerMove: false), .check, .turn(.white)])

        try play("b1", "c3", in: store)
        #expect(!board.isInCheck(color: .white))
        let advice = "moveComment.developsPiece".localized
        #expect(store.state.uiState.currentMoveComment?.message == advice)
        #expect(
            spy.events == [
                .move("a5", isPlayerMove: false), .check, .turn(.white),
                .move("c3", isPlayerMove: true), .turn(.black), .comment(advice),
            ])
    }

    @Test func captureWithCheckDoesNotRepeatEitherAnnouncement() throws {
        let spy = AccessibilitySpy()
        let board = try ChessBoard.fromMoveHistory(["e4", "e5", "Bc4", "Nc6"])
        let store = makeStore(board: board, spy: spy)
        try play("c4", "f7", in: store)
        #expect(store.state.uiState.currentMoveComment?.message == "moveComment.checkCapture".localized)
        #expect(spy.events == [.capture("f7"), .check, .turn(.black)])
    }
}

private final class AccessibilitySpy: AccessibilityServiceProtocol {
    enum Event: Equatable {
        case move(String, isPlayerMove: Bool)
        case capture(String)
        case comment(String)
        case turn(PieceColor)
        case check
        case checkmate(PieceColor)
    }

    private(set) var events: [Event] = []

    func announceMove(move: Move, isPlayerMove: Bool, mode: GameModeState) {
        events.append(.move(move.to.notation, isPlayerMove: isPlayerMove))
    }

    func announceTurn(for color: PieceColor, mode: GameModeState) {
        events.append(.turn(color))
    }

    func announceCheck(threateningPieces: [Piece]) {
        events.append(.check)
    }

    func announceCheckmate(winner: PieceColor, mode: GameModeState) {
        events.append(.checkmate(winner))
    }

    func enqueue(_ message: String) {
        events.append(.comment(message))
    }

    func announceCapture(move: Move, capturedPiece: Piece, mode: GameModeState) {
        events.append(.capture(move.to.notation))
    }

    func cancelAll() {}
    func announceDraw(reason: DrawReason) {}
    func announceCastling(move: Move, isPlayerMove: Bool, mode: GameModeState) {}
    func announcePromotion(to pieceType: String) {}
    func announceAvailableMoves(piece: String, from: String, moves: [String]) {}
    func announceUndo(movesUndone: Int, mode: GameModeState) {}
    func announceGameSummary(gameState: GameState) {}
}
