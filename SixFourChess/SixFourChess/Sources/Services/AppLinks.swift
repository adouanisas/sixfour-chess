import Foundation

enum AppLinks {
    static let support = requiredURL("https://github.com/adouanisas/sixfour-chess/issues")

    // Each release line keeps its own policy, including after a newer version is published.
    private static let policy = requiredURL("https://adouanisas.github.io/six-four-chess-site/privacy/v2.3/")

    private static func requiredURL(_ string: String) -> URL {
        guard let url = URL(string: string) else {
            preconditionFailure("Invalid app link URL: \(string)")
        }
        return url
    }

    static func privacyPolicy(for locale: Locale) -> URL {
        switch locale.language.languageCode?.identifier {
        case "fr": policy.appending(path: "privacy-fr.html")
        case "it": policy.appending(path: "privacy-it.html")
        default: policy
        }
    }
}
