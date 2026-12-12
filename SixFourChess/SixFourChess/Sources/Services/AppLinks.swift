import Foundation

enum AppLinks {
    static let support = URL(string: "https://github.com/adouanisas/sixfour-chess/issues")!

    // Each release line keeps its own policy, including after a newer version is published.
    private static let policy = URL(string: "https://adouanisas.github.io/six-four-chess-site/privacy/v2.2/")!

    static func privacyPolicy(for locale: Locale) -> URL {
        switch locale.language.languageCode?.identifier {
        case "fr": policy.appending(path: "privacy-fr.html")
        case "it": policy.appending(path: "privacy-it.html")
        default: policy
        }
    }
}
