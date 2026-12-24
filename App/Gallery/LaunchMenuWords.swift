import AdAstraCore

extension Rocket {
  var words: String {
    switch self {
    case .falcon9: "Falcon 9"
    case .falconHeavy: "Falcon Heavy"
    case .starship: "Starship"
    }
  }
}

extension LandingSite {
  var words: String {
    switch self {
    case .droneShip: "Drone Ship"
    case .land: "On Land"
    case .tower: "Launch Tower"
    }
  }
}

extension YearOption {
  var words: String {
    switch self {
    case .recent: "Recent"
    case .allYears: "All Years"
    case let .year(year): String(year)
    }
  }
}
