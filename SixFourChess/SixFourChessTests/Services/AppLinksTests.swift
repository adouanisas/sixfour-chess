import Foundation
import Testing
@testable import SixFour

@MainActor
@Suite struct AppLinksTests {
    @Test(arguments: ["en_US", "fr_CA", "fr_FR", "it_IT", "de_DE"])
    func localizedPolicyForReleaseLine(identifier: String) {
        let locale = Locale(identifier: identifier)
        let file = identifier.hasPrefix("fr") ? "privacy-fr.html" : identifier.hasPrefix("it") ? "privacy-it.html" : ""
        let base = "https://adouanisas.github.io/six-four-chess-site/privacy/v2.2/"
        #expect(AppLinks.privacyPolicy(for: locale).absoluteString == base + file)
    }

    @Test func supportUsesPublicProject() {
        #expect(AppLinks.support.absoluteString == "https://github.com/adouanisas/sixfour-chess/issues")
    }
}
