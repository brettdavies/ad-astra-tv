import Foundation

public enum TogetherLibrary {
  /// The newest broadcast of each launch that passes `TogetherPair.canStart`, newest first.
  public static func videos(in catalog: Catalog) -> [Video] {
    let lookup = LaunchNarrowing.Lookup(catalog.launches)
    var newest: [String: Video] = [:]
    for video in catalog.videos {
      guard let launchID = video.launchID, TogetherPair.canStart(video, launch: lookup.launch(of: video)) else { continue }
      if newest[launchID].map({ NewestVideos.isNewer(video, than: $0) }) ?? true { newest[launchID] = video }
    }
    return newest.values.sorted { NewestVideos.isNewer($0, than: $1) }
  }

  /// The page's newest launch and the next newest on the page with the same rocket. A launch with no rocket named
  /// pairs with none.
  public static func readyPair(on page: LaunchPage, in catalog: Catalog) -> TogetherPair? {
    let lookup = LaunchNarrowing.Lookup(catalog.launches)
    guard let top = page.videos.first, let topLaunch = lookup.launch(of: top), let rocket = topLaunch.rocket else {
      return nil
    }
    for video in page.videos.dropFirst() {
      if let launch = lookup.launch(of: video), launch.rocket == rocket {
        return TogetherPair(first: top, second: video, firstLaunch: topLaunch, secondLaunch: launch)
      }
    }
    return nil
  }

  /// The chosen videos from two up, the ready-made pair when none is chosen, and nothing for one. Choices are
  /// looked up in the Catalog, not on the page, because a menu change keeps them.
  public static func start(choices: TogetherChoices, on page: LaunchPage, in catalog: Catalog) -> [Video] {
    let byID = Dictionary(catalog.videos.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let chosen = choices.ids.compactMap { byID[$0] }
    switch chosen.count {
    case 0: return readyPair(on: page, in: catalog).map { [$0.first, $0.second] } ?? []
    case 1: return []
    default: return chosen
    }
  }
}
