import Foundation
import SwiftData
import Testing

@testable import SixFour

@MainActor
@Suite struct ScreenshotScenarioTests {
    private func loadGames(for scenario: ScreenshotScenario) throws -> [PlayedGameRecord] {
        let storage = AppStorageConfiguration(arguments: ["--uitesting"])
        let persistence = GamePersistenceController(container: try storage.makeContainer())
        // Insert oldest first to exercise the history query's sort order.
        for game in try scenario.playedGames().reversed() {
            try persistence.insertPlayedGame(game)
        }
        return persistence.loadPlayedGames()
    }

    @Test func historyAndReplayShowTheSameThreeFinishedGames() throws {
        let history = try loadGames(for: .history)
        let replay = try loadGames(for: .replay)
        let dates = try [
            Date("2026-04-30T12:15:00Z", strategy: .iso8601),
            Date("2026-04-29T16:42:00Z", strategy: .iso8601),
            Date("2026-04-27T09:30:00Z", strategy: .iso8601),
        ]
        let results: [GameResult] = [
            .checkmate(winner: .white), .checkmate(winner: .black), .drawByRepetition,
        ]
        #expect(history.map(\.finishedAt) == dates)
        #expect(replay.map(\.finishedAt) == dates)
        #expect(history.map(\.id) == replay.map(\.id))
        #expect(history.map(\.moveHistory) == replay.map(\.moveHistory))
        #expect(history.map(\.difficulty) == [.medium, .hard, .expert])
        #expect(history.map(\.moveCount) == [13, 14, 29])
        let first = try #require(history.first)
        #expect(Array(first.moveHistory.prefix(2)) == ["e4", "e5"])
        for games in [history, replay] {
            #expect(games.compactMap(\.result) == results)
            for game in games {
                #expect(game.startedAt < game.finishedAt)
                #expect(game.moveHistoryDetailed.count == game.moveCount)
                let board = ChessBoard()
                for move in game.moveHistoryDetailed {
                    #expect(board.checkGameEnd() == nil)
                    try #require(board.makeMove(move))
                }
                #expect(board.moveHistory == game.moveHistory)
                #expect(board.checkGameEnd() == game.result)
            }
        }
    }

    @Test(arguments: [["e4", "e5"], ["e4", "e5", "Qh8"]])
    func invalidOrUnfinishedHistoryCannotBecomeARecord(moves: [String]) {
        #expect(throws: ChessError.self) {
            _ = try ScreenshotScenario.finishedGame(moves: moves, difficulty: .medium, finishedAt: Date())
        }
    }
}
