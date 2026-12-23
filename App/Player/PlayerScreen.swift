import AVKit
import Observation
import SwiftUI

@MainActor @Observable
final class ControlsState {
  var transportBarVisible = false
  private(set) var leaveRequests = 0

  var playerHandlesBack: Bool { transportBarVisible }

  func requestLeave() {
    leaveRequests += 1
  }
}

struct PlayerScreen: View {
  static let sampleURL = URL(
    string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8"
  )!

  @State private var player = PlayerScreen.makePlayer()
  @State private var controls = ControlsState()

  var body: some View {
    SystemPlayer(player: player, controls: controls)
      .ignoresSafeArea()
      .onExitCommand(perform: controls.playerHandlesBack ? nil : { controls.requestLeave() })
      .onAppear { player.play() }
      #if DEBUG
      .overlay(alignment: .topLeading) { PositionReadout(player: player) }
      .overlay(alignment: .topTrailing) { ControlsReadout(controls: controls) }
      #endif
  }

  private static func makePlayer() -> AVPlayer {
    let item = AVPlayerItem(url: sampleURL)
    item.externalMetadata = [
      metadata(.commonIdentifierTitle, "Sample video"),
      metadata(.commonIdentifierDescription, "A short sample stream."),
    ]
    return AVPlayer(playerItem: item)
  }

  private static func metadata(_ identifier: AVMetadataIdentifier, _ value: String) -> AVMetadataItem {
    let item = AVMutableMetadataItem()
    item.identifier = identifier
    item.value = value as NSString
    item.extendedLanguageTag = "und"
    return item
  }
}

private struct SystemPlayer: UIViewControllerRepresentable {
  let player: AVPlayer
  let controls: ControlsState

  func makeCoordinator() -> Coordinator { Coordinator(controls: controls) }

  func makeUIViewController(context: Context) -> AVPlayerViewController {
    let controller = AVPlayerViewController()
    controller.player = player
    controller.delegate = context.coordinator
    return controller
  }

  func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}

  @MainActor
  final class Coordinator: NSObject, @MainActor AVPlayerViewControllerDelegate {
    private let controls: ControlsState

    init(controls: ControlsState) {
      self.controls = controls
    }

    func playerViewController(
      _ playerViewController: AVPlayerViewController,
      willTransitionToVisibilityOfTransportBar visible: Bool,
      with coordinator: any AVPlayerViewControllerAnimationCoordinator
    ) {
      controls.transportBarVisible = visible
    }
  }
}

#if DEBUG
private struct ControlsReadout: View {
  let controls: ControlsState

  var body: some View {
    Color.clear
      .frame(width: 1, height: 1)
      .accessibilityElement()
      .accessibilityIdentifier("controlsState")
      .accessibilityValue("leaves=\(controls.leaveRequests) bar=\(controls.transportBarVisible ? 1 : 0)")
  }
}
#endif
