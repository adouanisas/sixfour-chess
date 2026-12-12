import Testing
import Foundation
import SwiftData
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

    @Test func legacySnapshotRestoresGameModeAndDifficulty() throws {
        let data = try JSONEncoder().encode(GameState.initial.snapshot())
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "mode")
        json.removeValue(forKey: "startedAt")
        json.removeValue(forKey: "hintsRemaining")
        json["gameMode"] = "playerVsAI"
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

    @Test func unreadableSnapshotSurvivesLaunchAndSubsequentSaves() throws {
        let persistence = try makePersistence()
        let context = persistence.container.mainContext
        let original = Data("invalid JSON".utf8)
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
