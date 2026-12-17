import SwiftUI
import Testing
@testable import SixFour

@MainActor
@Suite struct MoveAnimationTests {
    @Test func playerPanelKeepsItsHeightThroughoutAMove() {
        let pieces = [PieceType.pawn, .pawn, .bishop, .knight, .rook, .queen]
            .map { Piece(type: $0, color: .white) }
        for size in [DynamicTypeSize.large, .xxLarge, .xxxLarge, .accessibility5] {
            for width: CGFloat in [292, 365] {
                func measure(thinking: Bool, captured: [Piece]) -> CGSize {
                    let panel = PlayerInfoView(
                        color: .black, capturedPieces: captured, isCurrentPlayer: thinking,
                        isThinking: thinking, isBot: true, playerName: nil
                    )
                    .dynamicTypeSize(size)
                    return UIHostingController(rootView: panel)
                        .sizeThatFits(in: CGSize(width: width, height: 1000))
                }

                let idle = measure(thinking: false, captured: [])
                #expect(idle.width == width)
                #expect(measure(thinking: true, captured: []) == idle)
                #expect(measure(thinking: false, captured: [pieces[0]]) == idle)
                #expect(measure(thinking: true, captured: pieces) == idle)
            }
        }
    }

    private func makeStore() -> ReduxStore<AppState> {
        ReduxStore(
            initialState: AppState(gameState: .initial, uiState: .initial),
            reducer: appMutationReducer(),
            actionReducer: appActionReducer()
        )
    }

    @Test func firstMoveBlocksNewGameUntilAnimationCommitsOnce() throws {
        let store = makeStore()
        let board = store.state.gameState.board
        let move = try #require(board.getAllLegalMoves(for: .white).first)
        store.dispatch(try #require(store.state.newGameAction))
        #expect(store.state.uiState.activeAlert == nil)

        store.dispatch(AppAction.ui(.animateMove(move: move)))
        #expect(board.moveHistory.isEmpty)
        #expect(store.state.newGameAction == nil)
        store.dispatch(store.state.animationCompletionActions(for: move))
        store.dispatch(store.state.animationCompletionActions(for: move))
        #expect(board.moveHistory.count == 1)
        #expect(board.currentPlayer == .black)
        #expect(store.state.uiState.animatingMove == nil)

        store.dispatch(try #require(store.state.newGameAction))
        #expect(store.state.uiState.activeAlert == .newGameConfirmation)
        #expect(board.moveHistory.count == 1)
    }

    @Test func lateCompletionCannotChangeResetBoardOrCancelNextAnimation() throws {
        let store = makeStore()
        let board = store.state.gameState.board
        let initialPosition = board.toFEN()
        let moves = board.getAllLegalMoves(for: .white)
        let first = try #require(moves.first)
        let next = try #require(moves.last)
        try #require(first != next)

        store.dispatch(AppAction.ui(.animateMove(move: first)))
        store.dispatch(AppAction.game(.resetGame))
        #expect(store.state.uiState.animatingMove == nil)
        #expect(store.state.animationCompletionActions(for: first).isEmpty)

        store.dispatch(AppAction.ui(.animateMove(move: next)))
        store.dispatch(store.state.animationCompletionActions(for: first))
        #expect(board.toFEN() == initialPosition)
        #expect(board.moveHistory.isEmpty)
        #expect(store.state.uiState.animatingMove == next)

        store.dispatch(store.state.animationCompletionActions(for: next))
        #expect(board.moveHistory.count == 1)
        #expect(board.lastMove?.from == next.from)
        #expect(board.lastMove?.to == next.to)
    }
}
