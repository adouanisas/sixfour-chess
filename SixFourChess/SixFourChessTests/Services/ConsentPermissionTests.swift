import Testing
@testable import SixFour

@MainActor
@Suite struct ConsentPermissionTests {
    private let legacyCloudKey = "consent_cloud_ai_analysis"

    @Test func acceptingAllDoesNotGrantLegacyCloudAnalysisOrChangeDifficulty() {
        let preferences = AppStorageConfiguration(arguments: ["--isolated-storage"]).preferences
        let manager = BasicConsentManager(storage: UserDefaultsConsentStorage(userDefaults: preferences))
        let permissions = Set(ConsentCategory.allCategories.flatMap(\.permissions))

        manager.grantConsent(for: permissions)

        #expect(manager.getAllConsents() == [.gameDataStorage: .granted, .performanceAnalytics: .granted])
        #expect(preferences.object(forKey: legacyCloudKey) == nil)
        #expect(UserSettingsStorage(defaults: preferences).load() == nil)
    }

    @Test func refusingStatisticsMigratesLegacyMasterToExpertAndIgnoresLegacyCloudGrant() {
        let preferences = AppStorageConfiguration(arguments: ["--isolated-storage"]).preferences
        let settings = UserSettingsStorage(defaults: preferences)
        preferences.set(GameMode.playerVsAI.rawValue, forKey: "userSettings.gameMode")
        preferences.set("master", forKey: "userSettings.difficulty")
        preferences.set(ConsentStatus.granted.rawValue, forKey: legacyCloudKey)
        let manager = BasicConsentManager(storage: UserDefaultsConsentStorage(userDefaults: preferences))

        #expect(manager.getAllConsents() == [.gameDataStorage: .notAsked, .performanceAnalytics: .notAsked])
        let categories = ConsentCategory.allCategories
        manager.revokeConsent(for: Set(categories.filter { !$0.isRequired }.flatMap(\.permissions)))
        manager.grantConsent(for: Set(categories.filter(\.isRequired).flatMap(\.permissions)))

        #expect(manager.getAllConsents() == [.gameDataStorage: .granted, .performanceAnalytics: .denied])
        #expect(settings.load()?.difficulty == .expert)
        #expect(preferences.object(forKey: "userSettings.difficulty") as? String == "master")
        #expect(preferences.object(forKey: legacyCloudKey) as? String == ConsentStatus.granted.rawValue)
    }
}
