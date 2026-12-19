import Foundation
import SwiftData

@MainActor
protocol GamePersistenceProtocol {
    func save(gameState: GameState)
    func loadSnapshot(for mode: GameModeState) throws -> GameStateSnapshot?
    func clearSnapshot(for mode: GameModeState?)
    @discardableResult func archivePlayedGame(_ gameState: GameState) -> Bool
    func loadPlayedGames() -> [PlayedGameRecord]
    func clearPlayedGames()
}

@MainActor
final class GamePersistenceController: GamePersistenceProtocol {
    static let shared = GamePersistenceController()

    let container: ModelContainer
    private var needsRecoveryCopy = false

    init(container: ModelContainer) {
        self.container = container
    }

    private init() {
        do {
            container = try AppStorageConfiguration.current.makeContainer()
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
    }

    func save(gameState: GameState) {
        let context = container.mainContext

        do {
            let snapshot = gameState.snapshot()
            let data = try JSONEncoder().encode(snapshot)
            let saveID = SavedGameEntity.currentGameID

            let entity: SavedGameEntity
            if let existing = try fetchEntity(withID: saveID, in: context) {
                // Preserve unreadable bytes in the same transaction as the first new save.
                if needsRecoveryCopy {
                    context.insert(
                        SavedGameEntity(
                            id: "recovery-\(UUID().uuidString)", data: existing.data, updatedAt: existing.updatedAt
                        ))
                }
                entity = existing
            } else {
                let newEntity = SavedGameEntity(id: saveID, data: data)
                context.insert(newEntity)
                entity = newEntity
            }
            entity.data = data
            entity.updatedAt = snapshot.savedAt

            try context.save()
            needsRecoveryCopy = false
        } catch {
            Logger.warning("Failed to save game snapshot: \(error.localizedDescription)", subsystem: .persistence)
        }
    }

    func loadOrCreateSnapshot(for initialState: GameState) throws -> GameStateSnapshot? {
        if let snapshot = try loadSnapshot(for: initialState.mode) {
            return snapshot
        }
        save(gameState: initialState)
        return nil
    }

    func loadSnapshot(for mode: GameModeState) throws -> GameStateSnapshot? {
        do {
            let entity = try fetchEntity(withID: SavedGameEntity.currentGameID, in: container.mainContext)
            let snapshot = try entity.map { try JSONDecoder().decode(GameStateSnapshot.self, from: $0.data) }
            needsRecoveryCopy = false
            return snapshot
        } catch {
            needsRecoveryCopy = true
            throw error
        }
    }

    func clearSnapshot(for mode: GameModeState? = nil) {
        let context = container.mainContext

        do {
            if let mode = mode {
                _ = mode
                if let entity = try fetchEntity(withID: SavedGameEntity.currentGameID, in: context) {
                    context.delete(entity)
                    try context.save()
                }
            } else {
                // Clear all snapshots if no mode specified
                let descriptor = FetchDescriptor<SavedGameEntity>()
                let allEntities = try context.fetch(descriptor)
                for entity in allEntities {
                    context.delete(entity)
                }
                try context.save()
            }
        } catch {
            Logger.warning("Failed to clear game snapshot: \(error.localizedDescription)", subsystem: .persistence)
        }
    }

    @discardableResult
    func archivePlayedGame(_ gameState: GameState) -> Bool {
        guard !gameState.board.moveHistory.isEmpty else { return false }

        do {
            // Older saves and interrupted writes can lack the flag for an existing record.
            let startedAt = gameState.startedAt
            let descriptor = FetchDescriptor<PlayedGameEntity>(
                predicate: #Predicate { $0.startedAt == startedAt }
            )
            let matches = try container.mainContext.fetch(descriptor)
            if matches.contains(where: { entity in
                let record = try? JSONDecoder().decode(PlayedGameRecord.self, from: entity.data)
                return record?.moveHistory == gameState.board.moveHistory
            }) {
                return true
            }

            let record = PlayedGameRecord(
                id: UUID().uuidString,
                startedAt: gameState.startedAt,
                finishedAt: Date(),
                result: gameState.gameResult,
                moveHistory: gameState.board.moveHistory,
                moveHistoryDetailed: gameState.board.moveHistoryDetailed,
                mode: gameState.mode,
                difficulty: gameState.difficulty
            )
            try insertPlayedGame(record)
            return true
        } catch {
            Logger.warning("Failed to archive played game: \(error.localizedDescription)", subsystem: .persistence)
            return false
        }
    }

    func insertPlayedGame(_ record: PlayedGameRecord) throws {
        // Never leave an unsaved history row in the context used by the next snapshot.
        let context = ModelContext(container)
        let entity = PlayedGameEntity(
            id: record.id,
            data: try JSONEncoder().encode(record),
            startedAt: record.startedAt,
            finishedAt: record.finishedAt,
            moveCount: record.moveCount,
            resultText: record.resultText
        )
        context.insert(entity)
        try context.save()
    }

    func loadPlayedGames() -> [PlayedGameRecord] {
        let context = container.mainContext

        do {
            let descriptor = FetchDescriptor<PlayedGameEntity>(
                sortBy: [SortDescriptor(\.finishedAt, order: .reverse)]
            )
            return try context.fetch(descriptor).compactMap { entity in
                try? JSONDecoder().decode(PlayedGameRecord.self, from: entity.data)
            }
        } catch {
            Logger.warning("Failed to load played games: \(error.localizedDescription)", subsystem: .persistence)
            return []
        }
    }

    func clearPlayedGames() {
        let context = container.mainContext

        do {
            let descriptor = FetchDescriptor<PlayedGameEntity>()
            let allEntities = try context.fetch(descriptor)
            for entity in allEntities {
                context.delete(entity)
            }
            try context.save()
        } catch {
            Logger.warning("Failed to clear played games: \(error.localizedDescription)", subsystem: .persistence)
        }
    }

    private func fetchEntity(withID id: String, in context: ModelContext) throws -> SavedGameEntity? {
        let descriptor = FetchDescriptor<SavedGameEntity>(
            predicate: #Predicate { $0.id == id },
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )

        return try context.fetch(descriptor).first
    }
}
