import SwiftUI

struct FittedTitle<Fixed: View>: View {
  private let title: String
  private let limit: CGFloat
  private let scale: TypeScale
  private let fixed: Fixed

  init(
    _ title: String,
    limit: CGFloat,
    scale: TypeScale = .body,
    @ViewBuilder fixed: () -> Fixed
  ) {
    self.title = title
    self.limit = limit
    self.scale = scale
    self.fixed = fixed()
  }

  var body: some View {
    WidthCap(limit: limit) {
      HStack(spacing: 14) {
        Text(title)
          .typeStyle(scale)
          .lineLimit(1)
          .truncationMode(.tail)
        fixed
          .fixedSize()
          .layoutPriority(1)
      }
    }
  }
}

private struct WidthCap: Layout {
  let limit: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    guard let child = subviews.first else { return .zero }
    let width = min(proposal.width ?? limit, limit)
    return child.sizeThatFits(ProposedViewSize(width: width, height: proposal.height))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    subviews.first?.place(
      at: bounds.origin,
      anchor: .topLeading,
      proposal: ProposedViewSize(width: bounds.width, height: bounds.height)
    )
  }
}
