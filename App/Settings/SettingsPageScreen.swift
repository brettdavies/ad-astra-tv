import AdAstraCore
import SwiftUI

/// A page of text that a row of Settings opens.
enum SettingsPage {
  case help, glossary, photoCredits, policy
}

struct SettingsPageScreen: View {
  let model: AppModel
  let page: SettingsPage

  var body: some View {
    ZStack(alignment: .topLeading) {
      Palette.nearBlack.ignoresSafeArea()
      switch page {
      case .help: HelpPage()
      case .glossary: ScrollingTextPage(text: GlossaryText.page, name: "glossary")
      case .photoCredits:
        ScrollingTextPage(text: PhotoCredits.page(in: model.services.catalog), name: "photoCredits")
          .task { await readPhotosIfMissing() }
      case .policy: ScrollingTextPage(text: PrivacyPolicy.text, name: "privacyPolicy")
      }
      // The text takes focus itself when the page shows again.
      SettingsNotice(model: model) {}
    }
    .onExitCommand { model.goBack() }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("settingsPage")
  }

  private func readPhotosIfMissing() async {
    let catalog = model.services.catalog
    if catalog.photos.photos == nil { await catalog.readPhotosAgain() }
  }
}
