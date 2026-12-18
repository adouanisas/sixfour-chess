import Foundation
import SwiftData
import Testing

@testable import SixFour

@MainActor
@Suite struct PersistenceTests {

    private let aiMode = GameModeState.ai(AIConfig(whiteEnabled: false, blackEnabled: true, difficulty: .medium))

    private func makePersistence() throws -> GamePersistenceController {
        let container = try ModelContainer(
            for: SavedGameEntity.self, PlayedGameEntity.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return GamePersistenceController(container: container)
    }

    @Test func saveAndLoad() throws {
        let persistence = try makePersistence()
        var state = GameState.initial
        state.mode = aiMode
        state.board = try ChessBoard.fromMoveHistory(["e4", "e5"])
        state.hintsRemaining = 1

        persistence.save(gameState: state)
        let loaded = try persistence.loadOrCreateSnapshot(for: .initial)

        #expect(loaded?.mode == aiMode)
        #expect(loaded?.isActive == true)
        #expect(loaded?.board.moveHistory == ["e4", "e5"])
        #expect(loaded?.hintsRemaining == 1)
    }

    @Test func replayingAnArchiveWritePreservesTheExistingHistoryEntry() throws {
        let persistence = try makePersistence()
        var game = GameState.initial
        game.board = try ChessBoard.fromMoveHistory(["f3", "e5", "g4", "Qh4#"])
        game.gameResult = .checkmate(winner: .black)
        game.isActive = false
        // A crash between saving the record and saving the flag leaves an unmarked snapshot.
        persistence.save(gameState: game)
        persistence.archivePlayedGame(game)
        let original = try #require(persistence.loadPlayedGames().first)
        let loaded = try persistence.loadSnapshot(for: game.mode)
        let snapshot = try #require(loaded)
        var restored = GameState.initial
        restored.applySnapshot(snapshot)
        persistence.archivePlayedGame(restored)
        #expect(persistence.loadPlayedGames().map(\.id) == [original.id])

        // Two separate games can end with exactly the same moves.
        restored.startedAt = original.startedAt.addingTimeInterval(60)
        persistence.archivePlayedGame(restored)
        #expect(persistence.loadPlayedGames().count == 2)
    }

    @Test func firstLaunchCreatesInitialSnapshot() throws {
        let persistence = try makePersistence()
        let loaded = try persistence.loadOrCreateSnapshot(for: .initial)
        #expect(loaded == nil)
        let saved = try persistence.loadSnapshot(for: aiMode)
        #expect(saved?.board.moveHistory.isEmpty == true)
    }

    @Test func clearThenLoadReturnsNil() throws {
        let persistence = try makePersistence()
        persistence.save(gameState: GameState.initial)

        persistence.clearSnapshot(for: aiMode)
        let loaded = try persistence.loadSnapshot(for: aiMode)

        #expect(loaded == nil)
    }

    @Test func saveOverwritesPrevious() throws {
        let persistence = try makePersistence()

        var state1 = GameState.initial
        state1.isActive = true
        persistence.save(gameState: state1)

        var state2 = GameState.initial
        state2.isActive = false
        persistence.save(gameState: state2)

        let loaded = try persistence.loadSnapshot(for: aiMode)
        #expect(loaded?.isActive == false)
    }

    private func legacySnapshotJSON() throws -> [String: Any] {
        var game = GameState.initial
        game.board = try ChessBoard.fromMoveHistory(["e4"])
        let data = try JSONEncoder().encode(game.snapshot())
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "mode")
        json["gameMode"] = "playerVsAI"
        json["difficulty"] = "master"
        return json
    }

    @Test func legacySnapshotRestoresGameModeAndDifficulty() throws {
        var json = try legacySnapshotJSON()
        json.removeValue(forKey: "startedAt")
        json.removeValue(forKey: "hintsRemaining")
        json["difficulty"] = "expert"

        let legacy = try JSONSerialization.data(withJSONObject: json)
        let snapshot = try JSONDecoder().decode(GameStateSnapshot.self, from: legacy)
        var state = GameState.initial
        state.applySnapshot(snapshot)
        #expect(state.difficulty == .expert)
        #expect(state.blackAIEnabled)
        #expect(state.startedAt == snapshot.savedAt)
        #expect(state.hintsRemaining == 3)
    }

    @Test(arguments: [
        ["whiteAIEnabled": true, "blackAIEnabled": false],
        ["whiteAIEnabled": true],
        ["blackAIEnabled": false],
    ])
    func legacySnapshotKeepsHumanOnBlack(flags: [String: Bool]) throws {
        var json = try legacySnapshotJSON()
        for (key, value) in flags { json[key] = value }
        let data = try JSONSerialization.data(withJSONObject: json)
        let snapshot = try JSONDecoder().decode(GameStateSnapshot.self, from: data)
        var game = GameState.initial
        game.applySnapshot(snapshot)
        #expect(game.mode == .ai(AIConfig(whiteEnabled: true, blackEnabled: false, difficulty: .master)))
        #expect(game.board.currentPlayer == .black)
        #expect(!game.isCurrentPlayerAI)
    }

    @Test(arguments: [true, false])
    func legacySnapshotRejectsConflictingSides(enabled: Bool) throws {
        var json = try legacySnapshotJSON()
        json["whiteAIEnabled"] = enabled
        json["blackAIEnabled"] = enabled
        let data = try JSONSerialization.data(withJSONObject: json)
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(GameStateSnapshot.self, from: data)
        }
    }

    @Test func modernModeTakesPrecedenceOverLegacySettings() throws {
        var game = GameState.initial
        game.mode = aiMode
        let data = try JSONEncoder().encode(game.snapshot())
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["gameMode"] = "playerVsAI"
        json["difficulty"] = "master"
        json["whiteAIEnabled"] = true
        json["blackAIEnabled"] = false
        let mixed = try JSONSerialization.data(withJSONObject: json)
        let snapshot = try JSONDecoder().decode(GameStateSnapshot.self, from: mixed)
        #expect(snapshot.mode == aiMode)
    }

    @Test(arguments: [(-1, 0), (8, 7), (0, -1), (7, 8)])
    func rejectsInvalidCoordinatesInMoves(row: Int, col: Int) throws {
        var game = GameState.initial
        let target = Position(row: row, col: col)
        game.suggestedMove = Move(from: pos("e2"), to: target, piece: Piece(type: .pawn, color: .white))
        let data = try JSONEncoder().encode(game.snapshot())
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(GameStateSnapshot.self, from: data)
        }
    }

    @Test func rejectsOffBoardRanksInNotation() {
        #expect(Position(notation: "a0") == nil)
        #expect(Position(notation: "h9") == nil)
        #expect(Position(notation: "a1") == Position(row: 7, col: 0))
        #expect(Position(notation: "h8") == Position(row: 0, col: 7))
    }

    @Test(arguments: [true, false])
    func unreadableSnapshotSurvivesLaunchAndSubsequentSaves(invalidSquare: Bool) throws {
        let persistence = try makePersistence()
        let context = persistence.container.mainContext
        let original: Data
        if invalidSquare {
            var json = try legacySnapshotJSON()
            var board = try #require(json["board"] as? [String: Any])
            board["enPassantTarget"] = ["row": 5, "col": 8]
            json["board"] = board
            original = try JSONSerialization.data(withJSONObject: json)
        } else {
            original = Data("invalid JSON".utf8)
        }
        context.insert(SavedGameEntity(id: SavedGameEntity.currentGameID, data: original))
        try context.save()

        #expect(throws: DecodingError.self) {
            try persistence.loadOrCreateSnapshot(for: .initial)
        }
        let descriptor = FetchDescriptor<SavedGameEntity>()
        let afterLaunch = try context.fetch(descriptor)
        #expect(afterLaunch.count == 1)
        #expect(afterLaunch.first?.data == original)

        persistence.save(gameState: .initial)
        persistence.save(gameState: .initial)
        let afterSave = try context.fetch(descriptor)
        #expect(afterSave.count == 2)
        #expect(afterSave.contains { $0.id != SavedGameEntity.currentGameID && $0.data == original })
        let current = try persistence.loadSnapshot(for: aiMode)
        #expect(current != nil)
    }
}
