import AdAstraCore
import Foundation

@MainActor
final class MomentsJump {
  static let keepSeconds: Double = 300

  private let context: any PlayerContext
  private var task: Task<Void, Never>?
  private var isClosed = false

  init(context: any PlayerContext) {
    self.context = context
  }

  var isRunning: Bool { task != nil }

  func start(_ moment: Moment) {
    guard task == nil, !isClosed else { return }
    task = Task { [weak self] in
      await self?.run(moment)
      self?.task = nil
    }
  }

  func close() {
    isClosed = true
    task?.cancel()
    task = nil
  }

  private func run(_ moment: Moment) async {
    let player = context.player
    guard let place = Moments.target(of: moment, isLive: context.video.isLive, seekable: player.seekableRange) else {
      return
    }
    context.holdPlaceSaves(true)
    defer { context.holdPlaceSaves(false) }
    let landed: Bool = switch place {
    case let .date(date): await DateSeeker(player: player).jump(to: date)
    case let .position(seconds): await player.seek(to: seconds, tolerance: 0)
    }
    guard landed, !isClosed, !Task.isCancelled, context.player === player else { return }
    context.setPlacePolicy(.after(seconds: Self.keepSeconds))
    player.play()
  }
}
