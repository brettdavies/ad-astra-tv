import AdAstraCore
import SwiftUI

enum SettingsRow {
  case terms, shelf, help, glossary, photoCredits, policy
}

struct SettingsScreen: View {
  private enum Page: CaseIterable {
    case help, glossary, photoCredits, policy

    var row: SettingsRow {
      switch self {
      case .help: .help
      case .glossary: .glossary
      case .photoCredits: .photoCredits
      case .policy: .policy
      }
    }
  }

  let model: AppModel
  let start: SettingsRow?
  @FocusState private var focus: SettingsRow?
  @State private var lastRow: SettingsRow?
  @State private var page: Page?
  @State private var readingAt: Double
  private let assistive = AssistiveState.shared

  private static let rowGap: CGFloat = 12

  private var preferences: Preferences { model.services.preferences }

  init(model: AppModel, start: SettingsRow?, readingAt: Double?) {
    self.model = model
    self.start = start
    _page = State(initialValue: readingAt == nil ? nil : Page.allCases.first { $0.row == start })
    _readingAt = State(initialValue: readingAt ?? 0)
  }

  var body: some View {
    ZStack(alignment: .topLeading) {
      Palette.nearBlack.ignoresSafeArea()
      switch page {
      case .help: HelpPage()
      case .glossary: textPage(GlossaryText.page, name: "glossary", row: .glossary)
      case .photoCredits:
        textPage(PhotoCredits.page(in: model.services.catalog), name: "photoCredits", row: .photoCredits)
          .task { await readPhotosIfMissing() }
      case .policy: textPage(PrivacyPolicy.text, name: "privacyPolicy", row: .policy)
      case nil:
        SettingsPicture()
        column
      }
      SettingsNotice(model: model)
    }
    .defaultFocus($focus, lastRow ?? start ?? .terms)
    .onChange(of: focus) { _, new in
      guard let new else { return }
      lastRow = new
      model.placeOnPage = .settings(focus: new)
    }
    .onChange(of: page, initial: true) { old, new in
      if let new {
        model.placeOnPage = .settings(focus: new.row, readingAt: readingAt)
      } else if let old {
        model.placeOnPage = .settings(focus: old.row)
      }
    }
    .onExitCommand(perform: back)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("settings")
  }

  private func readPhotosIfMissing() async {
    let catalog = model.services.catalog
    if catalog.photos.photos == nil { await catalog.readPhotosAgain() }
  }

  private func textPage(_ text: String, name: String, row: SettingsRow) -> some View {
    ScrollingTextPage(text: text, name: name, start: readingAt) {
      model.placeOnPage = .settings(focus: row, readingAt: Double($0))
    }
  }

  private var column: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        Text(SettingsText.title)
          .typeStyle(.display)
          .foregroundStyle(Palette.coolWhite)
          .accessibilityAddTraits(.isHeader)
          .padding(.bottom, 24)
        switchRow(
          SettingsText.spaceflightTerms, help: SettingsText.spaceflightTermsHelp, setting: \.spaceflightTerms,
          field: .terms, identifier: "spaceflightTerms"
        )
        shelfRow
        pageRow(SettingsText.help, page: .help, identifier: "helpRow")
          .padding(.top, Self.rowGap)
        pageRow(SettingsText.glossary, page: .glossary, identifier: "glossaryRow")
          .padding(.top, Self.rowGap)
        pageRow(SettingsText.photoCredits, page: .photoCredits, identifier: "photoCreditsRow")
          .padding(.top, Self.rowGap)
        Text(SettingsText.statement)
          .typeStyle(.body)
          .foregroundStyle(supporting)
          .padding(.top, 24)
          .accessibilityIdentifier("settingsStatement")
        Text(SettingsText.maker)
          .typeStyle(.body)
          .foregroundStyle(supporting)
          .padding(.top, 12)
          .accessibilityIdentifier("settingsMaker")
        pageRow(SettingsText.policy, page: .policy, identifier: "privacyPolicyRow")
          .padding(.top, 32)
      }
      .frame(maxWidth: SettingsRowStyle.width, alignment: .leading)
      .padding(.bottom, 36)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .scrollBounceBehavior(.basedOnSize)
  }

  private func pageRow(_ title: String, page: Page, identifier: String) -> some View {
    Button { self.page = page } label: { SettingsRowLabel(title: title, opensPage: true) }
      .buttonStyle(SettingsRowStyle())
      .focused($focus, equals: page.row)
      .accessibilityLabel(title)
      .accessibilityIdentifier(identifier)
  }

  private func switchRow(
    _ title: String, help: String, setting: ReferenceWritableKeyPath<Preferences, Bool>, field: SettingsRow,
    identifier: String
  ) -> some View {
    let isOn = preferences[keyPath: setting]
    return VStack(alignment: .leading, spacing: 0) {
      valueRow(
        title, value: isOn ? "On" : "Off", field: field, identifier: identifier,
        action: { preferences[keyPath: setting].toggle() }
      )
      .accessibilityValue(isOn ? "on" : "off")
      .accessibilityAddTraits(.isToggle)
      helpLine(help)
    }
    .padding(.top, Self.rowGap)
  }

  private func helpLine(_ help: String) -> some View {
    Text(help)
      .typeStyle(.small)
      .foregroundStyle(supporting)
      .padding(.horizontal, 36)
      .padding(.top, 14)
  }

  private var shelfRow: some View {
    let isCards = preferences.shelfStyle == .cards
    let value = isCards ? SettingsText.cards : SettingsText.fullScreen
    return VStack(alignment: .leading, spacing: 0) {
      valueRow(
        SettingsText.topShelf, value: value, field: .shelf, identifier: "topShelfStyle",
        action: { model.setShelfStyle(isCards ? .fullScreen : .cards) }
      )
      .accessibilityValue(value)
      helpLine(SettingsText.topShelfHelp)
    }
    .padding(.top, Self.rowGap)
  }

  private func valueRow(
    _ title: String, value: String, field: SettingsRow, identifier: String, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) { SettingsRowLabel(title: title, value: value) }
      .buttonStyle(SettingsRowStyle())
      .focused($focus, equals: field)
      .accessibilityLabel(title)
      .accessibilityIdentifier(identifier)
  }

  private var supporting: Color {
    Palette.text(.supporting, increaseContrast: assistive.increaseContrast)
  }

  private func back() {
    guard let page else { return model.handle(.gallery(focus: .settings)) }
    self.page = nil
    readingAt = 0
    focus = page.row
  }
}
