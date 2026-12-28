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

  /// The turns left until liftoff, counted as the launch's clip counts them, so that both show the same photo.
  var clockTurn: Int? {
    guard model.nextLaunch.launchID == launchID else { return nil }
    return switch state {
    case let .days(_, planned), let .ticking(_, planned), let .comingUp(planned):
      Int(planned.timeIntervalSince(now) / CountdownTurns.seconds)
    default: nil
    }
  }

  func pictureLine(for picture: CountdownImage) -> String? {
    switch picture {
    case let .photo(photo): photo.pictured == nil ? nil : photo.caption.map { "Pictured: \($0)" }
    case let .still(video): LaunchPicture.line(for: video, launchID: launchID, now: now, calendar: calendar)
    }
  }

  /// A line for each picture that may be on screen and is not the launch's own.
  var pictureLines: [(id: String, line: String)] {
    let showsPhotos = shownPicture?.isPhoto ?? !turns.photos.isEmpty
    return withShown(showsPhotos ? turns.photos : turns.stills)
      .compactMap { picture in pictureLine(for: picture).map { (picture.id, $0) } }
  }

  var credits: [(id: String, line: String)] {
    withShown(turns.photos).compactMap { picture in picture.credit.map { (picture.id, $0) } }
  }

  /// Each picture once. The one on screen may have left the list.
  private func withShown(_ pictures: [CountdownImage]) -> [CountdownImage] {
    var seen = Set<String>()
    return (pictures + [shownPicture].compactMap(\.self)).filter { seen.insert($0.id).inserted }
  }
}
