import Foundation

public enum ShelfStyle: String, Sendable, Equatable {
  case cards
  case fullScreen

  public static let key = "shelfStyle"
  static let groupInfoKey = "APP_GROUP_ID"

  public static func read(from defaults: UserDefaults?) -> ShelfStyle {
    defaults?.string(forKey: key).flatMap(ShelfStyle.init(rawValue:)) ?? .cards
  }

  /// The store the app shares with its extension, named by the bundle's `APP_GROUP_ID`; nil when it has none.
  public static func sharedDefaults(in bundle: Bundle = .main) -> UserDefaults? {
    guard let group = bundle.object(forInfoDictionaryKey: groupInfoKey) as? String, !group.isEmpty else { return nil }
    return UserDefaults(suiteName: group)
  }
}
