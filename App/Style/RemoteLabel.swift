import AdAstraCore
import SwiftUI

enum RemoteLabel {
  case fullScreen, controls, replace, done, cancel, multiview, moments

  var symbol: String {
    switch self {
    case .fullScreen, .replace: "circle.inset.filled"
    case .controls, .moments: "chevron.down"
    case .done, .cancel, .multiview: "chevron.left.circle"
    }
  }

  var words: String {
    switch self {
    case .fullScreen: ControlRules.fullScreenHint
    case .controls: ControlRules.controlsHint
    case .replace: ControlRules.replaceHint
    case .done: ControlRules.doneHint
    case .cancel: ControlRules.cancelHint
    case .multiview: ControlRules.multiviewHint
    case .moments: MomentsTab.title
    }
  }

  var scale: Image.Scale {
    switch self {
    case .controls, .moments: .small
    default: .medium
    }
  }
}

/// Names a remote button and what it does. Drawn only; VoiceOver gets the same words as hints.
struct RemoteLabelView: View {
  let label: RemoteLabel
  private let assistive = AssistiveState.shared

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: label.symbol).imageScale(label.scale)
      Text(label.words).typeStyle(.caption).lineLimit(1)
    }
    .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
    .fixedSize()
    .accessibilityHidden(true)
  }
}

struct RemoteLabelCapsule: View {
  let label: RemoteLabel
  @ScaledMetric(relativeTo: .body) private var height = 52

  var body: some View {
    RemoteLabelView(label: label)
      .padding(.horizontal, 28)
      .frame(height: height)
      .glassSurface(in: Capsule())
  }
}
