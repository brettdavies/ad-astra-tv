import SwiftUI

/// The line that belongs to the picture on screen. The other pictures' lines keep their place while it shows, so that a
/// change of picture moves nothing on the page.
struct CountdownLine: View {
  let lines: [(id: String, line: String)]
  let shownID: String?

  private var shown: String? { lines.first { $0.id == shownID }?.line }

  var body: some View {
    ZStack(alignment: .topLeading) {
      ForEach(lines, id: \.id) { id, line in
        Text(line).opacity(id == shownID ? 1 : 0)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(shown ?? "")
    .accessibilityHidden(shown == nil)
  }
}
