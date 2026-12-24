import Foundation

enum CatalogMerge {
  static func merged(_ list: Catalog, _ history: Catalog?) -> Catalog {
    guard let history else { return list }
    let videoIDs = Set(list.videos.map(\.id))
    let launchIDs = Set(list.launches.map(\.id))
    var shown = list
    shown.videos += history.videos.filter { video in
      !videoIDs.contains(video.id) && video.state != .live && video.state != .upcoming
    }
    shown.launches += history.launches.filter { launch in
      !launchIDs.contains(launch.id) && launch.plannedLiftoffAt.map { $0 <= list.generatedAt } != false
    }
    return shown
  }
}
