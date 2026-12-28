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

  /// A play order that ends at its first entry, the last turn before liftoff. A photo can be in it more than once.
  private(set) var photos: [CountdownImage] = []
  private(set) var stills: [CountdownImage] = []
  /// The one whose turn it is.
  private(set) var picture: CountdownImage?
  /// Counts the turns, so that a lone picture that failed to load is tried again.
  private(set) var number = 0
  private var changedAt = Date.distantPast
  private var clockTurn: Int?
  /// The clock's turn that this one began with.
  private var begunBy: Int?
  /// Where in the list the last photo stands whose turn it was, for the steps without a clock.
  private var place = 0
  private var photoID: String?
  /// The photo that was on screen when this turn began, which must not have this turn too.
  private var photoBefore: String?
  private var failedPhotos: Set<String> = []

  /// A newer list leaves the picture on screen alone, unless that picture is no longer in it.
  mutating func refresh(
    photos newPhotos: [Photo], stills newStills: [Video], shown: CountdownImage?, at now: Date, isAvailable: (String) -> Bool
  ) {
    let held = photos
    photos = newPhotos.map(CountdownImage.photo)
    stills = newStills.map(CountdownImage.still)
    if !photos.isEmpty {
      guard photos != held else { return }
      place = photos.indices.filter { photos[$0].id == photoID }.min { abs($0 - place) < abs($1 - place) } ?? 0
      if held.isEmpty { beginTurn(shown: shown, at: now) }
      begunBy = clockTurn
      takePhoto(from: clockTurn ?? place)
      return
    }
    let current = shown ?? picture
    if let current, isAvailable(current.id), picture.map({ isAvailable($0.id) }) != false { return }
    let next = picture?.id == current?.id ? stills.first : still(after: picture)
    beginTurn(shown: shown, at: now)
    picture = next
  }

  /// `clockTurn` is the number of whole turns until liftoff, and nil while no clock runs.
  mutating func pass(to now: Date, clockTurn newTurn: Int?, shown: CountdownImage?) {
    clockTurn = newTurn
    let followsClock = !photos.isEmpty && clockTurn != nil
    guard followsClock ? clockTurn != begunBy : abs(now.timeIntervalSince(changedAt)) >= Self.seconds else { return }
    beginTurn(shown: shown, at: now)
    if photos.isEmpty { picture = still(after: picture) } else { takePhoto(from: clockTurn ?? place - 1) }
  }

  /// With a photo on screen, the next one that can load follows it, and it stays when none can.
  mutating func loadFailed(_ failed: CountdownImage, shown: CountdownImage?) {
    guard failed.isPhoto, failed.id == picture?.id else { return }
    failedPhotos.insert(failed.id)
    if shown?.isPhoto == true {
      if let next = photoPlace(for: clockTurn ?? place) { take(next) }
    } else if !stills.isEmpty {
      picture = still(after: shown)
    }
  }

  private mutating func beginTurn(shown: CountdownImage?, at now: Date) {
    photoBefore = shown?.isPhoto == true ? shown?.id : nil
    failedPhotos = []
    begunBy = clockTurn
    number += 1
    changedAt = now
  }

  private mutating func takePhoto(from due: Int) {
    if let next = photoPlace(for: due) ?? nearest(to: due, besides: []) { take(next) }
  }

  private mutating func take(_ next: Int) {
    place = next
    picture = photos[next]
    photoID = photos[next].id
  }

  /// In place of a photo that can't have its turn comes one that is not the clock's next either, or the next turn would
  /// have to skip too, and the page would run ahead of the list.
  private func photoPlace(for due: Int) -> Int? {
    guard let first = nearest(to: due, besides: [photoBefore]) else { return nil }
    guard let clockTurn, photos[first].id != photos[clockTurn % photos.count].id else { return first }
    let next = photos[(clockTurn + photos.count - 1) % photos.count].id
    return nearest(to: due, besides: [photoBefore, next]) ?? first
  }

  /// The clock counts down through the list, so the photo that comes next is the one before in it.
  private func nearest(to due: Int, besides unwanted: [String?]) -> Int? {
    let count = photos.count
    return photos.indices.lazy.map { ((due - $0) % count + count) % count }
      .first { !unwanted.contains(photos[$0].id) && !failedPhotos.contains(photos[$0].id) }
  }

  private func still(after current: CountdownImage?) -> CountdownImage? {
    let place = stills.firstIndex { $0.id == current?.id }
    return place.map { stills[($0 + 1) % stills.count] } ?? stills.first
  }
}
