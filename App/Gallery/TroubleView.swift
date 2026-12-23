import SwiftUI

struct TroubleView: View {
  var body: some View {
    Text("Videos aren't available right now.")
      .typeStyle(.title3)
      .foregroundStyle(Palette.coolWhite)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Palette.nearBlack)
  }
}
