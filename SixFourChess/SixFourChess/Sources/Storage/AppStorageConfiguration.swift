import Foundation
import SwiftData

/// Resolve once before the store, SwiftUI and the service container request storage.
struct AppStorageConfiguration {
    static let current = AppStorageConfiguration(
        arguments: ProcessInfo.processInfo.arguments,
        environment: ProcessInfo.processInfo.environment
    )

    let isUITesting: Bool
    let isInMemory: Bool
    let preferences: any PreferenceStore

    init(arguments: [String], environment: [String: String] = [:]) {
        isUITesting = arguments.contains("--uitesting")
        // Launch measurements exercise the real startup path without loading a player's game.
        isInMemory =
            isUITesting || arguments.contains("--isolated-storage")
            || environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil
        preferences = isInMemory ? InMemoryPreferences() : UserDefaults.standard
    }

    func makeContainer() throws -> ModelContainer {
        guard isInMemory else {
            return try ModelContainer(for: SavedGameEntity.self, PlayedGameEntity.self)
        }
        return try ModelContainer(
            for: SavedGameEntity.self, PlayedGameEntity.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }
}

protocol PreferenceStore {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: PreferenceStore {}

/// Each test launch gets an empty domain that disappears with the app process.
private final class InMemoryPreferences: PreferenceStore {
    private var values: [String: Any] = [:]

    func object(forKey key: String) -> Any? { values[key] }
    func set(_ value: Any?, forKey key: String) { values[key] = value }
}
