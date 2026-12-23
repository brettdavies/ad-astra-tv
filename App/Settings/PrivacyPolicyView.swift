import SwiftUI

enum PrivacyPolicy {
  static let text: String = {
    guard let url = Bundle.main.url(forResource: "PrivacyPolicy", withExtension: "txt"),
          let text = try? String(contentsOf: url, encoding: .utf8)
    else { return "" }
    return text
  }()

  struct Line: Identifiable {
    let id: Int
    let text: String
    let startsBlock: Bool
  }

  static let lines: [Line] = {
    var result: [Line] = []
    for block in text.components(separatedBy: "\n\n") {
      for (offset, line) in block.split(separator: "\n").enumerated() {
        result.append(Line(id: result.count, text: String(line), startsBlock: offset == 0))
      }
    }
    return result
  }()
}

struct PrivacyPolicyView: View {
  static let width: CGFloat = 1100
  static let narrowWidth: CGFloat = 900
  static let edgeInset: CGFloat = 60

  @ScaledMetric(relativeTo: .body) private var size: CGFloat = 29
  @Environment(\.dynamicTypeSize) private var textSize
  @FocusState private var focus: Int?
  #if DEBUG
  @State private var edge = PolicyEdge.start
  #endif

  private var width: CGFloat { textSize > .large ? Self.narrowWidth : Self.width }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        ForEach(PrivacyPolicy.lines) { line in
          Text(line.text)
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(Palette.coolWhite)
            .frame(width: width, alignment: .leading)
            .padding(.top, line.startsBlock && line.id > 0 ? 26 : 0)
            .focusable()
            .focusEffectDisabled()
            .focused($focus, equals: line.id)
            .accessibilityIdentifier("privacyPolicyParagraph")
        }
      }
      .padding(.leading, StillRow.margin)
      .padding(.vertical, Self.edgeInset)
    }
    .frame(width: StillRow.margin + width)
    .defaultFocus($focus, 0)
    .onAppear { focus = 0 }
    .ignoresSafeArea()
    #if DEBUG
    .onScrollGeometryChange(for: PolicyEdge.self, of: { PolicyEdge($0) }, action: { _, new in edge = new })
    .overlay(alignment: .topLeading) {
      Color.clear
        .frame(width: 1, height: 1)
        .accessibilityElement()
        .accessibilityIdentifier("privacyPolicyScroll")
        .accessibilityValue(edge.rawValue)
    }
    #endif
    .accessibilityElement(children: .contain)
    .accessibilityLabel(SettingsText.policy)
    .accessibilityIdentifier("privacyPolicyText")
  }
}

enum PolicyEdge: String {
  case start, middle, end

  init(_ geometry: ScrollGeometry) {
    let top = -geometry.contentInsets.top
    let bottom = geometry.contentSize.height + geometry.contentInsets.bottom - geometry.containerSize.height
    if geometry.contentOffset.y <= top + 1 {
      self = .start
    } else if geometry.contentOffset.y >= bottom - 1 {
      self = .end
    } else {
      self = .middle
    }
  }
}
