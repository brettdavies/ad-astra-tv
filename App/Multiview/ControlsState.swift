import AdAstraCore

struct ControlsState: Equatable {
  var isOpen = false
  var subjectID: String?
  var title = ""
  var replaces = false
  var heading = ControlRules.heading(replacing: nil, asksToAdd: false)
  var buttons: [ControlButton] = []
  var selected: MultiviewMode?
  var selectedButton: ControlButton?
  var row: [Video] = []
}

struct LiveLine: Equatable {
  let videoID: String
  let words: String
}
