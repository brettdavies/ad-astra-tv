import Foundation

/// Declaration order is the order on screen.
public enum ControlButton: String, Sendable, Hashable, CaseIterable {
  case two, upToFour, launchTogether, landTogether, liftoff, landing, nextMoment, tryAgain, watchLive, watchFromStart, playFromStart, makeLarge, remove

  public var title: String {
    switch self {
    case .two: "Two"
    case .upToFour: "Up to Four"
    case .launchTogether: "Launch Together"
    case .landTogether: "Land Together"
    case .liftoff: "Liftoff"
    case .landing: "Landing"
    case .nextMoment: "Next Moment"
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
    case .two, .upToFour, .remove, .launchTogether, .landTogether, .liftoff, .landing, .nextMoment: false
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

public enum TogetherControls: Sendable, Equatable {
  case unavailable, offered
  case on(hasNextMoment: Bool, mode: TogetherMode = .launch)
}

public enum ControlTarget: Sendable, Equatable {
  case button(ControlButton), row
}

public enum ControlRules {
  public static let closeSeconds: Double = 15
  public static let lateSelectSeconds: Double = 1
  public static let controlsHint = "Controls"
  public static let fullScreenHint = "Full Screen"
  public static let doneHint = "Done"
  public static let multiviewHint = "Multiview"
  public static let opensFullScreen = "Opens full screen."
  public static let pressDownForControls = "Press down for controls."
  public static let pressBackWhenDone = "Press Back when done."
  public static let pressBackForMultiview = "Press Back for Multiview."
  public static let lineSeconds: Double = 15
  public static let rowLimit = GalleryRules.rowLimit

  /// What Select does on a picture, and so whether "Full Screen" may show: with the controls open it goes to the
  /// controls, unless the one picture is all there is.
  public static func selectOpensFullScreen(_ phase: TilePhase, controlsOpen: Bool, pictures: Int) -> Bool {
    phase.canGoFullScreen && (!controlsOpen || pictures == 1)
  }

  public static func tileHint(opensFullScreen: Bool, opensControlsOnDown: Bool) -> String {
    [opensFullScreen ? Self.opensFullScreen : nil, opensControlsOnDown ? pressDownForControls : nil]
      .compactMap(\.self).joined(separator: " ")
  }

  public static func buttons(
    for picture: SoundPicture, at index: Int, of count: Int, together: TogetherControls = .unavailable,
    canLand: Bool = false
  ) -> [ControlButton] {
    var offered: Set<ControlButton> = []
    if count == 3, index != 0 { offered.insert(.makeLarge) }
    if case let .on(hasNextMoment, mode) = together {
      offered.formUnion([.launchTogether, .remove, mode == .launch ? .liftoff : .landing])
      if canLand || mode != .launch { offered.insert(.landTogether) }
      if hasNextMoment { offered.insert(.nextMoment) }
    } else {
      if count > 1 { offered.formUnion([.two, .upToFour, .remove]) }
      if together == .offered { offered.insert(.launchTogether) }
      if together == .offered, canLand { offered.insert(.landTogether) }
      offered.formUnion(ownButtons(of: picture))
    }
    return ControlButton.allCases.filter(offered.contains)
  }

  private static func ownButtons(of picture: SoundPicture) -> Set<ControlButton> {
    switch picture {
    case .live: [.watchFromStart]
    case .behind: [.watchLive, .watchFromStart]
    case .recording: [.playFromStart]
    case let .ended(canPlayFromStart): canPlayFromStart ? [.playFromStart] : []
    case .cannotPlay: [.tryAgain]
    case .reconnecting, .addressClosed: []
    }
  }

  public static func selectedMode(ofPictures count: Int) -> MultiviewMode? {
    switch count {
    case ..<2: nil
    case 2: .two
    default: .upToFour
    }
  }

  public static func selectedButton(ofPictures count: Int, together: TogetherMode?) -> ControlButton? {
    switch together {
    case nil: selectedMode(ofPictures: count).map(button(for:))
    case .launch: .launchTogether
    case .land: .landTogether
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
    let keepsMode = buttons.first { $0 == .liftoff || $0 == .landing } ?? buttons.first { $0 != .remove }
    return keepsMode.map(ControlTarget.button)
  }

  public static func newest(_ videos: [Video]) -> Video? {
    videos.min { $0.date != $1.date ? $0.date > $1.date : $0.id < $1.id }
  }

  public static func row(in catalog: Catalog, filters: VideoFilters, showing: [String], lead: String?, now: Date) -> [Video] {
    var videos = VideoList.videos(in: catalog, filters: filters, now: now).filter { !showing.contains($0.id) }
    if let lead, let at = videos.firstIndex(where: { $0.id == lead }) {
      videos.insert(videos.remove(at: at), at: 0)
    }
    return Array(videos.prefix(rowLimit))
  }
}
