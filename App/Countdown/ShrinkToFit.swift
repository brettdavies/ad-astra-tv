import SwiftUI

/// Draws its content smaller when it is offered less height than the content needs, down to `least` of its size.
struct ShrinkToFit<Content: View>: View {
  let least: CGFloat
  @ViewBuilder let content: Content

  private let room = "shrinkToFit"

  var body: some View {
    // Even a scale of 1 moves glyphs by part of a pixel, so content that fits is drawn without one.
    ViewThatFits(in: .vertical) {
      content
      Room(least: min(least, 1)) {
        content.visualEffect { [room] content, geometry in
          let height = geometry.bounds(of: .named(room))?.height ?? geometry.size.height
          return content.scaleEffect(height / geometry.size.height, anchor: .topLeading)
        }
      }
      .coordinateSpace(.named(room))
    }
  }
}

private struct Room: Layout {
  let least: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
    return CGSize(width: size.width, height: min(size.height, max(proposal.height ?? size.height, size.height * least)))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for view in subviews { view.place(at: bounds.origin, proposal: ProposedViewSize(width: proposal.width, height: nil)) }
  }
}
