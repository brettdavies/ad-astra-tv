enum GlossaryText {
  struct Entry {
    let term: String
    let words: String
  }

  static let title = "Glossary"

  static let entries = [
    Entry(term: "ASDS", words: "Autonomous spaceport drone ship: the full name of a drone ship."),
    Entry(term: "Booster Catch", words: "Arms on the launch tower catch the returning booster."),
    Entry(term: "Deorbit Burn", words: "The ship fires an engine to slow down and leave orbit."),
    Entry(term: "Drone Ship", words: "An unmanned vessel at sea where boosters land."),
    Entry(term: "Entry Burn", words: "The booster fires its engines to slow down on its way back."),
    Entry(term: "Fairing Separation", words: "The nose cover splits open and falls away."),
    Entry(term: "GTO", words: "Geostationary transfer orbit: a stretched path toward a high orbit."),
    Entry(
      term: "Hot-staging",
      words: "Starship’s upper part, the ship, lights its engines before it leaves the booster."
    ),
    Entry(term: "ISS", words: "International Space Station."),
    Entry(term: "LEO", words: "Low Earth orbit: a few hundred miles up."),
    Entry(
      term: "Max Q",
      words: "Maximum dynamic pressure: the point in the climb when the air pushes hardest on the rocket."
    ),
    Entry(term: "MEO", words: "Medium Earth orbit: where GPS satellites fly."),
    Entry(term: "Payload Deploy", words: "The satellites or other cargo are released."),
    Entry(term: "RTLS", words: "Return to launch site: the booster lands back near where it lifted off."),
    Entry(term: "RUD", words: "Rapid unscheduled disassembly: the vehicle broke apart or was lost."),
    Entry(term: "Scrub", words: "A launch is called off for now."),
    Entry(term: "SECO", words: "Second engine cutoff: the upper engines shut down."),
    Entry(term: "SSO", words: "Sun-synchronous orbit: passes each place at the same local time."),
    Entry(term: "Stage Separation", words: "The booster drops away, and the upper part of the rocket flies on."),
    Entry(term: "T-minus", words: "Time minus: the time left until liftoff."),
  ]

  /// The page in the marks that `PolicyText` draws: the title, then each term as a heading over its line.
  static let page = (["# \(title)"] + entries.map { "## \($0.term)\n\($0.words)" }).joined(separator: "\n\n")
}
