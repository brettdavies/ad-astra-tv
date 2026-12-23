import Foundation

/// Declaration order is the order on screen.
public enum ControlButton: String, Sendable, Hashable, CaseIterable {
  case two, upToFour, tryAgain, watchLive, watchFromStart, playFromStart, makeLarge, remove

  public var title: String {
    switch self {
    case .two: "Two"
    case .upToFour: "Up to Four"
    case .tryAgain: "Try Again"
    case .watchLive: "Watch Live"
    case .watchFromStart: "Watch from Start"
    case .playFromStart: "Play from Start"
    case .makeLarge: "Make Large"
    case .remove: "Remove"
    }
  }

  public var spoken: String {
    switch self {
    case .two: "Two videos"
    case .upToFour: "Up to four videos"
    default: title
    }
  }

  public var actsOnPicture: Bool {
    switch self {
    case .tryAgain, .watchLive, .watchFromStart, .playFromStart, .makeLarge: true
    case .two, .upToFour, .remove: false
    }
  }
}

public enum SoundPicture: Sendable, Equatable {
  case live, behind, recording, reconnecting, ended(canPlayFromStart: Bool), cannotPlay, addressClosed

  public var isOver: Bool {
    switch self {
    case .ended, .cannotPlay, .addressClosed: true
    case .live, .behind, .recording, .reconnecting: false
    }
  }
}

public enum ControlTarget: Sendable, Equatable {
  case button(ControlButton), row
}

public enum ControlRules {
  public static let closeSeconds: Double = 15
  public static let firstTimeSeconds: Double = 5
  public static let lineSeconds: Double = 15
  public static let rowLimit = GalleryRules.rowLimit

  public static func buttons(for picture: SoundPicture, at index: Int, of count: Int) -> [ControlButton] {
    var offered: Set<ControlButton> = []
    if count > 1 { offered.formUnion([.two, .upToFour, .remove]) }
    if count == 3, index != 0 { offered.insert(.makeLarge) }
    switch picture {
    case .live: offered.insert(.watchFromStart)
    case .behind: offered.formUnion([.watchLive, .watchFromStart])
    case .recording: offered.insert(.playFromStart)
    case let .ended(canPlayFromStart): if canPlayFromStart { offered.insert(.playFromStart) }
    case .cannotPlay: offered.insert(.tryAgain)
    case .reconnecting, .addressClosed: break
    }
    return ControlButton.allCases.filter(offered.contains)
  }

  public static func selectedMode(ofPictures count: Int) -> MultiviewMode? {
    switch count {
    case ..<2: nil
    case 2: .two
    default: .upToFour
    }
  }

  public static func button(for mode: MultiviewMode) -> ControlButton {
    mode == .two ? .two : .upToFour
  }

  public static func replaces(_ picture: SoundPicture, ofPictures count: Int) -> Bool {
    count >= TileLayout.maxPictures || picture.isOver
  }

  public static func heading(replacing title: String?, asksToAdd: Bool) -> String {
    if let title { return "Replace \(title)" }
    return asksToAdd ? "Add a video" : "Add Video"
  }

  public static func targetAfterPress(on buttons: [ControlButton]) -> ControlTarget {
    buttons.first(where: \.actsOnPicture).map(ControlTarget.button) ?? .row
  }

  public static func firstFocus(rowIsEmpty: Bool, buttons: [ControlButton]) -> ControlTarget? {
    if !rowIsEmpty { return .row }
    return buttons.first { $0 != .remove }.map(ControlTarget.button)
  }

  public static func newest(_ videos: [Video]) -> Video? {
    videos.min { $0.date != $1.date ? $0.date > $1.date : $0.id < $1.id }
  }

  public static func row(in catalog: Catalog, showing: [String], lead: String?, now: Date) -> [Video] {
    var videos = VideoList.videos(in: catalog, filters: VideoFilters(), now: now).filter { !showing.contains($0.id) }
    if let lead, let at = videos.firstIndex(where: { $0.id == lead }) {
      videos.insert(videos.remove(at: at), at: 0)
    }
    return Array(videos.prefix(rowLimit))
  }
}
