import SwiftUI
import UIKit

enum PrivacyPolicy {
  static let text: String = {
    guard let url = Bundle.main.url(forResource: "PrivacyPolicy", withExtension: "txt"),
          let text = try? String(contentsOf: url, encoding: .utf8)
    else { return "" }
    return text
  }()
}

struct PrivacyPolicyView: View {
  static let width: CGFloat = 1100
  static let edgeInset: CGFloat = 60

  let text: String
  @ScaledMetric(relativeTo: .body) private var size: CGFloat = 29
  #if DEBUG
  @State private var edge = PolicyEdge.start
  #endif

  var body: some View {
    PolicyText(text: text, size: size, onScroll: noteScroll)
      .frame(width: Self.width)
      .frame(maxHeight: .infinity)
      .padding(.leading, StillRow.margin)
      .ignoresSafeArea()
      #if DEBUG
      .overlay(alignment: .topLeading) {
        Color.clear
          .frame(width: 1, height: 1)
          .accessibilityElement()
          .accessibilityIdentifier("privacyPolicyScroll")
          .accessibilityValue(edge.rawValue)
      }
      #endif
  }

  private func noteScroll(_ position: PolicyEdge) {
    #if DEBUG
    if position != edge { edge = position }
    #endif
  }
}

enum PolicyEdge: String {
  case start, middle, end

  @MainActor
  init(of scrollView: UIScrollView) {
    let top = -scrollView.adjustedContentInset.top
    let bottom = scrollView.contentSize.height + scrollView.adjustedContentInset.bottom - scrollView.bounds.height
    if scrollView.contentOffset.y <= top + 1 {
      self = .start
    } else if scrollView.contentOffset.y >= bottom - 1 {
      self = .end
    } else {
      self = .middle
    }
  }
}

private struct PolicyText: UIViewRepresentable {
  let text: String
  let size: CGFloat
  let onScroll: (PolicyEdge) -> Void

  func makeCoordinator() -> Scroller { Scroller() }

  func makeUIView(context: Context) -> UITextView {
    let view = UITextView()
    view.delegate = context.coordinator
    view.isSelectable = true
    view.backgroundColor = .clear
    view.textColor = UIColor(Palette.coolWhite)
    view.textContainerInset = .zero
    view.textContainer.lineFragmentPadding = 0
    view.contentInset = UIEdgeInsets(top: PrivacyPolicyView.edgeInset, left: 0, bottom: PrivacyPolicyView.edgeInset, right: 0)
    view.panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]
    view.accessibilityIdentifier = "privacyPolicyText"
    view.accessibilityLabel = SettingsText.policy
    view.font = Self.font(size)
    view.text = text
    return view
  }

  func updateUIView(_ view: UITextView, context: Context) {
    context.coordinator.onScroll = onScroll
    let font = Self.font(size)
    if view.font != font { view.font = font }
  }

  private static func font(_ size: CGFloat) -> UIFont {
    UIFont.systemFont(ofSize: size, weight: .medium)
  }
}

@MainActor
final class Scroller: NSObject, UITextViewDelegate {
  var onScroll: (PolicyEdge) -> Void = { _ in }

  func scrollViewDidScroll(_ scrollView: UIScrollView) {
    onScroll(PolicyEdge(of: scrollView))
  }
}
