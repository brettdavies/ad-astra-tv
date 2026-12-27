import Foundation

public enum TogetherLibrary {
  /// The newest broadcast of each launch that passes `TogetherPair.canStart`, and in a landing mode whose Catalog entry
  /// names a landing of the kind, newest first. Only the list is read, never the launch files.
  public static func videos(in catalog: Catalog, mode: TogetherMode = .launch) -> [Video] {
    let lookup = LaunchNarrowing.Lookup(catalog.launches)
    var newest: [String: Video] = [:]
    for video in catalog.videos {
      let launch = lookup.launch(of: video)
      guard let launchID = video.launchID, TogetherPair.canStart(video, launch: launch),
            launch.map(mode.offers) == true
      else { continue }
      if newest[launchID].map({ NewestVideos.isNewer(video, than: $0) }) ?? true { newest[launchID] = video }
    }
    return newest.values.sorted { NewestVideos.isNewer($0, than: $1) }
  }

  /// The kinds of landing that at least one offered launch has, boosters first.
  public static func kinds(in catalog: Catalog) -> [LandingKind] {
    LandingKind.allCases.filter { !videos(in: catalog, mode: .land($0)).isEmpty }
  }

  /// Whether the Gallery's Land Together card has something to start: two launches that share a kind of landing.
  public static func offersLanding(in catalog: Catalog) -> Bool {
    LandingKind.allCases.contains { videos(in: catalog, mode: .land($0)).count >= TogetherChoices.minimum }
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

  /// Whether the page has one launch and another rocket has some for the same landing site and year.
  public static func needsAnotherRocket(on page: LaunchPage, in catalog: Catalog, calendar: Calendar) -> Bool {
    guard let rocket = page.choice.rocket, page.videos.count == 1 else { return false }
    let lookup = LaunchNarrowing.Lookup(catalog.launches)
    return videos(in: catalog, mode: page.kind.map(TogetherMode.land) ?? .launch).contains { video in
      guard let launch = lookup.launch(of: video), let other = launch.rocket, other != rocket else { return false }
      if case let .year(year) = page.window, calendar.component(.year, from: video.date) != year { return false }
      return page.choice.site == nil || launch.landingSite == page.choice.site
    }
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
