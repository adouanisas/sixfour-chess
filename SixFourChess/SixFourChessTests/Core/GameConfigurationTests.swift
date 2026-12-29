import Testing

@testable import SixFour

@Suite @MainActor struct GameConfigurationTests {
    @Test func onlyFourLocalDifficultiesAreSelectable() {
        #expect(AIDifficulty.selectableCases == [.easy, .medium, .hard, .expert])
        #expect(AIDifficulty.selectableCases.last == .expert)
        #expect(!AIDifficulty.selectableCases.contains(.master))
    }

    @Test func legacyMasterUsesExpertConfigurationWithoutBecomingSelectable() {
        #expect(AIDifficulty.master.normalizedForCurrentRelease == .expert)
        #expect(AIDifficulty.master.depth == AIDifficulty.expert.depth)
        #expect(AIDifficulty.master.localizedName == "difficulty.master".localized)
    }
}
