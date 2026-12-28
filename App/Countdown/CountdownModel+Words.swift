import AdAstraCore
import Foundation

extension CountdownModel {
  var services: AppServices { model.services }
  var calendar: Calendar { .autoupdatingCurrent }
  var catalog: Catalog? { services.catalog.state.catalog }
  var entry: LaunchEntry? { catalog?.launches.first { $0.id == launchID } }

  var launchWords: LaunchWords { services.launchWords(for: launchID) }

  var title: String { entry?.title ?? "" }

  /// What the launch is, in the plain words of its own broadcast.
  var plainLine: String? {
    let own = catalog?.videos.filter { $0.launchID == launchID && !$0.description.isEmpty } ?? []
    return own.max { $0.date < $1.date }?.description
  }

  /// Only the launch's own file tells a liftoff from a launch that was withdrawn or moved. The file is let go in time,
  /// and what it said stands.
  var hasLiftedOff: Bool {
    guard entry != nil else { return false }
    return services.launches.launchFile(launchID).map { $0.status == .liftedOff } ?? (liftoffShownAt != nil)
  }

  var livestreamHasEnded: Bool {
    catalog?.videos.contains { $0.launchID == launchID && $0.state == .ended } == true
  }

  var state: NextLaunch.State { model.nextLaunch.state(now: now, calendar: calendar) }

  var words: CountdownWords {
    if liftoffShownAt != nil { return .liftoffAlone }
    return CountdownWords.make(
      for: state, plannedLine: model.nextLaunch.plannedLine(now: now, calendar: calendar), now: now, calendar: calendar,
      words: launchWords
    )
  }

  var promises: [String] {
    if liftoffShownAt != nil { return [] }
    let hasBroadcast = catalog?.videos.contains { $0.launchID == launchID } == true
    return CountdownWords.promises(startsAutomatically: model.nextLaunch.startsAutomatically(now: now), hasBroadcast: hasBroadcast)
  }

  func pictureLine(for picture: Video) -> String? {
    LaunchPicture.line(for: picture, launchID: launchID, now: now, calendar: calendar)
  }

  /// A line for each picture that may be on screen and is not the launch's own.
  var pictureLines: [(id: String, line: String)] {
    let kept = shownPicture.map { shown in pictures.contains { $0.id == shown.id } ? [] : [shown] } ?? []
    return (pictures + kept).compactMap { picture in pictureLine(for: picture).map { (picture.id, $0) } }
  }

  var shownLine: String? { shownPicture.flatMap(pictureLine) }
}
