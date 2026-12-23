import AVFoundation
import SwiftUI
import UIKit

struct TilePicture: UIViewRepresentable {
  let tile: TileModel
  let isAttached: Bool
  let swaps: Int

  func makeUIView(context: Context) -> TilePictureView {
    let view = TilePictureView()
    view.onReady = { [weak tile] ready in tile?.pictureChanged(ready) }
    return view
  }

  func updateUIView(_ view: TilePictureView, context: Context) {
    view.bind(isAttached ? (tile.player as? StreamPlayer)?.avPlayer : nil, id: tile.id)
  }

  static func dismantleUIView(_ view: TilePictureView, coordinator: ()) {
    view.bind(nil, id: "dismantled")
  }
}

final class TilePictureView: UIView {
  var onReady: (@MainActor (Bool) -> Void)?
  private var observation: NSKeyValueObservation?

  override static var layerClass: AnyClass { AVPlayerLayer.self }

  private var pictureLayer: AVPlayerLayer? { layer as? AVPlayerLayer }

  func bind(_ player: AVPlayer?, id: String) {
    guard let pictureLayer, pictureLayer.player !== player else { return }
    pictureLayer.videoGravity = .resizeAspect
    pictureLayer.player = player
    DebugLog.write("tile layer \(id) player \(player == nil ? "nil" : "set")")
    observation = pictureLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
      let ready = layer.isReadyForDisplay
      Task { @MainActor in self?.onReady?(ready) }
    }
  }
}
