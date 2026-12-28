import Foundation

public struct LaunchWords: Sendable, Equatable {
  private static let vehicles = ["Booster", "Ship"]
  private static let places = ["Landing", "Catch", "Splashdown"]

  public var usesTerms: Bool
  public var landingSite: LandingSite?
  public var landsTwins: Bool

  public init(usesTerms: Bool = false, landingSite: LandingSite? = nil, landsTwins: Bool = false) {
    self.usesTerms = usesTerms
    self.landingSite = landingSite
    self.landsTwins = landsTwins
  }

  public init(usesTerms: Bool, launch: LaunchEntry?) {
    self.init(
      usesTerms: usesTerms, landingSite: usesTerms ? launch?.landingSite : nil,
      landsTwins: launch?.rocket == .falconHeavy && launch?.landingSite == .land
    )
  }

  public var liftoffHeading: String { usesTerms ? "T-minus" : "Liftoff in" }
  public var scrubbed: String { usesTerms ? "Launch scrubbed" : "Launch called off" }

  public func eventName(_ title: String) -> String {
    landsTwins && title == "Booster Landing" ? "Twin \(name(title))" : name(title)
  }

  private func name(_ title: String) -> String {
    guard usesTerms else { return title }
    switch (title, landingSite) {
    case ("Booster Landing", .droneShip?): return "ASDS Landing"
    case ("Booster Landing", .land?): return "RTLS Landing"
    case ("Ship Engine Cutoff", _): return "SECO"
    default: return title
    }
  }

  public func outcomeName(_ outcome: EventOutcome, for title: String) -> String? {
    let words = title.split(separator: " ", omittingEmptySubsequences: false)
    guard words.count == 2, Self.vehicles.contains(String(words[0])), Self.places.contains(String(words[1])) else {
      return nil
    }
    switch outcome {
    case .lost: return "\(words[0]) \(usesTerms ? "RUD" : "Lost")"
    case .aborted: return "\(words[1] == "Catch" ? "Catch" : "Landing") \(usesTerms ? "Abort" : "Called Off")"
    }
  }

  public func liftoffIn(_ clock: String) -> String {
    usesTerms ? "T-\(clock)" : "\(liftoffHeading) \(clock)"
  }

  public func spokenLiftoffIn(_ units: String) -> String {
    usesTerms ? "T minus \(units)" : "\(liftoffHeading) \(units)"
  }

  public static func spoken(_ text: String) -> String {
    text
      .replacing(/\bRUD\b/, with: "rapid unscheduled disassembly")
      .replacing(/\bASDS\b/, with: "drone ship")
      .replacing(/\bRTLS\b/, with: "return to launch site")
      .replacing(/\bSECO\b/, with: "second engine cutoff")
      .replacing(/\bT-(?:([0-9]+):)?([0-9]{1,2}):([0-5][0-9])\b/) { match in
        let (hours, minutes, seconds) = (Int(match.1 ?? "0") ?? 0, Int(match.2) ?? 0, Int(match.3) ?? 0)
        return LaunchWords(usesTerms: true).spokenLiftoffIn(LaunchClock.units(hours * 3600 + minutes * 60 + seconds))
      }
  }
}
