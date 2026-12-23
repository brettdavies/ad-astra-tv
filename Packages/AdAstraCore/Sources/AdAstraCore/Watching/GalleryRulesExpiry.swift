import Foundation

public extension GalleryRules {
  static func secondsUntilRowChanges(in catalog: Catalog, now: Date) -> Double? {
    guard catalog.videos.contains(where: \.isLive) else { return nil }
    let age = now.timeIntervalSince(catalog.generatedAt)
    let allowance = StampFreshness.futureAllowanceSeconds
    if age < -allowance { return -allowance - age }
    return age < VideoList.liveEntryLifetime ? VideoList.liveEntryLifetime - age : nil
  }
}
