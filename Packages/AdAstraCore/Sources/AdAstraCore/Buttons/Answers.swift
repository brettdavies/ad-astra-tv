/// What answers a press of Back.
public enum BackAnswer<Act: Hashable & Sendable>: Hashable, Sendable {
  case system(SystemBack)
  /// The page is left: by the stack's one rule, by `WindowBack`, or by the stack itself.
  case stack
  case app(Act)
  /// The app takes the press and does nothing with it.
  case swallowed
}

/// What answers any other press.
public enum Answer<System: Hashable & Sendable, Act: Hashable & Sendable>: Hashable, Sendable {
  case system(System), app(Act), swallowed
  /// The app doesn't listen.
  case passedOn
}

public enum SystemBack: Sendable { case goesHome, hidesBar, closesPanel, closesMenu, closesAlert }

public enum SystemPlayPause: Sendable { case toggles }

public enum SystemMove: Sendable { case movesFocus, opensPanel, skips }

/// A promise that only tests check: Select is the action of the button in focus.
public enum Select: Sendable {
  case pressesControl, types, opensPageOrPlays, chooses, pausesAndShowsBar, toggles, fillsScreen, goesToControls, replaces
  case nothing
}

/// A direction held down. Holding Back goes Home from everywhere, and no app can change that.
public enum Hold: Sendable { case repeats, scrubs, pagesText, nothing }

/// `.app` means: there, when it is there, and otherwise as the system does.
public struct Arrows<Move: Hashable & Sendable>: Hashable, Sendable {
  public let up, down, left, right: Answer<SystemMove, Move>

  static var focus: Arrows { Arrows(up: .system(.movesFocus), down: .system(.movesFocus), left: .system(.movesFocus), right: .system(.movesFocus)) }
}

/// One line of the table. No field has a default, so a line can't leave a button out.
public struct Buttons<Act: Hashable & Sendable, Move: Hashable & Sendable>: Hashable, Sendable {
  public let back: BackAnswer<Act>
  public let playPause: Answer<SystemPlayPause, Act>
  public let select: Select
  public let arrows: Arrows<Move>
  public let hold: Hold

  init(_ back: BackAnswer<Act>, _ playPause: Answer<SystemPlayPause, Act>, _ select: Select, _ arrows: Arrows<Move>, _ hold: Hold) {
    (self.back, self.playPause, self.select, self.arrows, self.hold) = (back, playPause, select, arrows, hold)
  }
}

/// Where a press can land on one page. `Act` and `Move` are all that the page itself does with a press.
public protocol RemoteSituation: Hashable, Sendable {
  associatedtype Act: Hashable & Sendable = Never
  associatedtype Move: Hashable & Sendable = Never
  var buttons: Buttons<Act, Move> { get }
}
