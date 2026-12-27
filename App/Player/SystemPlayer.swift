import AVKit
import SwiftUI

struct SystemPlayer: UIViewControllerRepresentable {
  let model: PlayerModel
  let player: StreamPlayer
  let metadata: PlayerMetadata
  let overlay: AnyView?
  let coverShown: Bool
  let hidesBar: Bool

  func makeCoordinator() -> Coordinator { Coordinator(model: model) }

  func makeUIViewController(context: Context) -> AVPlayerViewController {
    let controller = AVPlayerViewController()
    controller.player = player.avPlayer
    controller.delegate = context.coordinator
    controller.allowsPictureInPicturePlayback = false
    player.metadata = metadata
    context.coordinator.install(overlayIn: controller)
    model.attach(controller)
    return controller
  }

  func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
    if controller.player !== player.avPlayer { controller.player = player.avPlayer }
    if player.metadata != metadata { player.metadata = metadata }
    controller.showsPlaybackControls = !coverShown && !hidesBar
    controller.view.isUserInteractionEnabled = !coverShown
    context.coordinator.overlayHost.rootView = overlay ?? AnyView(EmptyView())
  }

  @MainActor
  final class Coordinator: NSObject, @MainActor AVPlayerViewControllerDelegate {
    let overlayHost = UIHostingController(rootView: AnyView(EmptyView()))
    private let model: PlayerModel

    init(model: PlayerModel) {
      self.model = model
    }

    func install(overlayIn controller: AVPlayerViewController) {
      guard let container = controller.contentOverlayView else { return }
      overlayHost.view.backgroundColor = .clear
      overlayHost.view.isUserInteractionEnabled = false
      overlayHost.view.frame = container.bounds
      overlayHost.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      controller.addChild(overlayHost)
      container.addSubview(overlayHost.view)
      overlayHost.didMove(toParent: controller)
    }

    func playerViewController(
      _ playerViewController: AVPlayerViewController,
      willTransitionToVisibilityOfTransportBar visible: Bool,
      with coordinator: any AVPlayerViewControllerAnimationCoordinator
    ) {
      model.transportBar(visible: visible)
      if visible, let panel = playerViewController.presentedViewController { settle(panel) }
    }

    /// Just after the info panel closes, AVKit fades its content for 0.25 s and hides it when the fade ends. A panel
    /// opened again as the fade ends stays empty, so the fade is cut short. It starts after the transition's completion.
    private func settle(_ panel: UIViewController) {
      panel.transitionCoordinator?.animate(alongsideTransition: nil) { _ in
        DispatchQueue.main.async { panel.view.removeAllAnimations() }
      }
    }

    func playerViewController(
      _ playerViewController: AVPlayerViewController,
      timeToSeekAfterUserNavigatedFrom oldTime: CMTime,
      to targetTime: CMTime
    ) -> CMTime {
      model.userMoved(to: targetTime.seconds)
      return targetTime
    }

    func skipToNextItem(for playerViewController: AVPlayerViewController) {
      model.skip(forward: true)
    }

    func skipToPreviousItem(for playerViewController: AVPlayerViewController) {
      model.skip(forward: false)
    }
  }
}

private extension UIView {
  func removeAllAnimations() {
    layer.removeAllAnimations()
    for view in subviews { view.removeAllAnimations() }
  }
}
