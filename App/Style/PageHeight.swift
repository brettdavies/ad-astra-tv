import SwiftUI

/// Offers its content the least height, so that the description takes what the other parts leave of it, and stands the
/// content on the bottom. A frame with an ideal height would hide from the scroll view that the content is taller.
struct PageHeight: Layout {
  let least: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: least)) ?? .zero
    return CGSize(width: size.width, height: max(least, size.height))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let offer = ProposedViewSize(width: bounds.width, height: least)
    for view in subviews { view.place(at: CGPoint(x: bounds.minX, y: bounds.maxY), anchor: .bottomLeading, proposal: offer) }
  }
}
