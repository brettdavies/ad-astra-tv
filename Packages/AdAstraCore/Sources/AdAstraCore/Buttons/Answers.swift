/// What the app does with a press of Back or Play/Pause.
public enum Answer<Act: Hashable & Sendable>: Hashable, Sendable {
  case app(Act)
  /// The app takes the press and does nothing with it.
  case swallowed
  /// The app doesn't listen: tvOS answers, or the page is left by the one way back.
  case passedOn
}

/// One line of the table. No field has a default, so a line can't leave a button out.
public struct Buttons<Act: Hashable & Sendable>: Hashable, Sendable {
  public let back: Answer<Act>
  public let playPause: Answer<Act>

  init(_ back: Answer<Act>, _ playPause: Answer<Act>) {
    (self.back, self.playPause) = (back, playPause)
  }
}

/// Where a press can land on one page. `Act` is all that the page itself does with Back and Play/Pause.
public protocol RemoteSituation: Sendable {
  associatedtype Act: Hashable & Sendable
  var buttons: Buttons<Act> { get }
}

/// The directions the app acts on, when what they lead to is there. The focus engine sees every press.
public struct Arrows<Move: Hashable & Sendable>: Hashable, Sendable {
  public let up, down, left, right: Move?

  init(up: Move? = nil, down: Move? = nil, left: Move? = nil, right: Move? = nil) {
    (self.up, self.down, self.left, self.right) = (up, down, left, right)
  }
}
