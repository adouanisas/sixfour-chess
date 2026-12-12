import Testing
@testable import SixFour

@MainActor
@Suite struct ConsentPermissionTests {
    private let legacyCloudKey = "consent_cloud_ai_analysis"

    @Test func acceptingAllDoesNotGrantCloudAnalysisOrSelectMaster() {
        let preferences = AppStorageConfiguration(arguments: ["--isolated-storage"]).preferences
        let manager = BasicConsentManager(storage: UserDefaultsConsentStorage(userDefaults: preferences))
        let permissions = Set(ConsentCategory.allCategories.flatMap(\.permissions))

        manager.grantConsent(for: permissions)

        #expect(manager.getAllConsents() == [.gameDataStorage: .granted, .performanceAnalytics: .granted])
        #expect(preferences.object(forKey: legacyCloudKey) == nil)
        #expect(UserSettingsStorage(defaults: preferences).load() == nil)
    }

    @Test func refusingStatisticsPreservesMasterAndIgnoresLegacyCloudGrant() {
        let preferences = AppStorageConfiguration(arguments: ["--isolated-storage"]).preferences
        let settings = UserSettingsStorage(defaults: preferences)
        settings.save(gameMode: .playerVsAI, difficulty: .master)
        preferences.set(ConsentStatus.granted.rawValue, forKey: legacyCloudKey)
        let manager = BasicConsentManager(storage: UserDefaultsConsentStorage(userDefaults: preferences))

        #expect(manager.getAllConsents() == [.gameDataStorage: .notAsked, .performanceAnalytics: .notAsked])
        let categories = ConsentCategory.allCategories
        manager.revokeConsent(for: Set(categories.filter { !$0.isRequired }.flatMap(\.permissions)))
        manager.grantConsent(for: Set(categories.filter(\.isRequired).flatMap(\.permissions)))

        #expect(manager.getAllConsents() == [.gameDataStorage: .granted, .performanceAnalytics: .denied])
        #expect(settings.load()?.difficulty == .master)
        #expect(preferences.object(forKey: legacyCloudKey) as? String == ConsentStatus.granted.rawValue)
    }
}
