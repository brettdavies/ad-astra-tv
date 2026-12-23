import AdAstraCore
import Observation

/// What changes every second, kept apart so only the text that shows it is drawn again.
@MainActor @Observable
final class TileReadout {
  private(set) var behind: String?
  private(set) var headsUp: String?
  private(set) var holdsTitle = false
  private(set) var progress: String?

  func update(behind: String?, headsUp: String?, holdsTitle: Bool, progress: String?) {
    if self.behind != behind { self.behind = behind }
    if self.headsUp != headsUp { self.headsUp = headsUp }
    if self.holdsTitle != holdsTitle { self.holdsTitle = holdsTitle }
    if self.progress != progress { self.progress = progress }
  }
}
