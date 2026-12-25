import UIKit

enum PrivacyPolicy {
  static let text: String = {
    guard let url = Bundle.main.url(forResource: "PrivacyPolicy", withExtension: "txt"),
          let text = try? String(contentsOf: url, encoding: .utf8)
    else { return "" }
    return text
  }()
}

enum PolicyText {
  static let lineGap: CGFloat = 14
  static let blockGap: CGFloat = 26

  struct Line: Equatable {
    let text: String
    let startsBlock: Bool
  }

  static func lines(in text: String) -> [Line] {
    text.components(separatedBy: "\n\n").flatMap { block in
      block.split(separator: "\n").enumerated().map { Line(text: String($1), startsBlock: $0 == 0) }
    }
  }

  /// One paragraph per line, with the gap after it that the page puts before the next line.
  static func attributed(_ text: String, size: CGFloat, color: UIColor) -> NSAttributedString {
    let lines = lines(in: text)
    let result = NSMutableAttributedString()
    for (index, line) in lines.enumerated() {
      let style = NSMutableParagraphStyle()
      let isLast = index == lines.count - 1
      style.paragraphSpacing = isLast ? 0 : lineGap + (lines[index + 1].startsBlock ? blockGap : 0)
      let attributes: [NSAttributedString.Key: Any] = [
        .font: UIFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: color, .paragraphStyle: style,
      ]
      result.append(NSAttributedString(string: line.text + (isLast ? "" : "\n"), attributes: attributes))
    }
    return result
  }
}

/// Where the text is, in points, as the page reports it.
struct PolicyScroll: Equatable {
  var offset: CGFloat = 0
  var viewport: CGFloat = 0
  var content: CGFloat = 0

  var isAtEnd: Bool { offset >= max(0, content - viewport) - 1 }
  var probe: String { "\(Int(offset)) \(Int(viewport)) \(Int(content))" }
}

enum PolicyPage {
  static let fraction: CGFloat = 0.8

  /// Where a press of Down or Up takes the text from `offset`: most of a screen, and not past either end.
  static func target(from offset: CGFloat, forward: Bool, viewport: CGFloat, content: CGFloat) -> CGFloat {
    let moved = offset + (forward ? 1 : -1) * viewport * fraction
    return min(max(moved, 0), max(0, content - viewport))
  }
}
