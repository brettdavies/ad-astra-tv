import AdAstraCore

extension MultiviewModel {
  static let togetherPollSeconds: Double = 0.25
  static let togetherWaitSeconds: Double = 30

  /// Waits for both launch files and both players' dates, which Launch Together needs to line the pictures up, and
  /// turns it on once. It gives up after `togetherWaitSeconds`, when the pictures change, when one goes full screen,
  /// or when the viewer pauses one, and then leaves the pictures as they are.
  func turnOnTogetherWhenReady() {
    let pictures = Set(tiles.map(\.id))
    let polls = Int(Self.togetherWaitSeconds / Self.togetherPollSeconds)
    tasks.append(
      Task { [weak self] in
        for _ in 0 ..< polls {
          guard let self, !self.togetherIsSettled(for: pictures) else { return }
          do { try await services.time.sleep(for: Self.togetherPollSeconds) } catch { return }
        }
      }
    )
  }

  private func togetherIsSettled(for pictures: Set<String>) -> Bool {
    guard !isClosed, !together.isOn, !isFullScreen, !hasPausedPicture, Set(tiles.map(\.id)) == pictures else {
      return true
    }
    guard together.controls == .offered, tiles.allSatisfy({ $0.player.currentDate != nil }) else { return false }
    together.turnOn()
    refreshControls()
    return true
  }

  /// A picture paused while the app is in the foreground was paused by the viewer: going to the background pauses all.
  private var hasPausedPicture: Bool {
    !isInBackground && tiles.contains { !$0.player.wantsToPlay }
  }
}
