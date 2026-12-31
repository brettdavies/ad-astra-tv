import AdAstraCore
import SwiftUI

extension View {
  /// Answers Back and Play/Pause as the table says. `perform` is told which act the line names.
  /// With no situation, something inside this view answers.
  func remoteButtons<S: RemoteSituation>(_ situation: S?, perform: @escaping (S.Act) -> Void) -> some View {
    onExitCommand(perform: handler(for: situation?.buttons.back, perform))
      .remotePlayPause(situation, perform: perform)
  }

  /// For a page whose Back the app's one way back answers.
  func remotePlayPause<S: RemoteSituation>(_ situation: S?, perform: @escaping (S.Act) -> Void) -> some View {
    onPlayPauseCommand(perform: handler(for: situation?.buttons.playPause, perform))
  }

  /// Calls `perform` for the directions the line gives to the app. The focus engine still sees every press.
  func remoteArrows<S: RemoteSituation>(
    _ situation: @escaping @autoclosure () -> S?, perform: @escaping (S.Move, MoveCommandDirection) -> Void
  ) -> some View {
    onMoveCommand { direction in
      if let move = situation()?.buttons.arrows.move(direction) { perform(move, direction) }
    }
  }

  func remoteArrows(_ arrows: StillArrows, on id: String) -> some View {
    onMoveCommand { arrows.press(id, $0) }
  }
}

/// What the directions do on each still of a grid, whichever page's lines it names.
struct StillArrows {
  fileprivate let press: (String, MoveCommandDirection) -> Void

  init<S: RemoteSituation>(
    _ situation: @escaping (String) -> S, perform: @escaping (S.Move, String, MoveCommandDirection) -> Void
  ) {
    press = { id, direction in
      if let move = situation(id).buttons.arrows.move(direction) { perform(move, id, direction) }
    }
  }
}

private func handler<Act>(for answer: BackAnswer<Act>?, _ perform: @escaping (Act) -> Void) -> (() -> Void)? {
  switch answer {
  case let .app(act): { perform(act) }
  case .swallowed: {}
  case .stack, .system, nil: nil
  }
}

private func handler<Act>(for answer: Answer<some Any, Act>?, _ perform: @escaping (Act) -> Void) -> (() -> Void)? {
  switch answer {
  case let .app(act): { perform(act) }
  case .swallowed: {}
  case .passedOn, .system, nil: nil
  }
}

private extension Arrows {
  func move(_ direction: MoveCommandDirection) -> Move? {
    let answer: Answer<SystemMove, Move>? = switch direction {
    case .up: up
    case .down: down
    case .left: left
    case .right: right
    @unknown default: nil
    }
    if case let .app(move) = answer { return move }
    return nil
  }
}
