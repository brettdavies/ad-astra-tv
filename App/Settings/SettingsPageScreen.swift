import AdAstraCore
import SwiftUI

/// A page of text that a row of Settings opens.
enum SettingsPage {
  case help, glossary, photoCredits, policy
}

struct SettingsPageScreen: View {
  let model: AppModel
  let page: SettingsPage
  @FocusState private var focus: SettingsPage?

  var body: some View {
    ZStack(alignment: .topLeading) {
      Palette.nearBlack.ignoresSafeArea()
      switch page {
      case .help: HelpPage(focus: $focus)
      case .glossary: ScrollingTextPage(text: GlossaryText.page, name: "glossary", page: .glossary, focus: $focus)
      case .photoCredits:
        ScrollingTextPage(text: PhotoCredits.page(in: model.services.catalog), name: "photoCredits", page: .photoCredits, focus: $focus)
          .task { await readPhotosIfMissing() }
      case .policy: ScrollingTextPage(text: PrivacyPolicy.text, name: "privacyPolicy", page: .policy, focus: $focus)
      }
      SettingsNotice(model: model, returnsTo: page, in: $focus)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("settingsPage")
  }

  private func readPhotosIfMissing() async {
    let catalog = model.services.catalog
    if catalog.photos.photos == nil { await catalog.readPhotosAgain() }
  }
}
