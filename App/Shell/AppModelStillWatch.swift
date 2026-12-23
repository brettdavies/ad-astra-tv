import AdAstraCore
import Observation

@MainActor
final class StillWatch {
  enum Ending { case firstFrame, other }

  private struct Change: Sendable {
    let player: ObjectIdentifier?
    let covered: Bool
  }

  private let model: PlayerModel
  private let opened: any PlayerControlling
  private let finish: @MainActor (Ending) -> Void
  private var observer: Task<Void, Never>?
  private var events: Task<Void, Never>?
  private var followed: (any PlayerControlling)?

  init(model: PlayerModel, finish: @escaping @MainActor (Ending) -> Void) {
    self.model = model
    opened = model.player
    self.finish = finish
  }

  func start() {
    follow(model.player)
    observer = Task { [weak self, weak model] in
      let changes = Observations {
        Change(player: model.map { ObjectIdentifier($0.player) }, covered: model?.cover != nil)
      }
      for await change in changes {
        guard let self, let model else { return }
        if change.covered { return finish(.other) }
        follow(model.player)
      }
    }
  }

  func cancel() {
    observer?.cancel()
    events?.cancel()
    observer = nil
    events = nil
  }

  /// A player swapped in may have shown its first frame before this subscribes, and events are not replayed, so its
  /// state counts as well.
  private func follow(_ player: any PlayerControlling) {
    guard followed !== player else { return }
    followed = player
    events?.cancel()
    let stream = player.events()
    let isSwappedIn = player !== opened
    if isSwappedIn, player.state == .playing { return finish(.firstFrame) }
    events = Task { [weak self] in
      for await event in stream {
        guard let self, model.player === player else { return }
        switch event {
        case .firstFrame: return finish(.firstFrame)
        case .state(.playing) where isSwappedIn: return finish(.firstFrame)
        case .failed, .ended: return finish(.other)
        default: continue
        }
      }
      // A swap sets the new player before it closes the old one, so a player that ended and is still current has
      // no successor.
      guard let self, model.player === player else { return }
      finish(.other)
    }
  }
}
