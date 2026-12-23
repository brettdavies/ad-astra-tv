import AdAstraCore
import Observation

@MainActor @Observable
final class MomentsState {
  private(set) var moments: [Moment] = []
  private(set) var watchingID: String?
  private(set) var focusID: String?

  var isOffered: Bool { !moments.isEmpty }

  func update(moments: [Moment], watching: String?, focus: String?) {
    if moments != self.moments { self.moments = moments }
    if watching != watchingID { watchingID = watching }
    if focus != focusID { focusID = focus }
  }
}
