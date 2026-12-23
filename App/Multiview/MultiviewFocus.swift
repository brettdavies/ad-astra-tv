import AdAstraCore

enum MultiviewFocus: Hashable {
  case tile(String)
  case row(String)
  case button(ControlButton)

  var isInControls: Bool {
    if case .tile = self { false } else { true }
  }
}

struct FocusRequest: Equatable {
  let target: MultiviewFocus
  let serial: Int
}
