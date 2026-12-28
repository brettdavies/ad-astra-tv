import AdAstraCore
import Foundation

/// A picture the page can show.
enum CountdownImage: Equatable, Identifiable {
  case photo(Photo)
  /// The still of a broadcast, the launch's own or a past one's.
  case still(Video)

  var id: String {
    switch self {
    case let .photo(photo): photo.id
    case let .still(video): video.id
    }
  }

  var url: URL? {
    switch self {
    case let .photo(photo): photo.url
    case let .still(video): video.images.wideOrSmall
    }
  }

  var credit: String? {
    if case let .photo(photo) = self { photo.credit } else { nil }
  }

  var isPhoto: Bool { credit != nil }
}

/// Whose turn it is on the page: the launch's photos, or stills while it has none or none can be loaded.
struct CountdownTurns {
  /// How long each picture stays.
  static let seconds: Double = 90

  private(set) var photos: [CountdownImage] = []
  private(set) var stills: [CountdownImage] = []
  /// The one whose turn it is.
  private(set) var picture: CountdownImage?
  /// Counts the turns, so that a lone picture that failed to load is tried again.
  private(set) var number = 0
  private var changedAt = Date.distantPast
  private var clockTurn: Int?
  /// The last photo whose turn it was, for the steps while stills stand in.
  private var photoID: String?

  /// A newer list leaves the picture on screen alone, unless that picture is no longer in it.
  mutating func refresh(
    photos newPhotos: [Photo], stills newStills: [Video], shown: CountdownImage?, at now: Date, isAvailable: (String) -> Bool
  ) {
    let held = photos
    photos = newPhotos.map(CountdownImage.photo)
    stills = newStills.map(CountdownImage.still)
    if !photos.isEmpty {
      if photos != held { take(photoDue(steps: 0), at: now) }
      return
    }
    let current = shown ?? picture
    if let current, isAvailable(current.id), picture.map({ isAvailable($0.id) }) != false { return }
    take(picture?.id == current?.id ? stills.first : still(after: picture), at: now)
  }

  /// `clockTurn` is the number of whole turns until liftoff, and nil while no clock runs.
  mutating func pass(to now: Date, clockTurn newTurn: Int?) {
    let isNewTurn = newTurn != clockTurn
    clockTurn = newTurn
    let followsClock = !photos.isEmpty && clockTurn != nil
    guard followsClock ? isNewTurn : abs(now.timeIntervalSince(changedAt)) >= Self.seconds else { return }
    take(photos.isEmpty ? still(after: picture) : photoDue(steps: 1), at: now)
  }

  /// With a photo on screen, that one stays until the next turn.
  mutating func loadFailed(_ failed: CountdownImage, shown: CountdownImage?) {
    guard failed.isPhoto, failed.id == picture?.id, shown?.isPhoto != true, !stills.isEmpty else { return }
    picture = still(after: shown)
  }

  private mutating func take(_ next: CountdownImage?, at now: Date) {
    picture = next
    if let next, next.isPhoto { photoID = next.id }
    number += 1
    changedAt = now
  }

  /// The clock counts down through the list, and so do the steps without one, or a clock that stops would bring back
  /// the photo before.
  private func photoDue(steps: Int) -> CountdownImage {
    if let clockTurn { return photos[clockTurn % photos.count] }
    let place = photos.firstIndex { $0.id == photoID }
    return photos[place.map { ($0 - steps + photos.count) % photos.count } ?? 0]
  }

  private func still(after current: CountdownImage?) -> CountdownImage? {
    let place = stills.firstIndex { $0.id == current?.id }
    return place.map { stills[($0 + 1) % stills.count] } ?? stills.first
  }
}
