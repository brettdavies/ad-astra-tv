import AdAstraCore
import Observation

@MainActor @Observable
final class MomentsState {
  private(set) var moments: [Moment] = []
  private(set) var watchingID: String?
  private(set) var focusID: String?
  private(set) var card: ShortVersionCard?

  var isOffered: Bool { !moments.isEmpty }

  func update(moments: [Moment], watching: String?, focus: String?, card: ShortVersionCard?) {
    if moments != self.moments { self.moments = moments }
    if card != self.card { self.card = card }
    if watching != watchingID { watchingID = watching }
    if focus != focusID { focusID = focus }
  }
}
