import Testing
@testable import SixFour

@MainActor
@Suite struct AccessibilityMiddlewareTests {
    @Test func announcesMovesCheckAndTurnsUntilCheckmate() throws {
        let spy = AccessibilitySpy()
        var game = GameState.initial
        game.mode = .ai(AIConfig(whiteEnabled: false, blackEnabled: true, difficulty: .medium))
        game.board = try ChessBoard(fen: "8/7k/5K2/8/6Q1/8/8/8 w - - 0 42")
        let store = ReduxStore(
            initialState: AppState(gameState: game, uiState: .initial),
            reducer: appMutationReducer(),
            actionReducer: appActionReducer(),
            middlewares: [AccessibilityReduxMiddleware(accessibility: spy, isVoiceOverRunning: { true })]
        )

        // Qg6+ Kh8 Qg7#
        for (from, to) in [("g4", "g6"), ("h7", "h8"), ("g6", "g7")] {
            let board = store.state.gameState.board
            let moves = board.getAllLegalMoves(for: board.currentPlayer)
            let move = try #require(findMove(from: pos(from), to: pos(to), in: moves))
            store.dispatch(AppAction.game(.makeMove(move: move)))
        }

        #expect(store.state.gameState.gameResult == .checkmate(winner: .white))
        #expect(spy.events == [
            .move("g6", isPlayerMove: true), .check, .turn(.black),
            .move("h8", isPlayerMove: false), .turn(.white),
            .move("g7", isPlayerMove: true), .checkmate(.white)
        ])
    }
}

private final class AccessibilitySpy: AccessibilityServiceProtocol {
    enum Event: Equatable {
        case move(String, isPlayerMove: Bool)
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

    func enqueue(_ message: String) {}
    func cancelAll() {}
    func announceDraw(reason: DrawReason) {}
    func announceCapture(move: Move, capturedPiece: Piece, mode: GameModeState) {}
    func announceCastling(move: Move, isPlayerMove: Bool, mode: GameModeState) {}
    func announcePromotion(to pieceType: String) {}
    func announceAvailableMoves(piece: String, from: String, moves: [String]) {}
    func announceUndo(movesUndone: Int, mode: GameModeState) {}
    func announceGameSummary(gameState: GameState) {}
}
