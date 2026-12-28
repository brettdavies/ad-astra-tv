import Foundation

public enum TogetherWords {
  public static let apartLine = "Some of these may be a few seconds apart."
  public static let fullAnnouncement = "Four is the most."

  public static func heading(chosen: Int) -> String {
    chosen < 1 ? "Choose \(TogetherChoices.minimum) to \(TogetherChoices.limit)" : "\(chosen) chosen"
  }

  public static func line(chosen: Int, hasPair: Bool, needsAnotherRocket: Bool = false) -> String {
    switch chosen {
    case ..<1 where hasPair: "Or start with these two"
    case ..<1: needsAnotherRocket ? "Choose another rocket to add more." : ""
    case ..<TogetherChoices.minimum: "Choose at least \(TogetherChoices.minimum - chosen) more"
    case ..<TogetherChoices.limit: "Up to \(TogetherChoices.limit - chosen) more"
    default: "That is the most"
    }
  }

  public static func startLabel(for videos: [Video]) -> String {
    let names = videos.map(\.shortName)
    guard videos.count >= TogetherChoices.minimum, let last = names.last else { return "Start" }
    return "Start with \(names.dropLast().joined(separator: ", ")) and \(last)"
  }

  /// What VoiceOver adds after "dimmed" while Start is off for want of a second launch.
  public static func startHint(chosen: Int) -> String? {
    (1 ..< TogetherChoices.minimum).contains(chosen) ? "choose at least \(TogetherChoices.minimum - chosen) more" : nil
  }

  /// `position` counts from the first chosen, out of the most that can be chosen.
  public static func chosenLabel(position: Int) -> String {
    "chosen, \(position) of \(TogetherChoices.limit)"
  }

  public static func listLabel(for video: Video, position: Int) -> String {
    "\(video.shortName), \(chosenLabel(position: position)), press to remove"
  }

  public static func announcement(chosen: Int) -> String { chosen < 1 ? "None chosen." : "\(chosen) chosen." }

  public static func next(_ event: String) -> String { "Next: \(event)" }

  public static func kindTitle(_ kind: LandingKind) -> String {
    switch kind {
    case .booster: "Booster Landings"
    case .ship: "Ship Landings"
    }
  }

  /// What VoiceOver hears after a change of kind took launches out of the list; nothing when none went.
  public static func removedAnnouncement(count: Int, kind: LandingKind) -> String? {
    count < 1 ? nil : "\(count) launch\(count == 1 ? "" : "es") removed, no \(kind.rawValue) landing."
  }

  /// The line under a still in Land Together: the landing and the day, in Spaceflight Terms when they are on, and
  /// the same line as VoiceOver says it.
  public static func landingLine(title: String, day: String, words: LaunchWords) -> (shown: String, spoken: String) {
    let shown = "\(words.eventName(title)), \(day)"
    return (shown, LaunchWords.spoken(shown))
  }

  /// True when a launch file that will play gives a liftoff without decimals. A file not read yet does not count.
  public static func mayBeApart(files: [LaunchFile?]) -> Bool {
    files.contains { file in file.map { $0.liftoffAt != nil && $0.liftoffExactAt == nil } ?? false }
  }
}
