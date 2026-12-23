import AVFoundation

@MainActor
final class PlaybackSession {
  private let session: AVAudioSession
  private let center: NotificationCenter
  private var observer: (any NSObjectProtocol)?

  init(session: AVAudioSession = .sharedInstance(), center: NotificationCenter = .default) {
    self.session = session
    self.center = center
  }

  func activate() throws {
    try session.setCategory(.playback, mode: .moviePlayback)
    try session.setActive(true)
  }

  func resumeAfterInterruption(_ resume: @escaping @MainActor () -> Void) {
    stop()
    observer = center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { note in
      let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
      let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
      guard Self.shouldResume(type: type, options: options) else { return }
      MainActor.assumeIsolated { resume() }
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
