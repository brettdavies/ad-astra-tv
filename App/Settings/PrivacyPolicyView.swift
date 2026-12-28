import SwiftUI
import UIKit

/// A page of text in the marks of `PolicyText`, scrolled with the remote.
struct ScrollingTextPage: View {
  static let width: CGFloat = 1100
  static let narrowWidth: CGFloat = 900
  static let edgeInset: CGFloat = 60
  static let fadeHeight: CGFloat = 140

  let text: String
  let name: String
  let start: CGFloat
  let onRead: (CGFloat) -> Void

  @ScaledMetric(relativeTo: .body) private var size: CGFloat = 29
  @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = TypeScale.title1.size
  @Environment(\.dynamicTypeSize) private var textSize
  @State private var scroll = PolicyScroll()

  private var width: CGFloat { textSize > .large ? Self.narrowWidth : Self.width }

  var body: some View {
    PolicyTextRepresentable(text: text, size: size, titleSize: titleSize, start: start, scroll: $scroll)
      .frame(width: StillRow.margin + width)
      .accessibilityIdentifier("\(name)Text")
      .overlay(alignment: .top) { fade(from: .bottom, to: .top).opacity(min(1, scroll.offset / Self.fadeHeight)) }
      .overlay(alignment: .bottom) { fade(from: .top, to: .bottom).opacity(scroll.isAtEnd ? 0 : 1) }
      .ignoresSafeArea()
      .onChange(of: scroll.offset) { _, new in onRead(new) }
      #if DEBUG
      .overlay(alignment: .topLeading) {
        DebugReadout(identifier: "\(name)Scroll", value: scroll.probe)
      }
      #endif
  }

  private func fade(from start: UnitPoint, to end: UnitPoint) -> some View {
    LinearGradient(colors: [Palette.nearBlack.opacity(0), Palette.nearBlack], startPoint: start, endPoint: end)
      .frame(height: Self.fadeHeight)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}

private struct PolicyTextRepresentable: UIViewRepresentable {
  let text: String
  let size: CGFloat
  let titleSize: CGFloat
  let start: CGFloat
  @Binding var scroll: PolicyScroll

  func makeUIView(context: Context) -> PolicyTextView {
    let view = PolicyTextView(start: start)
    view.onScroll = { scroll in DispatchQueue.main.async { self.scroll = scroll } }
    return view
  }

  func updateUIView(_ view: PolicyTextView, context: Context) {
    view.show(text, size: size, titleSize: titleSize)
  }
}

/// One focus item that holds the whole text: a swipe on the remote scrolls it, and Down or Up moves it by a page.
final class PolicyTextView: UITextView, UITextViewDelegate {
  var onScroll: ((PolicyScroll) -> Void)?

  private var start: CGFloat?
  private var shown: (text: String, size: CGFloat)?
  private var pageTarget: CGFloat?
  private var held: Task<Void, Never>?
  private var reported: PolicyScroll?

  override var contentOffset: CGPoint { didSet { report() } }
  override var contentSize: CGSize { didSet { report() } }

  init(start: CGFloat) {
    self.start = start
    // All the text is laid out at once, so `contentSize` is the real height from the start. With the default layout it
    // grows as the text scrolls into view, and a page step clamps to an end that is not there yet.
    let manager = NSLayoutManager()
    manager.allowsNonContiguousLayout = false
    let container = NSTextContainer()
    let storage = NSTextStorage()
    storage.addLayoutManager(manager)
    manager.addTextContainer(container)
    super.init(frame: .zero, textContainer: container)
    delegate = self
    backgroundColor = .clear
    isSelectable = true
    // Left off, the view is skipped by the focus engine.
    isUserInteractionEnabled = true
    contentInsetAdjustmentBehavior = .never
    textContainerInset = UIEdgeInsets(
      top: ScrollingTextPage.edgeInset, left: StillRow.margin, bottom: ScrollingTextPage.edgeInset, right: 0
    )
    textContainer.lineFragmentPadding = 0
    panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]
    for forward in [true, false] {
      addGestureRecognizer(ArrowRecognizer(forward: forward, target: self, action: #selector(arrowChanged(_:))))
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  func show(_ text: String, size: CGFloat, titleSize: CGFloat) {
    guard shown?.text != text || shown?.size != size else { return }
    shown = (text, size)
    attributedText = PolicyText.attributed(
      text, size: size, titleSize: titleSize, color: UIColor(Palette.coolWhite)
    )
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard let start, bounds.height > 0, contentSize.height > bounds.height else { return }
    self.start = nil
    contentOffset.y = min(start, contentSize.height - bounds.height)
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window == nil { stopHolding() }
  }

  func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
    pageTarget = nil
  }

  func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
    pageTarget = nil
  }

  @objc private func arrowChanged(_ recognizer: ArrowRecognizer) {
    switch recognizer.state {
    case .began:
      page(forward: recognizer.forward)
      hold(forward: recognizer.forward)
    case .ended, .cancelled, .failed:
      stopHolding()
    default:
      break
    }
  }

  private func page(forward: Bool) {
    let from = pageTarget ?? contentOffset.y
    let target = PolicyPage.target(from: from, forward: forward, viewport: bounds.height, content: contentSize.height)
    guard target != from else { return }
    let animated = !AssistiveState.shared.reduceMotion
    pageTarget = animated ? target : nil
    setContentOffset(CGPoint(x: 0, y: target), animated: animated)
  }

  private func hold(forward: Bool) {
    held?.cancel()
    held = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(450))
      while !Task.isCancelled {
        self?.page(forward: forward)
        try? await Task.sleep(for: .milliseconds(300))
      }
    }
  }

  private func stopHolding() {
    held?.cancel()
    held = nil
  }

  private func report() {
    let now = PolicyScroll(offset: contentOffset.y, viewport: bounds.height, content: contentSize.height)
    guard now != reported else { return }
    reported = now
    onScroll?(now)
  }
}

/// A press of Down or Up on the ring, seen from its start to its release.
private final class ArrowRecognizer: UILongPressGestureRecognizer {
  let forward: Bool

  init(forward: Bool, target: Any?, action: Selector?) {
    self.forward = forward
    super.init(target: target, action: action)
    minimumPressDuration = 0
    allowedTouchTypes = []
    allowedPressTypes = [NSNumber(value: (forward ? UIPress.PressType.downArrow : .upArrow).rawValue)]
  }
}
