import SwiftUI

struct GalleryHero: View {
  static let width: CGFloat = 1400

  let title: String
  let facts: [String]
  let isLive: Bool
  let guestLine: String?

  private let assistive = AssistiveState.shared

  var body: some View {
    ViewThatFits(in: .vertical) {
      content(titleLines: 3, guestLine: guestLine)
      content(titleLines: 3, guestLine: nil)
      content(titleLines: 2, guestLine: nil)
    }
  }

  private func content(titleLines: Int, guestLine: String?) -> some View {
    let supporting = Palette.text(.supporting, increaseContrast: assistive.increaseContrast)
    return VStack(alignment: .leading, spacing: 16) {
      Text(title)
        .typeStyle(.display)
        .foregroundStyle(Palette.text(.primary, increaseContrast: assistive.increaseContrast))
        .lineLimit(titleLines)
        .truncationMode(.tail)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
      HStack(spacing: 36) {
        if isLive { LiveBadge() }
        ForEach(facts, id: \.self) { Text($0) }
      }
      .typeStyle(.callout)
      .foregroundStyle(supporting)
      .lineLimit(1)
      if let guestLine {
        Text(guestLine)
          .typeStyle(.callout)
          .foregroundStyle(supporting)
          .lineLimit(2)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(maxWidth: Self.width, alignment: .leading)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("galleryHero")
  }
}
