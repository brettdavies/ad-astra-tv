import Observation
import SwiftUI
import UIKit

@MainActor
@Observable
final class AssistiveState {
  static let shared = AssistiveState()

  private(set) var voiceOver = false
  private(set) var switchControl = false
  private(set) var textSize = DynamicTypeSize.large
  private(set) var increaseContrast = false
  private(set) var reduceTransparency = false
  private(set) var reduceMotion = false
  private(set) var holdsTimers = false

  private let overrides = Overrides.fromLaunch()

  private init() {
    refresh()
    let changes: [Notification.Name] = [
      UIAccessibility.voiceOverStatusDidChangeNotification,
      UIAccessibility.switchControlStatusDidChangeNotification,
      UIAccessibility.darkerSystemColorsStatusDidChangeNotification,
      UIAccessibility.reduceTransparencyStatusDidChangeNotification,
      UIAccessibility.reduceMotionStatusDidChangeNotification,
      UIContentSizeCategory.didChangeNotification,
    ]
    for name in changes {
      NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.refresh() }
      }
    }
  }

  private func refresh() {
    voiceOver = overrides.voiceOver ?? UIAccessibility.isVoiceOverRunning
    switchControl = UIAccessibility.isSwitchControlRunning
    textSize =
      overrides.textSize
      ?? DynamicTypeSize(UIApplication.shared.preferredContentSizeCategory)
      ?? .large
    increaseContrast = overrides.contrast ?? UIAccessibility.isDarkerSystemColorsEnabled
    reduceTransparency = overrides.solid ?? UIAccessibility.isReduceTransparencyEnabled
    reduceMotion = overrides.reduceMotion ?? UIAccessibility.isReduceMotionEnabled
    if voiceOver || switchControl { holdsTimers = true }
  }
}

private struct Overrides {
  var voiceOver: Bool?
  var textSize: DynamicTypeSize?
  var contrast: Bool?
  var solid: Bool?
  var reduceMotion: Bool?

  static func fromLaunch() -> Overrides {
    #if DEBUG
    let defaults = UserDefaults.standard
    let textSizes: [String: DynamicTypeSize] = ["larger": .xxxLarge, "largest": .accessibility5]
    func flag(_ key: String) -> Bool? {
      defaults.string(forKey: key).map { ["YES", "TRUE", "1"].contains($0.uppercased()) }
    }
    return Overrides(
      voiceOver: flag("AATVoiceOver"),
      textSize: defaults.string(forKey: "AATTextSize").flatMap { textSizes[$0] },
      contrast: flag("AATContrast"),
      solid: flag("AATSolid"),
      reduceMotion: flag("AATReduceMotion")
    )
    #else
    return Overrides()
    #endif
  }
}

extension View {
  func assistiveSettings() -> some View {
    modifier(AssistiveSettings())
  }
}

private struct AssistiveSettings: ViewModifier {
  private let assistive = AssistiveState.shared

  func body(content: Content) -> some View {
    content.dynamicTypeSize(assistive.textSize)
  }
}
