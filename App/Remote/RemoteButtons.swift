import AdAstraCore
import SwiftUI

extension View {
  /// Answers Back and Play/Pause as the table says. `perform` is told which act the line names.
  /// With no situation, something inside this view answers, or nothing does.
  func remoteButtons<S: RemoteSituation>(_ situation: S?, perform: @escaping (S.Act) -> Void) -> some View {
    onExitCommand(perform: handler(for: situation?.buttons.back, perform))
      .remotePlayPause(situation?.buttons.playPause, perform: perform)
  }

  /// For a page whose Back the app's one way back answers.
  func remotePlayPause<Act>(_ answer: Answer<Act>?, perform: @escaping (Act) -> Void) -> some View {
    onPlayPauseCommand(perform: handler(for: answer, perform))
  }

  /// For a Watch Live: the button that Play/Pause takes does what Select on it does. With no situation it is no Watch Live.
  func watchLivePlayPause(_ situation: WatchLiveSituation?, select: @escaping () -> Void) -> some View {
    remotePlayPause(situation?.buttons.playPause) { act in
      switch act {
      case .selects: select()
      }
    }
  }

  /// Calls `perform` for the directions the line gives to the app. The focus engine still sees every press.
  func remoteArrows<Move>(_ arrows: Arrows<Move>?, perform: @escaping (Move, MoveCommandDirection) -> Void) -> some View {
    onMoveCommand { direction in
      if let move = arrows?.move(direction) { perform(move, direction) }
    }
  }

  func remoteArrows(_ arrows: StillArrows, on id: String) -> some View {
    onMoveCommand { arrows.press(id, $0) }
  }
}

/// What the directions do on each still of a grid, whichever page's line it is.
struct StillArrows {
  fileprivate let press: (String, MoveCommandDirection) -> Void

  init<Move>(_ arrows: Arrows<Move>, perform: @escaping (Move, String, MoveCommandDirection) -> Void) {
    press = { id, direction in
      if let move = arrows.move(direction) { perform(move, id, direction) }
    }
  }
}

private func handler<Act>(for answer: Answer<Act>?, _ perform: @escaping (Act) -> Void) -> (() -> Void)? {
  switch answer {
  case let .app(act): { perform(act) }
  case .swallowed: {}
  case .passedOn, nil: nil
  }
}

private extension Arrows {
  func move(_ direction: MoveCommandDirection) -> Move? {
    switch direction {
    case .up: up
    case .down: down
    case .left: left
    case .right: right
    @unknown default: nil
    }
  }
}
