import Foundation

extension ReelPlayer {
  private enum Jump {
    case landed(any PlayerControlling), failed, cancelled
  }

  func travel(from origin: Int?, step: Int) {
    task = Task { [weak self] in
      await self?.run(from: origin, step: step)
      self?.task = nil
    }
  }

  private func run(from origin: Int?, step: Int) async {
    setCover(true)
    guard await pause() else { return }
    if origin != nil, movedDuringFade() { return end(.movedAway) }
    setHold(true)
    var candidate = (origin ?? -1) + step
    while reel.parts.indices.contains(candidate) {
      switch await jump(to: reel.parts[candidate]) {
      case .cancelled:
        return
      case let .landed(current):
        didLand(on: candidate, with: current)
        setHold(false)
        setCover(false)
        _ = await pause()
        return
      case .failed:
        candidate += step
      }
    }
    if step > 0 { await complete(startedFrom: origin) } else { await stayPut() }
  }

  private func movedDuringFade() -> Bool {
    let current = player()
    guard let baseline, current === watched else { return false }
    return hasMoved(from: baseline, to: current.position)
  }

  private func complete(startedFrom origin: Int?) async {
    guard origin != nil else { return end(.failed) }
    guard isLive else { return end(.finished) }
    let current = player()
    let landed: Bool = if let range = current.seekableRange {
      await current.seek(to: LiveEdge.target(in: range), tolerance: LiveEdge.tolerance)
    } else {
      false
    }
    guard !Task.isCancelled else { return }
    end(landed ? .reachedLive : .failed)
  }

  private func stayPut() async {
    baseline = player().position
    setHold(false)
    setCover(false)
    _ = await pause()
  }

  private func jump(to part: ClipPart) async -> Jump {
    for _ in 0 ..< Self.jumpTries {
      let current = player()
      let landed = await DateSeeker(player: current).jump(to: part.start)
      if Task.isCancelled { return .cancelled }
      if player() !== current { continue }
      return landed ? .landed(current) : .failed
    }
    return .failed
  }

  private func pause() async -> Bool {
    do { try await time.sleep(for: Self.fadeSeconds) } catch { return false }
    return !Task.isCancelled
  }
}
