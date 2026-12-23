import AdAstraCore
import SwiftUI

struct SettingsScreen: View {
  private enum Field {
    case descriptions, policy
  }

  let model: AppModel
  @FocusState private var focus: Field?
  @State private var showsPolicy = false
  private let assistive = AssistiveState.shared

  private var preferences: Preferences { model.services.preferences }

  var body: some View {
    ZStack(alignment: .topLeading) {
      Palette.nearBlack.ignoresSafeArea()
      if showsPolicy {
        PrivacyPolicyView(text: PrivacyPolicy.text)
      } else {
        CountdownPicture(video: backdrop, look: .settings)
        column
      }
      SettingsNotice(model: model)
    }
    .defaultFocus($focus, .descriptions)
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
        descriptionsRow
        Text(SettingsText.descriptionsHelp)
          .typeStyle(.small)
          .foregroundStyle(supporting)
          .padding(.horizontal, 36)
          .padding(.top, 14)
        Text(SettingsText.statement)
          .typeStyle(.body)
          .foregroundStyle(supporting)
          .padding(.top, 56)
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
      .padding(.leading, StillRow.margin)
      .padding(.vertical, 120)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .scrollBounceBehavior(.basedOnSize)
  }

  private var descriptionsRow: some View {
    let isOn = preferences.videoDescriptions
    return Button { preferences.videoDescriptions.toggle() } label: {
      SettingsRowLabel(title: SettingsText.descriptions, value: isOn ? "On" : "Off")
    }
    .buttonStyle(SettingsRowStyle())
    .focused($focus, equals: .descriptions)
    .padding(.top, 40)
    .accessibilityLabel(SettingsText.descriptions)
    .accessibilityValue(isOn ? "on" : "off")
    .accessibilityAddTraits(.isToggle)
    .accessibilityIdentifier("videoDescriptions")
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
