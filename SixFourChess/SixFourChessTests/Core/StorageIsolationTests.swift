import SwiftData
import Testing

@testable import SixFour

@MainActor
@Suite struct StorageIsolationTests {
    @Test(arguments: ["--uitesting", "--isolated-storage"])
    func eachTestLaunchHasIndependentStorage(argument: String) throws {
        let first = AppStorageConfiguration(arguments: [argument])
        let second = AppStorageConfiguration(arguments: [argument])
        #expect(first.isUITesting == (argument == "--uitesting"))
        #expect(first.isInMemory && second.isInMemory)
        let previous = GamePersistenceController(container: try first.makeContainer())
        let next = GamePersistenceController(container: try second.makeContainer())
        var game = GameState.initial
        game.board = try ChessBoard.fromMoveHistory(["d4", "Nf6"])
        previous.save(gameState: game)
        previous.archivePlayedGame(game)
        let settings = UserSettingsStorage(defaults: first.preferences)
        settings.saveSoundEnabled(false)
        UserDefaultsConsentStorage(userDefaults: first.preferences)
            .saveConsent(.denied, for: .performanceAnalytics)

        let otherSave = try next.loadSnapshot(for: game.mode)
        #expect(otherSave == nil)
        #expect(next.loadPlayedGames().isEmpty)
        #expect(UserSettingsStorage(defaults: second.preferences).loadSoundEnabled())
        #expect(
            UserDefaultsConsentStorage(userDefaults: second.preferences)
                .getConsent(for: .performanceAnalytics) == .notAsked)
        #expect(previous.loadPlayedGames().count == 1)
        #expect(!settings.loadSoundEnabled())
    }

    @Test func normalLaunchKeepsPersistentStorage() {
        let normal = AppStorageConfiguration(arguments: [])
        #expect(!normal.isInMemory)
        #expect(!normal.isUITesting)
        let unitTest = AppStorageConfiguration(arguments: [], environment: ["XCTestBundlePath": "test"])
        #expect(unitTest.isInMemory)
        #expect(!unitTest.isUITesting)
    }
}
