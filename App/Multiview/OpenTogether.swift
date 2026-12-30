import AdAstraCore

extension MultiviewModel {
  static let togetherPollSeconds: Double = 0.25
  static let togetherWaitSeconds: Double = 30
  static let togetherLeaveOutSeconds: Double = 10

  /// Waits for the launch files and the players' dates, which a mode needs to line the pictures up, and turns it on
  /// once. A picture whose file, once read, has no landing of the mode's kind with a signed-off time never takes part,
  /// as one whose file is missing. A start that holds its pictures turns on after `togetherLeaveOutSeconds` with the pictures that are
  /// ready, from two. The wait gives up after `togetherWaitSeconds`, when the pictures change, when one goes full
  /// screen, or, for pictures already playing without `resumes`, when the viewer pauses one. A held start plays its
  /// pictures then; a start that plays already leaves them as they are. When only one held picture can still play, it starts by itself at
  /// the mode's place. Nothing starts while the app is in the background.
  /// `resumes` joins pictures already playing where the first one is, playing or paused as it is.
  func turnOnTogetherWhenReady(mode: TogetherMode = .launch, resumes: Bool = false) {
    let pictures = Set(tiles.map(\.id))
    let polls = Int(Self.togetherWaitSeconds / Self.togetherPollSeconds)
    let leaveOutFrom = Int(Self.togetherLeaveOutSeconds / Self.togetherPollSeconds)
    isLiningUp = true
    tasks.append(
      Task { [weak self] in
        defer { self?.isLiningUp = false }
        for poll in 0 ..< polls {
          guard let self, !self.togetherIsSettled(for: pictures, mode: mode, mayLeaveOut: poll >= leaveOutFrom, resumes: resumes)
          else { return }
          // What can't line up plays at the release, so it buffers until then.
          if poll >= leaveOutFrom, !isInBackground {
            for tile in tiles { tile.loadIfAwaited() }
          }
          do { try await services.time.sleep(for: Self.togetherPollSeconds) } catch { return }
        }
        self?.releaseHold()
      }
    )
  }

  func releaseHold(placed: String? = nil) {
    guard holdsStart, !isClosed else { return }
    holdsStart = false
    for tile in tiles { tile.releaseHold(startsOver: tile.id == placed) }
    guard !together.viewerWantsPlay else { return }
    together.viewerWantsPlay = true
    guard let heard = soundID.flatMap(tile) else { return }
    heard.togglePlayPause()
    heard.liftHeldStill()
  }

  private func startAlone(_ tile: TileModel, mode: TogetherMode) {
    let placing = Task { [weak self] in
      let isPlaced = await self?.together.placeAlone(tile, mode: mode) == true
      await self?.release(tile, isPlaced: isPlaced)
    }
    let limit = Task { [weak self] in
      do { try await self?.services.time.sleep(for: LaunchTogether.holdSeconds) } catch { return }
      placing.cancel()
      await self?.release(tile, isPlaced: false)
    }
    tasks += [placing, limit]
  }

  private func release(_ tile: TileModel, isPlaced: Bool) async {
    while isInBackground, !isUnderPlayer {
      do { try await services.time.sleep(for: Self.togetherPollSeconds) } catch { return }
    }
    guard holdsStart else { return }
    if isPlaced { tile.setTogether(false) }
    releaseHold(placed: isPlaced ? tile.id : nil)
  }

  private func togetherIsSettled(for pictures: Set<String>, mode: TogetherMode, mayLeaveOut: Bool, resumes: Bool) -> Bool {
    if isClosed || together.isOn { return true }
    if isInBackground, !isUnderPlayer { return false }
    guard !isFullScreen, !(hasPausedPicture && !holdsStart && !resumes), Set(tiles.map(\.id)) == pictures else {
      releaseHold()
      return true
    }
    let waiting = holdsStart ? tiles.filter { !$0.playback.isOver } : tiles
    let ready = waiting.filter {
      // A start loads each video again, dated from the launch file, so it waits for no date of the video's own.
      TogetherRules.takesPart($0.video, file: together.file(of: $0.video), mode: mode)
        && (holdsStart || $0.player.currentDate != nil)
    }
    if holdsStart, waiting.count < TogetherChoices.minimum {
      guard !waiting.isEmpty, !mayLeaveOut || !ready.isEmpty else {
        releaseHold()
        return true
      }
      if let left = ready.first { startAlone(left, mode: mode) }
      return !ready.isEmpty
    }
    let isEveryone = ready.count == waiting.count
    guard ready.count >= TogetherChoices.minimum, isEveryone || (holdsStart && mayLeaveOut) else { return false }
    together.turnOn(mode, leavingOut: Set(pictures).subtracting(ready.map(\.id)), resuming: resumes)
    refreshControls()
    // The row empties until the launch files are read, which can take the focused card away.
    if controls.isOpen, focus?.isInControls == true, !stillThere(focus) { requestFocus(firstControlFocus()) }
    return true
  }

  /// A picture paused while the app is in the foreground was paused by the viewer: going to the background pauses all.
  private var hasPausedPicture: Bool {
    !isInBackground && tiles.contains { !$0.player.wantsToPlay }
  }
}
