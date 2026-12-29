import AdAstraCore
import Foundation

struct MissionFact: Equatable {
  let name: String
  let value: String
}

enum MissionFacts {
  static func list(launch: LaunchEntry?, details: MissionDetails?) -> [MissionFact] {
    let values: [(name: String, value: String?)] = [
      ("Rocket", launch?.rocket.map { rocket($0, details?.vehicle) }),
      ("Booster", booster(serial: details?.boosterSerial, flight: details?.boosterFlight)),
      ("Payload", details?.payload),
      ("Launch site", details?.launchSite),
      ("Landing site", details?.landingSite ?? launch?.landingSite?.words),
    ]
    return values.compactMap { name, value in value.map { MissionFact(name: name, value: $0) } }
  }

  private static func rocket(_ rocket: Rocket, _ vehicle: MissionDetails.Vehicle?) -> String {
    let name = [rocket.words, vehicle?.version].compactMap(\.self).joined(separator: " ")
    let stack = [vehicle?.booster.map { "Booster \($0)" }, vehicle?.ship.map { "Ship \($0)" }].compactMap(\.self)
    let whole = stack.isEmpty ? name : "\(name), \(stack.joined(separator: " and "))"
    return vehicle?.dragon == true ? "\(whole) and Dragon" : whole
  }

  private static func booster(serial: String?, flight: Int?) -> String? {
    guard let flight else { return serial }
    let words = flight == 1 ? "first flight" : "\(ordinal(flight)) flight"
    return serial.map { "\($0), \(words)" } ?? (flight == 1 ? "First flight" : words)
  }

  private static func ordinal(_ number: Int) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.numberStyle = .ordinal
    return formatter.string(from: number as NSNumber) ?? "\(number)"
  }
}
