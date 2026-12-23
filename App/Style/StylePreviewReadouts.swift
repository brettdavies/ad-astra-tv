#if DEBUG
import SwiftUI

struct FrameKey: PreferenceKey {
  static let defaultValue: [String: CGRect] = [:]

  static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
    value.merge(nextValue()) { _, new in new }
  }
}

extension View {
  func reportFrame(_ id: String) -> some View {
    background {
      GeometryReader { proxy in
        Color.clear.preference(
          key: FrameKey.self,
          value: [id: proxy.frame(in: .named(StylePreview.space))]
        )
      }
    }
  }
}

struct FrameReadouts: View {
  let frames: [String: CGRect]

  var body: some View {
    VStack(spacing: 0) {
      ForEach(frames.keys.sorted(), id: \.self) { id in
        Color.clear
          .frame(width: 1, height: 1)
          .accessibilityElement()
          .accessibilityIdentifier("frame.\(id)")
          .accessibilityValue(value(of: frames[id] ?? .zero))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private func value(of frame: CGRect) -> String {
    String(format: "%.1f,%.1f,%.1f,%.1f", frame.minX, frame.minY, frame.width, frame.height)
  }
}
#endif
