import Foundation

/// Consent permission types.
enum ConsentPermission: String, CaseIterable, Codable {
    case gameDataStorage = "game_data_storage"
    case performanceAnalytics = "performance_analytics"

    var localizedName: String {
        switch self {
        case .gameDataStorage:
            return NSLocalizedString("consent.permission.storage.name", comment: "")
        case .performanceAnalytics:
            return NSLocalizedString("consent.permission.analytics.name", comment: "")
        }
    }

    var localizedDescription: String {
        switch self {
        case .gameDataStorage:
            return NSLocalizedString("consent.permission.storage.desc", comment: "")
        case .performanceAnalytics:
            return NSLocalizedString("consent.permission.analytics.desc", comment: "")
        }
    }
}
