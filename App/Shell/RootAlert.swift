import AdAstraCore
import SwiftUI
import UIKit

/// The app's alert. A SwiftUI alert keeps the words and buttons it opened with, and what is live can change under it.
struct RootAlert: ViewModifier {
  let model: AppModel

  func body(content: Content) -> some View {
    content.onChange(of: words, initial: true) { show() }
  }

  private var words: [String?] {
    let alert = model.alert
    return [alert?.title, alert.flatMap { model.message(of: $0) }, alert.flatMap { model.next(after: $0)?.title }]
  }

  private func show() {
    let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    guard let window, var top = window.rootViewController else { return }
    while let presented = top.presentedViewController, !(presented is UIAlertController) { top = presented }
    let shown = top.presentedViewController
    if let shown, shown.isBeingPresented || shown.isBeingDismissed, let coordinator = shown.transitionCoordinator {
      // UIKit refuses to present another until this one has settled. The task lets a pressed button act first.
      coordinator.animate(alongsideTransition: nil) { _ in Task { show() } }
      return
    }
    let words = words
    guard let title = words[0] else {
      shown?.dismiss(animated: true)
      return
    }
    let alert = UIAlertController(title: title, message: words[1], preferredStyle: .alert)
    if let next = words[2] { alert.addAction(UIAlertAction(title: next, style: .default) { _ in goOn() }) }
    let ok = UIAlertAction(title: "OK", style: .cancel) { _ in model.dismissAlert() }
    alert.addAction(ok)
    guard let shown else { return top.present(alert, animated: true) }
    let focused = UIFocusSystem.focusSystem(for: window)?.focusedItem as? UIView
    if focused?.accessibilityLabel == ok.title { alert.preferredAction = ok }
    // The screen without an alert would flash between the two.
    let cover = window.snapshotView(afterScreenUpdates: false)
    if let cover { window.addSubview(cover) }
    shown.dismiss(animated: false)
    top.present(alert, animated: false) { cover?.removeFromSuperview() }
    // A refused alert never calls back.
    if alert.presentingViewController == nil { cover?.removeFromSuperview() }
  }

  private func goOn() {
    let next = model.alert.flatMap { model.next(after: $0) }
    model.dismissAlert()
    if let next { model.handle(next.request) }
  }
}
