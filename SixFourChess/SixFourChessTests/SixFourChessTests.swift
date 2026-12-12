//
//  SixFourChessAppTests.swift
//  SixFourChessAppTests
//
//  Created by Ahmed Adouani on 02/11/2025.
//

import Testing
@testable import SixFour

@MainActor
struct SixFourChessAppTests {
    @Test func playingAHintClearsSelectionAndCostsExactlyOneHint() throws {
        var game = GameState.initial
        gameActionReducer(&game, AppAction.game(.newGame(mode: .playerVsAI, difficulty: .easy)))
        let move = try #require(game.board.getAllLegalMoves(for: .white).first)
        gameActionReducer(&game, AppAction.game(.selectSquare(position: move.from)))
        gameActionReducer(&game, AppAction.game(.setHint(move: move)))
        #expect(game.hintsRemaining == 2)

        gameActionReducer(&game, AppAction.game(.deselectSquare))
        gameActionReducer(&game, AppAction.game(.makeMove(move: move)))

        #expect(game.board.moveHistory.count == 1)
        #expect(game.board.piece(at: move.from) == nil)
        #expect(game.board.piece(at: move.to)?.type == move.piece.type)
        #expect(game.board.piece(at: move.to)?.color == .white)
        #expect(game.selectedPosition == nil)
        #expect(game.availableMoves.isEmpty)
        #expect(game.suggestedMove == nil)
        #expect(game.hintsRemaining == 2)
    }
}
