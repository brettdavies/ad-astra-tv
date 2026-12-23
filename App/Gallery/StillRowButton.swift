import SwiftUI

struct StillRowButton: View {
  let item: StillRowItem
  let width: CGFloat
  var showsKind = true
  var titleLines = 2
  var isDimmed = false
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      StillCard(
        title: item.video.title, kind: showsKind ? item.caption : "", pictureURL: item.pictureURL,
        isLive: item.isLive, progress: item.progress, width: width, titleLines: titleLines, isDimmed: isDimmed
      )
    }
    .buttonStyle(StillRowButtonStyle(stillWidth: width))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(item.label)
    .accessibilityIdentifier(item.id)
    .accessibilityAddTraits(.isButton)
    .disabled(isDimmed)
    .accessibilityHidden(isDimmed)
  }
}
