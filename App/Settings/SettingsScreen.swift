import AdAstraCore
import SwiftUI

struct SettingsScreen: View {
  private enum Field {
    case videos, descriptions, terms, shelf, policy
  }

  let model: AppModel
  @FocusState private var focus: Field?
  @State private var showsPolicy = false
  private let assistive = AssistiveState.shared

  private static let rowGap: CGFloat = 32

  private var preferences: Preferences { model.services.preferences }

  var body: some View {
    ZStack(alignment: .topLeading) {
      Palette.nearBlack.ignoresSafeArea()
      if showsPolicy {
        PrivacyPolicyView()
      } else {
        CountdownPicture(video: backdrop, look: .settings)
        column
      }
      SettingsNotice(model: model)
    }
    .defaultFocus($focus, .videos)
    .onExitCommand(perform: back)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("settings")
  }

  private var backdrop: Video? {
    model.services.catalog.state.catalog.flatMap {
      GalleryRules.row(in: $0, filters: preferences.filters, now: model.services.time.now).first
    }
  }

  private var column: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        Text(SettingsText.title)
          .typeStyle(.display)
          .foregroundStyle(Palette.coolWhite)
          .accessibilityAddTraits(.isHeader)
        videosRow
        switchRow(
          SettingsText.descriptions, help: SettingsText.descriptionsHelp, setting: \.videoDescriptions,
          field: .descriptions, identifier: "videoDescriptions"
        )
        switchRow(
          SettingsText.spaceflightTerms, help: SettingsText.spaceflightTermsHelp, setting: \.spaceflightTerms,
          field: .terms, identifier: "spaceflightTerms"
        )
        shelfRow
        Text(SettingsText.statement)
          .typeStyle(.body)
          .foregroundStyle(supporting)
          .padding(.top, 40)
          .accessibilityIdentifier("settingsStatement")
        Text(SettingsText.maker)
          .typeStyle(.body)
          .foregroundStyle(supporting)
          .padding(.top, 28)
          .accessibilityIdentifier("settingsMaker")
        Button { show(policy: true) } label: { SettingsRowLabel(title: SettingsText.policy) }
          .buttonStyle(SettingsRowStyle())
          .focused($focus, equals: .policy)
          .padding(.top, 56)
          .accessibilityLabel(SettingsText.policy)
          .accessibilityIdentifier("privacyPolicyRow")
      }
      .frame(maxWidth: SettingsRowStyle.width, alignment: .leading)
      .padding(.bottom, 60)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .scrollBounceBehavior(.basedOnSize)
  }

  private func switchRow(
    _ title: String, help: String, setting: ReferenceWritableKeyPath<Preferences, Bool>, field: Field,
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

  private var videosRow: some View {
    let choice = preferences.filters.title
    return VStack(alignment: .leading, spacing: 0) {
      valueRow(
        SettingsText.videosToShow, value: choice, field: .videos, identifier: "videosToShow",
        action: { preferences.filters = preferences.filters.next }
      )
      .accessibilityValue(choice)
      helpLine(SettingsText.videosToShowHelp)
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
    _ title: String, value: String, field: Field, identifier: String, action: @escaping () -> Void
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

  private func show(policy: Bool) {
    showsPolicy = policy
    if !policy { focus = .policy }
  }

  private func back() {
    if showsPolicy { show(policy: false) } else { model.handle(.gallery(focus: .settings)) }
  }
}
