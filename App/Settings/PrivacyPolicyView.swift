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

  var body: some View {
    PolicyText(text: text, size: size)
      .frame(width: Self.width)
      .frame(maxHeight: .infinity)
      .padding(.leading, StillRow.margin)
      .ignoresSafeArea()
  }
}

private struct PolicyText: UIViewRepresentable {
  let text: String
  let size: CGFloat

  func makeUIView(context: Context) -> UITextView {
    let view = UITextView()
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
    let font = Self.font(size)
    if view.font != font { view.font = font }
  }

  private static func font(_ size: CGFloat) -> UIFont {
    UIFont.systemFont(ofSize: size, weight: .medium)
  }
}
