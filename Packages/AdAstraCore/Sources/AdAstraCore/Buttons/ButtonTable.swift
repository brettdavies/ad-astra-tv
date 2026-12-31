// What the app does with each remote button. A line is here only when the app reads it. Not here: Back in the player and
// in Multiview, Up and Down on an offer, and paging through text.

// swiftformat:disable consecutiveSpaces consistentSwitchCaseSpacing
// swiftlint:disable comma
//                                           Back                              Play/Pause

public enum GallerySituation: RemoteSituation {
  /// `nothingToPlay`: a card or button with no stills, or while saved stills have no connection.
  case firstStill, still, control, nothingToPlay
  public enum Act: Sendable { case climbsToFirstStill, playsStill }

  public var buttons: Buttons<Act> {
    switch self {
    case .firstStill:                Buttons(.passedOn,                        .app(.playsStill))
    case .still:                     Buttons(.app(.climbsToFirstStill),        .app(.playsStill))
    case .control:                   Buttons(.app(.climbsToFirstStill),        .passedOn)
    case .nothingToPlay:             Buttons(.passedOn,                        .passedOn)
    }
  }
}

public enum BrowseSituation: RemoteSituation {
  /// `control`: a menu, Search, Watch Live, Try Again, or Show All.
  case still, stillBelow, stillBelowWithoutYearMenu, control
  public enum Act: Sendable { case climbsToYearMenu, climbsToFirstStill, playsStill }

  public var buttons: Buttons<Act> {
    switch self {
    case .still:                     Buttons(.passedOn,                        .app(.playsStill))
    case .stillBelow:                Buttons(.app(.climbsToYearMenu),          .app(.playsStill))
    case .stillBelowWithoutYearMenu: Buttons(.app(.climbsToFirstStill),        .app(.playsStill))
    case .control:                   Buttons(.passedOn,                        .swallowed)
    }
  }
}

public enum SearchSituation: RemoteSituation {
  /// `keyboard`: anything that is no still.
  case keyboard, still, stillBelow
  public enum Act: Sendable { case climbsToFirstStill, playsStill }

  public var buttons: Buttons<Act> {
    switch self {
    case .keyboard:                  Buttons(.passedOn,                        .swallowed)
    case .still:                     Buttons(.passedOn,                        .app(.playsStill))
    case .stillBelow:                Buttons(.app(.climbsToFirstStill),        .app(.playsStill))
    }
  }
}

public enum TogetherSituation: RemoteSituation {
  /// `control`: a menu, Watch Live, Try Again, or a row or button of the list.
  case still, stillBelow, stillBelowWithoutYearMenu, control
  public enum Act: Sendable { case climbsToYearMenu, climbsToFirstStill, starts }

  public var buttons: Buttons<Act> {
    switch self {
    case .still:                     Buttons(.passedOn,                        .app(.starts))
    case .stillBelow:                Buttons(.app(.climbsToYearMenu),          .app(.starts))
    case .stillBelowWithoutYearMenu: Buttons(.app(.climbsToFirstStill),        .app(.starts))
    case .control:                   Buttons(.passedOn,                        .app(.starts))
    }
  }
}

public enum MissionSituation: RemoteSituation {
  case control
  public enum Act: Sendable { case pressesFirstButton }

  public var buttons: Buttons<Act> {
    switch self {
    case .control:                   Buttons(.passedOn,                        .app(.pressesFirstButton))
    }
  }
}

/// Watch Live wherever a page shows it. Its line stands before the page's own.
/// Multiview's own Watch Live control is not covered.
public enum WatchLiveSituation: RemoteSituation {
  /// `onTogetherPage`: Play/Pause is Start there, which the page answers.
  case onPage, onTogetherPage
  public enum Act: Sendable { case selects }

  public var buttons: Buttons<Act> {
    switch self {
    case .onPage:                    Buttons(.passedOn,                        .app(.selects))
    case .onTogetherPage:            Buttons(.passedOn,                        .passedOn)
    }
  }
}

// swiftlint:enable comma
// swiftformat:enable consecutiveSpaces consistentSwitchCaseSpacing

/// The player's Play/Pause. It ignores the button on a young livestream, so `togglesIfSystemDoesNot` waits to see.
public struct VideoSituation: Sendable {
  public enum Act: Sendable { case togglesIfSystemDoesNot }

  private let isCovered, isLive: Bool

  public init(isCovered: Bool, isLive: Bool) { (self.isCovered, self.isLive) = (isCovered, isLive) }

  public var playPause: Answer<Act> { isLive && !isCovered ? .app(.togglesIfSystemDoesNot) : .passedOn }
}

public enum PicturesSituation: Sendable {
  case picture
  public enum Act: Sendable { case toggles }

  public var playPause: Answer<Act> { .app(.toggles) }
}

public enum BrowseMove: Sendable { case stillBelow, liveNotice }
public enum SearchButtonMove: Sendable { case liveNotice }
public enum GridMove: Sendable { case stillBelow }
public enum ListMove: Sendable { case lastMenu }
public enum PictureMove: Sendable { case opensControls }

public enum ArrowTable {
  public static let browseStill = Arrows<BrowseMove>(up: .liveNotice, down: .stillBelow, right: .liveNotice)
  public static let browseSearchButton = Arrows<SearchButtonMove>(right: .liveNotice)
  public static let searchStill = Arrows<GridMove>(down: .stillBelow)
  public static let togetherStill = Arrows<GridMove>(down: .stillBelow)
  /// The first row of the list on a Together page, or Start with nothing chosen.
  public static let togetherListTop = Arrows<ListMove>(up: .lastMenu)
  public static let picture = Arrows<PictureMove>(up: .opensControls, down: .opensControls)
}
