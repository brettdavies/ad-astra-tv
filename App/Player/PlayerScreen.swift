import AVKit
import SwiftUI

struct PlayerScreen: View {
  static let sampleURL = URL(
    string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8"
  )!

  @State private var player = AVPlayer(url: PlayerScreen.sampleURL)

  var body: some View {
    SystemPlayer(player: player)
      .ignoresSafeArea()
      .onAppear { player.play() }
      #if DEBUG
      .overlay(alignment: .topLeading) { PositionReadout(player: player) }
      #endif
  }
}

private struct SystemPlayer: UIViewControllerRepresentable {
  let player: AVPlayer

  func makeUIViewController(context: Context) -> AVPlayerViewController {
    let controller = AVPlayerViewController()
    controller.player = player
    return controller
  }

  func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}
}
