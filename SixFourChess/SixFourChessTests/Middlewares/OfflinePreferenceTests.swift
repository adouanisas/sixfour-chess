import Foundation
import Testing

@testable import SixFour

@MainActor
@Suite struct OfflinePreferenceTests {
    @Test func whiteAIControlsTheFirstMoveAndLocksExpertDifficulty() {
        var game = GameState.initial
        game.mode = .from(legacyMode: .playerVsAI, difficulty: .expert)
        #expect(!game.isDifficultyLocked)
        game.mode = .ai(AIConfig(whiteEnabled: true, blackEnabled: false, difficulty: .expert))
        #expect(game.isDifficultyLocked)
        game.isThinking = true
        #expect(game.isDifficultyLocked)
    }

    @Test func legacyMasterPreferenceLoadsAsExpertAndIsNormalizedOnSave() throws {
        let config = AppStorageConfiguration(arguments: ["--isolated-storage"])
        let preferences = config.preferences
        preferences.set(GameMode.playerVsAI.rawValue, forKey: "userSettings.gameMode")
        preferences.set("master", forKey: "userSettings.difficulty")
        let settings = UserSettingsStorage(defaults: preferences)

        let loaded = try #require(settings.load())
        #expect(loaded.gameMode == .playerVsAI)
        #expect(loaded.difficulty == .expert)
        #expect(preferences.object(forKey: "userSettings.difficulty") as? String == "master")

        settings.save(gameMode: loaded.gameMode, difficulty: loaded.difficulty)
        #expect(preferences.object(forKey: "userSettings.difficulty") as? String == "expert")
    }
}
