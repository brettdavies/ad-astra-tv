import AdAstraCore
import SwiftUI

/// The heading and the facts, with the title as large as they leave room for.
struct MissionWords: View {
  let video: Video
  let placeSeconds: Double?
  let facts: [MissionFact]
  let now: Date

  var body: some View {
    ViewThatFits(in: .vertical) {
      words(titleScale: .display)
      words(titleScale: .title1)
      words(titleScale: .title3)
    }
  }

  private func words(titleScale: TypeScale) -> some View {
    VStack(alignment: .leading, spacing: 28) {
      MissionHeading(video: video, placeSeconds: placeSeconds, titleScale: titleScale, now: now)
      if !facts.isEmpty { MissionFactList(facts: facts) }
    }
  }
}

struct MissionHeading: View {
  let video: Video
  let placeSeconds: Double?
  let titleScale: TypeScale
  let now: Date

  @ScaledMetric(relativeTo: .callout) private var factSpacing: CGFloat = 38
  @Environment(\.dynamicTypeSize) private var textSize
  private let assistive = AssistiveState.shared

  private var isLargestText: Bool { textSize.isAccessibilitySize }

  private var titleWidth: CGFloat {
    if isLargestText { return MissionScreen.largestTextWidth }
    return titleScale == .title3 ? CountdownPicture.textWidth : CountdownPicture.largeWordsWidth
  }

  var body: some View {
    let supporting = Palette.text(.supporting, increaseContrast: assistive.increaseContrast)
    let dateLine = GalleryRules.facts(for: video, placeSeconds: placeSeconds, now: now, calendar: .autoupdatingCurrent)
    VStack(alignment: .leading, spacing: 0) {
      // A title cut to two lines would count as fitting, so only the smallest one has a limit.
      Text(video.title)
        .typeStyle(titleScale)
        .lineLimit(titleScale == .title3 ? 2 : nil)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(Palette.coolWhite)
        .frame(maxWidth: titleWidth, alignment: .leading)
        // The font sits low in its line, which would crowd the date.
        .offset(y: -titleScale.size / 6)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("missionTitle")
      HStack(spacing: factSpacing) {
        ForEach(dateLine, id: \.self) { Text($0) }
      }
      .typeStyle(.callout)
      .lineLimit(1)
      .foregroundStyle(supporting)
      .padding(.top, 8)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(spoken(dateLine))
      .accessibilityIdentifier("missionDate")
      if !video.description.isEmpty {
        Text(video.description)
          .typeStyle(.callout)
          .lineLimit(5)
          .fixedSize(horizontal: false, vertical: true)
          .foregroundStyle(supporting)
          .frame(maxWidth: isLargestText ? MissionScreen.largestTextWidth : CountdownPicture.textWidth, alignment: .leading)
          .padding(.top, 16)
          .accessibilityIdentifier("missionDescription")
      }
    }
  }

  private func spoken(_ dateLine: [String]) -> String {
    [dateLine.first, GalleryRules.spokenLength(of: video), GalleryRules.spokenTimeLeft(of: video, placeSeconds: placeSeconds)]
      .compactMap(\.self).joined(separator: ", ")
  }
}

struct MissionFactList: View {
  let facts: [MissionFact]

  @ScaledMetric(relativeTo: .callout) private var nameSpacing: CGFloat = 32
  @ScaledMetric(relativeTo: .callout) private var lineSpacing: CGFloat = 6
  @Environment(\.dynamicTypeSize) private var textSize
  private let assistive = AssistiveState.shared

  var body: some View {
    Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: nameSpacing, verticalSpacing: lineSpacing) {
      ForEach(facts, id: \.name) { fact in
        GridRow {
          Text(fact.name)
            .typeStyle(.captionSmall)
            .fixedSize()
            .foregroundStyle(Palette.text(.unheard, increaseContrast: assistive.increaseContrast))
          Text(fact.value)
            .typeStyle(.callout)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(Palette.coolWhite)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(fact.name), \(fact.value)")
        .accessibilityIdentifier("missionFact")
      }
    }
    .frame(maxWidth: textSize.isAccessibilitySize ? MissionScreen.largestTextWidth : CountdownPicture.largeWordsWidth, alignment: .leading)
  }
}

/// What the photo shows and whose it is, unless it is the launch's own. The lines keep their place while they are empty.
struct MissionCredit: View {
  let photo: Photo?
  let launch: LaunchEntry?
  let shownID: String?
  private let assistive = AssistiveState.shared

  private var borrowed: Photo? {
    guard let photo, photo.pictured == nil || ![launch?.title, launch?.shortTitle].contains(photo.pictured) else { return nil }
    return photo
  }

  var hasWords: Bool { borrowed != nil }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      line(borrowed.flatMap { photo in photo.pictured == nil ? nil : photo.caption.map { "Pictured: \($0)" } })
        .typeStyle(.captionSmall)
      line(borrowed?.credit).typeStyle(.credit)
    }
    .lineLimit(1)
    .foregroundStyle(Palette.text(.unheard, increaseContrast: assistive.increaseContrast))
  }

  private func line(_ words: String?) -> some View {
    CountdownLine(lines: [("", " ")] + [words.map { (photo?.id ?? "", $0) }].compactMap(\.self), shownID: shownID)
  }
}
