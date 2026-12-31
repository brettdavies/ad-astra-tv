// What each remote button does wherever a press can land. Pages answer Back and Play/Pause only through these lines.

// swiftformat:disable consecutiveSpaces consistentSwitchCaseSpacing
// swiftlint:disable comma
//                                      Back                       Play/Pause                 Select              Directions  Held

/// The places where the app itself answers nothing.
public enum PlainSituation: RemoteSituation, CaseIterable {
  case opening, openingStill, trouble, countdown, settings, helpPage, menuOpen, menuClosing, alert

  public var buttons: Buttons<Never, Never> {
    switch self {
    case .opening:              Buttons(.system(.goesHome),        .passedOn,                 .nothing,           .focus,     .nothing)
    case .trouble:              Buttons(.system(.goesHome),        .passedOn,                 .pressesControl,    .focus,     .repeats)
    case .openingStill:         Buttons(.stack,                    .passedOn,                 .nothing,           .focus,     .nothing)
    case .countdown, .settings: Buttons(.stack,                    .passedOn,                 .pressesControl,    .focus,     .repeats)
    case .helpPage:             Buttons(.stack,                    .passedOn,                 .nothing,           .focus,     .repeats)
    case .menuOpen:             Buttons(.system(.closesMenu),      .passedOn,                 .pressesControl,    .focus,     .repeats)
    case .menuClosing:          Buttons(.stack,                    .passedOn,                 .nothing,           .focus,     .nothing)
    case .alert:                Buttons(.system(.closesAlert),     .passedOn,                 .pressesControl,    .focus,     .repeats)
    }
  }
}

public enum GallerySituation: RemoteSituation, CaseIterable {
  /// `nothingToPlay`: a card or button with no stills, or while saved stills have no connection.
  case firstStill, still, control, nothingToPlay
  public enum Act: Sendable { case climbsToFirstStill, playsStill }

  public var buttons: Buttons<Act, Never> {
    switch self {
    case .firstStill:           Buttons(.system(.goesHome),        .app(.playsStill),         .opensPageOrPlays,  .focus,     .repeats)
    case .still:                Buttons(.app(.climbsToFirstStill), .app(.playsStill),         .opensPageOrPlays,  .focus,     .repeats)
    case .control:              Buttons(.app(.climbsToFirstStill), .passedOn,                 .pressesControl,    .focus,     .repeats)
    case .nothingToPlay:        Buttons(.system(.goesHome),        .passedOn,                 .pressesControl,    .focus,     .repeats)
    }
  }
}

public enum BrowseSituation: RemoteSituation, CaseIterable {
  /// `control`: a menu, Search, Watch Live, Try Again, or Show All.
  case still, stillBelow, stillBelowWithoutYearMenu, control
  public enum Act: Sendable { case climbsToYearMenu, playsStill }
  public enum Move: Sendable { case stillBelow, liveNotice }

  public var buttons: Buttons<Act, Move> {
    let grid = Arrows<Move>(up: .app(.liveNotice), down: .app(.stillBelow), left: .system(.movesFocus), right: .app(.liveNotice))
    let menus = Arrows<Move>(up: .system(.movesFocus), down: .system(.movesFocus), left: .system(.movesFocus), right: .app(.liveNotice))
    return switch self {
    case .still:                Buttons(.stack,                    .app(.playsStill),         .opensPageOrPlays,  grid,       .repeats)
    case .stillBelow:           Buttons(.app(.climbsToYearMenu),   .app(.playsStill),         .opensPageOrPlays,  grid,       .repeats)
    case .stillBelowWithoutYearMenu: Buttons(.stack,               .app(.playsStill),         .opensPageOrPlays,  grid,       .repeats)
    case .control:              Buttons(.stack,                    .swallowed,                .pressesControl,    menus,      .repeats)
    }
  }
}

public enum SearchSituation: RemoteSituation, CaseIterable {
  case keyboard, still, stillBelow, tryAgain
  public enum Act: Sendable { case climbsToFirstStill, playsStill }
  public enum Move: Sendable { case stillBelow }

  public var buttons: Buttons<Act, Move> {
    let grid = Arrows<Move>(up: .system(.movesFocus), down: .app(.stillBelow), left: .system(.movesFocus), right: .system(.movesFocus))
    return switch self {
    case .keyboard:             Buttons(.stack,                    .swallowed,                .types,             .focus,     .repeats)
    case .still:                Buttons(.stack,                    .app(.playsStill),         .opensPageOrPlays,  grid,       .repeats)
    case .stillBelow:           Buttons(.app(.climbsToFirstStill), .app(.playsStill),         .opensPageOrPlays,  grid,       .repeats)
    case .tryAgain:             Buttons(.stack,                    .swallowed,                .pressesControl,    .focus,     .repeats)
    }
  }
}

public enum TogetherSituation: RemoteSituation, CaseIterable {
  /// `control`: a menu, Watch Live, Try Again, or a row or button of the list.
  case still, stillBelow, stillBelowWithoutYearMenu, control
  public enum Act: Sendable { case climbsToYearMenu, starts }
  public enum Move: Sendable { case stillBelow }

  public var buttons: Buttons<Act, Move> {
    let grid = Arrows<Move>(up: .system(.movesFocus), down: .app(.stillBelow), left: .system(.movesFocus), right: .system(.movesFocus))
    return switch self {
    case .still:                Buttons(.stack,                    .app(.starts),             .chooses,           grid,       .repeats)
    case .stillBelow:           Buttons(.app(.climbsToYearMenu),   .app(.starts),             .chooses,           grid,       .repeats)
    case .stillBelowWithoutYearMenu: Buttons(.stack,               .app(.starts),             .chooses,           grid,       .repeats)
    case .control:              Buttons(.stack,                    .app(.starts),             .pressesControl,    .focus,     .repeats)
    }
  }
}

/// The top of the list on a Together page: its first row, or Start with nothing chosen.
public enum TogetherListTop: RemoteSituation, CaseIterable {
  case top
  public enum Move: Sendable { case lastMenu }

  public var buttons: Buttons<TogetherSituation.Act, Move> {
    let list = Arrows<Move>(up: .app(.lastMenu), down: .system(.movesFocus), left: .system(.movesFocus), right: .system(.movesFocus))
    return switch self {
    case .top:                  Buttons(.stack,                    .app(.starts),             .pressesControl,    list,       .repeats)
    }
  }
}

public enum MissionSituation: RemoteSituation, CaseIterable {
  /// `text`: the facts, which take focus at the largest text.
  case control, text
  public enum Act: Sendable { case pressesFirstButton }

  public var buttons: Buttons<Act, Never> {
    switch self {
    case .control:              Buttons(.stack,                    .app(.pressesFirstButton), .pressesControl,    .focus,     .repeats)
    case .text:                 Buttons(.stack,                    .app(.pressesFirstButton), .nothing,           .focus,     .repeats)
    }
  }
}

public enum TextSituation: RemoteSituation, CaseIterable {
  case text
  public enum Move: Sendable { case pagesText }

  public var buttons: Buttons<Never, Move> {
    let text = Arrows<Move>(up: .app(.pagesText), down: .app(.pagesText), left: .system(.movesFocus), right: .system(.movesFocus))
    return switch self {
    case .text:                 Buttons(.stack,                    .passedOn,                 .nothing,           text,       .pagesText)
    }
  }
}

public struct VideoSituation: RemoteSituation {
  public enum Showing: CaseIterable, Sendable { case nothing, bar, panel, offer, cover }
  /// The player ignores Play/Pause on a young livestream. `togglesIfSystemDoesNot` waits to see, and then toggles.
  public enum Act: Sendable { case closesOffer, togglesIfSystemDoesNot }
  public enum Move: Sendable { case closesOffer }

  public let showing: Showing
  public let isLive: Bool

  public init(showing: Showing, isLive: Bool) { (self.showing, self.isLive) = (showing, isLive) }

  public var buttons: Buttons<Act, Move> {
    let toggle: Answer<SystemPlayPause, Act> = isLive ? .app(.togglesIfSystemDoesNot) : .system(.toggles)
    let video = Arrows<Move>(up: .passedOn, down: .system(.opensPanel), left: .system(.skips), right: .system(.skips))
    let offer = Arrows<Move>(up: .app(.closesOffer), down: .app(.closesOffer), left: .system(.movesFocus), right: .system(.movesFocus))
    return switch showing {
    case .nothing:              Buttons(.stack,                    toggle,                    .pausesAndShowsBar, video,      .scrubs)
    case .bar:                  Buttons(.system(.hidesBar),        toggle,                    .toggles,           .focus,     .scrubs)
    case .panel:                Buttons(.system(.closesPanel),     toggle,                    .pressesControl,    .focus,     .repeats)
    case .offer:                Buttons(.app(.closesOffer),        toggle,                    .pressesControl,    offer,      .repeats)
    case .cover:                Buttons(.stack,                    .passedOn,                 .pressesControl,    .focus,     .nothing)
    }
  }
}

public enum PicturesSituation: RemoteSituation, CaseIterable {
  /// The first three have the controls closed. `lone`: the only picture, whose controls can't close.
  case picture, inMode, controlsJustClosed
  case lone, loneControl, pictureOverControls, control, replacing
  public enum Act: Sendable { case closesControls, cancelsReplacing, leavesMode, toggles }
  public enum Move: Sendable { case opensControls }

  public var buttons: Buttons<Act, Move> {
    let tile = Arrows<Move>(up: .app(.opensControls), down: .app(.opensControls), left: .system(.movesFocus), right: .system(.movesFocus))
    return switch self {
    case .picture:              Buttons(.stack,                    .app(.toggles),            .fillsScreen,       tile,       .repeats)
    case .inMode:               Buttons(.app(.leavesMode),         .app(.toggles),            .fillsScreen,       tile,       .repeats)
    case .controlsJustClosed:   Buttons(.swallowed,                .app(.toggles),            .nothing,           tile,       .repeats)
    case .lone:                 Buttons(.stack,                    .app(.toggles),            .fillsScreen,       .focus,     .repeats)
    case .loneControl:          Buttons(.stack,                    .app(.toggles),            .pressesControl,    .focus,     .repeats)
    case .pictureOverControls:  Buttons(.app(.closesControls),     .app(.toggles),            .goesToControls,    .focus,     .repeats)
    case .control:              Buttons(.app(.closesControls),     .app(.toggles),            .pressesControl,    .focus,     .repeats)
    case .replacing:            Buttons(.app(.cancelsReplacing),   .app(.toggles),            .replaces,          .focus,     .repeats)
    }
  }
}

// swiftlint:enable comma
// swiftformat:enable consecutiveSpaces consistentSwitchCaseSpacing
