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

  /// A play order that ends at its first entry, the last turn before liftoff. A photo can be in it more than once, and
  /// an unknown one keeps its place. Empty when none is known.
  private var entries: [CountdownImage?] = []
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
  /// The photo that was on screen when this turn began, which must not have this turn too.
  private var photoBefore: String?
  private var failedPhotos: Set<String> = []

  var photos: [CountdownImage] { entries.compactMap(\.self) }

  /// While a clock runs, a changed list gives this turn to its own photo for it. Without one, the photo whose turn it is
  /// keeps it while the list has it. A still stays while it is available.
  mutating func refresh(
    photos newPhotos: [Photo?], stills newStills: [Video], shown: CountdownImage?, at now: Date, isAvailable: (String) -> Bool
  ) {
    let held = entries
    entries = newPhotos.contains { $0 != nil } ? newPhotos.map { $0.map(CountdownImage.photo) } : []
    stills = newStills.map(CountdownImage.still)
    if !entries.isEmpty {
      guard entries != held else { return }
      let current = held.isEmpty ? nil : held[place]?.id
      place = entries.indices.filter { entries[$0]?.id == current }.min { abs($0 - place) < abs($1 - place) } ?? 0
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
    let followsClock = !entries.isEmpty && clockTurn != nil
    guard followsClock ? clockTurn != begunBy : abs(now.timeIntervalSince(changedAt)) >= Self.seconds else { return }
    beginTurn(shown: shown, at: now)
    if entries.isEmpty { picture = still(after: picture) } else { takePhoto(from: clockTurn ?? place - 1) }
  }

  /// The next photo that can load takes the turn. When none can, the photo on screen stays, or a still stands in.
  mutating func loadFailed(_ failed: CountdownImage, shown: CountdownImage?) {
    guard failed.isPhoto, failed.id == picture?.id else { return }
    failedPhotos.insert(failed.id)
    if let next = photoPlace(for: clockTurn ?? place) {
      take(next)
    } else if shown?.isPhoto != true, !stills.isEmpty {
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
    picture = entries[next]
  }

  /// In place of a photo that can't have its turn comes one that is not the clock's next either, or the next turn would
  /// have to skip too, and the page would run ahead of the list.
  private func photoPlace(for due: Int) -> Int? {
    guard let first = nearest(to: due, besides: [photoBefore]) else { return nil }
    guard let clockTurn, entries[first]?.id != entries[clockTurn % entries.count]?.id else { return first }
    let next = entries[(clockTurn + entries.count - 1) % entries.count]?.id
    return nearest(to: due, besides: [photoBefore, next]) ?? first
  }

  /// The clock counts down through the list, so the photo that comes next is the one before in it.
  private func nearest(to due: Int, besides unwanted: [String?]) -> Int? {
    let count = entries.count
    return entries.indices.lazy.map { ((due - $0) % count + count) % count }
      .first { entries[$0].map { !unwanted.contains($0.id) && !failedPhotos.contains($0.id) } ?? false }
  }

  private func still(after current: CountdownImage?) -> CountdownImage? {
    let place = stills.firstIndex { $0.id == current?.id }
    return place.map { stills[($0 + 1) % stills.count] } ?? stills.first
  }
}
