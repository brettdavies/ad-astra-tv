import Foundation

extension ReelPlayer {
  private enum Jump {
    case landed(any PlayerControlling), failed, cancelled, timedOut(any PlayerControlling, returningTo: Double)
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
      case let .timedOut(stuck, before):
        return giveUp(stuck, returningTo: before)
      case let .landed(current):
        didLand(on: candidate, with: current)
        if playsOnLanding { current.play() }
        playsOnLanding = false
        setHold(false)
        setCover(false)
        return
      case .failed:
        candidate += step
      }
    }
    if step > 0 { await complete(startedFrom: origin) } else { stayPut() }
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
    guard let range = current.seekableRange else { return end(.failed) }
    let before = current.position
    let landed = await limited { await current.seek(to: LiveEdge.target(in: range), tolerance: LiveEdge.tolerance) }
    guard !Task.isCancelled else { return }
    guard let landed else { return giveUp(current, returningTo: before) }
    end(landed ? .reachedLive : .failed)
  }

  private func giveUp(_ stuck: any PlayerControlling, returningTo before: Double) {
    Task { _ = await stuck.seek(to: before, tolerance: 0) }
    end(.failed)
  }

  private func stayPut() {
    baseline = player().position
    setHold(false)
    setCover(false)
  }

  private func jump(to part: ClipPart) async -> Jump {
    for _ in 0 ..< Self.jumpTries {
      let current = player()
      let before = current.position
      let outcome = await limited { await DateSeeker(player: current).jump(to: part.start) }
      if Task.isCancelled { return .cancelled }
      if player() !== current { continue }
      guard let landed = outcome else { return .timedOut(current, returningTo: before) }
      return landed ? .landed(current) : .failed
    }
    return .failed
  }

  private func limited<Value: Sendable>(_ work: @escaping @MainActor () async -> Value) async -> Value? {
    let race = SeekRace<Value>()
    let limit = Self.seekLimitSeconds
    let clock = time
    return await withTaskCancellationHandler {
      await withCheckedContinuation { (continuation: CheckedContinuation<Value?, Never>) in
        race.begin(continuation, limit: limit, time: clock, work: work)
      }
    } onCancel: {
      Task { @MainActor in race.finish(nil) }
    }
  }

  private func pause() async -> Bool {
    do { try await time.sleep(for: Self.fadeSeconds) } catch { return false }
    return !Task.isCancelled
  }
}
