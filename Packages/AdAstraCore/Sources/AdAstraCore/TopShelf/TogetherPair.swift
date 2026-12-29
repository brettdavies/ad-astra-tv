import Foundation

/// Two finished broadcasts of two different launches that Launch Together can line up.
public struct TogetherPair: Sendable, Equatable {
  public let first: Video
  public let second: Video
  let firstLaunch: LaunchEntry
  let secondLaunch: LaunchEntry

  /// The one test for a broadcast: finished and playable, and its launch has a file address, has flown, and has a
  /// signed-off liftoff. The list gives a planned liftoff only to launches still ahead, so a called-off attempt does
  /// not pass.
  public static func canStart(_ video: Video, launch: LaunchEntry?) -> Bool {
    guard let launch, launch.id == video.launchID else { return false }
    return ShelfPlan.isRecording(video) && video.kind == .broadcast && launch.url != nil
      && launch.plannedLiftoffAt == nil && launch.isLiftoffSignedOff
  }

  public static func canPair(_ first: Video, _ second: Video, in catalog: Catalog) -> Bool {
    first.id != second.id && first.launchID != second.launchID
      && [first, second].allSatisfy { video in
        canStart(video, launch: catalog.launches.first { $0.id == video.launchID })
      }
  }

  /// The newest broadcast that can start, and the newest of another launch, found in one pass over the list.
  static func newest(in catalog: Catalog) -> TogetherPair? {
    let launches = Dictionary(catalog.launches.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    var top: Video?
    var other: Video?
    for video in catalog.videos where canStart(video, launch: video.launchID.flatMap { launches[$0] }) {
      guard let current = top else {
        top = video
        continue
      }
      if NewestVideos.isNewer(video, than: current) {
        if video.launchID != current.launchID { other = current }
        top = video
      } else if video.launchID != current.launchID, other.map({ NewestVideos.isNewer(video, than: $0) }) ?? true {
        other = video
      }
    }
    guard let top, let other, let firstLaunch = top.launchID.flatMap({ launches[$0] }),
          let secondLaunch = other.launchID.flatMap({ launches[$0] })
    else { return nil }
    return TogetherPair(first: top, second: other, firstLaunch: firstLaunch, secondLaunch: secondLaunch)
  }

  /// False when a launch newer than either is missing from the pair, for want of a signed-off liftoff for instance.
  func isMostRecent(in catalog: Catalog) -> Bool {
    let ahead = Set(catalog.launches.filter { $0.plannedLiftoffAt != nil }.map(\.id))
    return !catalog.videos.contains { video in
      guard let launch = video.launchID, launch != firstLaunch.id, launch != secondLaunch.id else { return false }
      return video.kind == .broadcast && video.state != .upcoming && !ahead.contains(launch) && video.date > second.date
    }
  }
}
