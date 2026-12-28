import Foundation

/// The pictures that stand for a launch: its own, then those of finished broadcasts of the same rocket. A borrowed one
/// is always named by `line`.
public enum LaunchPicture {
  private static let mostInTurn = 8

  /// The launch's own picture, else the newest borrowed one.
  public static func video(for launchID: String, in catalog: Catalog) -> Video? {
    candidates(for: launchID, in: catalog).first
  }

  /// The pictures to show one after the other: the newest of each launch, starting with the one `video` gives.
  public static func turn(for launchID: String, in catalog: Catalog) -> [Video] {
    var launches: Set<String?> = []
    return Array(candidates(for: launchID, in: catalog).filter { launches.insert($0.launchID).inserted }.prefix(mostInTurn))
  }

  public static func isAvailable(_ videoID: String, for launchID: String, in catalog: Catalog) -> Bool {
    candidates(for: launchID, in: catalog).contains { $0.id == videoID }
  }

  public static func line(for picture: Video, launchID: String, now: Date, calendar: Calendar) -> String? {
    guard picture.launchID != launchID else { return nil }
    return "Pictured: \(picture.shortName), \(GalleryRules.caption(for: picture, now: now, calendar: calendar))"
  }

  /// The launch's own come first, and each group has its newest first.
  private static func candidates(for launchID: String, in catalog: Catalog) -> [Video] {
    let pictured = catalog.videos.filter { $0.images.wideOrSmall != nil }.sorted { $0.date > $1.date }
    let own = pictured.filter { $0.launchID == launchID }
    guard let rocket = catalog.launches.first(where: { $0.id == launchID })?.rocket else { return own }
    let sameRocket = Set(catalog.launches.filter { $0.rocket == rocket && $0.id != launchID }.map(\.id))
    return own + pictured.filter { $0.state == .ended && $0.launchID.map(sameRocket.contains) == true }
  }
}
