import AVFoundation

@MainActor
final class PlaybackSession {
  private let session: AVAudioSession
  private let center: NotificationCenter
  private var observer: (any NSObjectProtocol)?
  private var wasPlaying = false

  init(session: AVAudioSession = .sharedInstance(), center: NotificationCenter = .default) {
    self.session = session
    self.center = center
  }

  func activate() throws {
    try session.setCategory(.playback, mode: .moviePlayback)
    try session.setActive(true)
  }

  func resumeAfterInterruption(
    wasPlaying isPlaying: @escaping @MainActor () -> Bool, resume: @escaping @MainActor () -> Void
  ) {
    stop()
    observer = center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) {
      [weak self] note in
      let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
      let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
      MainActor.assumeIsolated {
        guard let self else { return }
        if type == AVAudioSession.InterruptionType.began.rawValue {
          self.wasPlaying = isPlaying()
        } else if Self.shouldResume(type: type, options: options) {
          let shouldPlay = self.wasPlaying
          self.wasPlaying = false
          if shouldPlay { resume() }
        }
      }
    }
  }

  func stop() {
    if let observer { center.removeObserver(observer) }
    observer = nil
  }

  nonisolated static func shouldResume(type: UInt?, options: UInt?) -> Bool {
    guard type == AVAudioSession.InterruptionType.ended.rawValue, let options else { return false }
    return AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
  }
}
