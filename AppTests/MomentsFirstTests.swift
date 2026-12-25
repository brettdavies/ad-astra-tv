import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import AVKit
import Observation
import XCTest

@MainActor
private final class ChangeTally {
  var count = 0
}

@MainActor
final class MomentsFirstTests: XCTestCase {
  private let picture = Data([1, 2, 3])

  private func make(video: Video = .flown()) throws -> MomentsRig {
    let rig = try MomentsRig.make(video: video, test: self)
    rig.fixture.model.artwork = picture
    return rig
  }

  private func identifiers(_ rig: MomentsRig) -> [AVMetadataIdentifier?] {
    rig.fixture.model.metadata.externalMetadata.map(\.identifier)
  }

  private func watch(_ rig: MomentsRig, _ changes: ChangeTally) {
    withObservationTracking { _ = rig.fixture.model.metadata } onChange: {
      MainActor.assumeIsolated { changes.count += 1 }
    }
  }

  private func serveNoMoments(_ rig: MomentsRig) async {
    rig.serveCatalog()
    rig.serveLaunch(MomentsData.launch(now: rig.now, status: "scheduled", planned: rig.now.addingTimeInterval(600)))
    await rig.startCatalog()
  }

  private func serveMoments(_ rig: MomentsRig) async {
    rig.playPastLaunch()
    rig.serveCatalog()
    rig.serveLaunch(MomentsData.launch(now: rig.now, liftoff: rig.liftoff))
    await rig.startCatalog()
  }

  func testAVideoWhoseMomentsMayComeGivesNeitherTheDescriptionNorThePictureFromTheStart() throws {
    let rig = try make()
    XCTAssertNil(rig.fixture.model.metadata.description)
    rig.fixture.startAndAttach()
    XCTAssertNil(rig.fixture.model.metadata.description)
    XCTAssertNil(rig.fixture.model.metadata.artwork)
    XCTAssertEqual(identifiers(rig), [.commonIdentifierTitle, .commonIdentifierCreationDate])
  }

  func testAVideoWithoutALaunchGivesBothAtOnceAndAVideoWithMomentsGivesOnlyTheLeftOutParts() throws {
    let rig = try make(video: .recorded)
    XCTAssertEqual(rig.fixture.model.metadata.description, PlayerMetadata.facts(for: .recorded))
    rig.fixture.startAndAttach()
    XCTAssertEqual(rig.fixture.model.metadata.artwork, picture)
    XCTAssertEqual(
      identifiers(rig),
      [.commonIdentifierTitle, .commonIdentifierDescription, .commonIdentifierCreationDate, .commonIdentifierArtwork]
    )
  }

  func testVideoDescriptionsOnGiveTheWordsToAVideoWithMoments() async throws {
    let rig = try make()
    rig.fixture.startAndAttach()
    rig.fixture.preferences.videoDescriptions = true
    await rig.tick()
    XCTAssertEqual(rig.fixture.model.metadata.description, PlayerMetadata.facts(for: .flown()) + "\nAbout the flight.")
    XCTAssertEqual(rig.fixture.model.metadata.artwork, picture)
  }

  func testMomentsKeepTheDescriptionAndThePictureBack() async throws {
    let rig = try make()
    await serveMoments(rig)
    rig.startAndAttach(at: 100)
    await rig.tick(2)
    await rig.waitForFile()
    await rig.tick(12)
    XCTAssertNotNil(rig.tab)
    XCTAssertNil(rig.fixture.model.metadata.description)
    XCTAssertNil(rig.fixture.model.metadata.artwork)
  }

  func testALaunchFileWithoutMomentsGivesBothOnceItIsRead() async throws {
    let rig = try make()
    await serveNoMoments(rig)
    rig.fixture.startAndAttach()
    await rig.tick()
    await rig.waitForFile()
    await rig.tick()
    XCTAssertNil(rig.tab)
    XCTAssertEqual(rig.fixture.model.metadata.description, PlayerMetadata.facts(for: .flown()))
    XCTAssertEqual(rig.fixture.model.metadata.artwork, picture)
  }

  func testNoAnswerGivesBothAfterTenSeconds() async throws {
    let rig = try make()
    rig.fixture.startAndAttach()
    await rig.tick(MomentsTab.answerSeconds - 1)
    XCTAssertNil(rig.fixture.model.metadata.description, "given before the time was up")
    await rig.tick()
    XCTAssertEqual(rig.fixture.model.metadata.description, PlayerMetadata.facts(for: .flown()))
    XCTAssertEqual(rig.fixture.model.metadata.artwork, picture)
  }

  func testACatalogWithNoAddressForTheLaunchGivesBothAtOnce() async throws {
    let rig = try make()
    rig.serveCatalog(launchURL: nil)
    await rig.startCatalog()
    rig.fixture.startAndAttach()
    await rig.tick()
    XCTAssertEqual(rig.fixture.model.metadata.description, PlayerMetadata.facts(for: .flown()))
  }

  func testAMomentsFileThatListsNothingIsAnAnswer() async throws {
    let url = try XCTUnwrap(URL(string: "https://catalog.example/v1/moments/sample-3.json"))
    let rig = try make(video: .listed(momentsURL: url))
    rig.serve(MomentsData.moments([]), for: url)
    rig.fixture.startAndAttach()
    let loaded = await waitUntil { rig.fixture.services.launches.momentsFile("sample-3") != nil }
    XCTAssertTrue(loaded, "the Moments file did not load")
    await rig.tick()
    XCTAssertEqual(rig.fixture.model.metadata.description, PlayerMetadata.facts(for: .listed(momentsURL: url)))
  }

  func testWhatIsGivenIsNeverTakenBackWhenMomentsArriveLater() async throws {
    let rig = try make()
    await serveNoMoments(rig)
    rig.fixture.startAndAttach()
    await rig.tick()
    await rig.waitForFile()
    await rig.tick()
    XCTAssertNotNil(rig.fixture.model.metadata.description)

    rig.playPastLaunch()
    rig.serveLaunch(MomentsData.launch(now: rig.now, liftoff: rig.liftoff))
    await rig.tick(12)
    XCTAssertNotNil(rig.tab)
    XCTAssertNotNil(rig.fixture.model.metadata.description)
    XCTAssertEqual(rig.fixture.model.metadata.artwork, picture)
  }

  func testAnOpenPanelHoldsTheTabBackAndTheNextTickAfterItClosesGivesIt() async throws {
    let rig = try make()
    rig.fixture.surface.isInfoPanelOpen = true
    await serveMoments(rig)
    rig.startAndAttach(at: 100)
    await rig.tick(2)
    await rig.waitForFile()
    await rig.tick(3)
    XCTAssertTrue(rig.fixture.surface.customInfoViewControllers.isEmpty, "a tab joined an open panel")
    XCTAssertEqual(rig.fixture.surface.assignments.tabs, 0)

    rig.fixture.surface.isInfoPanelOpen = false
    await rig.tick()
    XCTAssertNotNil(rig.tab)
    XCTAssertEqual(rig.fixture.surface.assignments.tabs, 1)
    await rig.tick(3)
    XCTAssertEqual(rig.fixture.surface.assignments.tabs, 1, "the tabs were given again on a tick")
  }

  func testAnOpenPanelHoldsTheDescriptionBackUntilItClosesAndTheMetadataIsNotGivenAgainOnATick() async throws {
    let rig = try make()
    rig.fixture.startAndAttach()
    rig.fixture.surface.isInfoPanelOpen = true
    let changes = ChangeTally()
    watch(rig, changes)
    await rig.tick(MomentsTab.answerSeconds + 3)
    XCTAssertNil(rig.fixture.model.metadata.description, "the open panel was given the description")
    XCTAssertEqual(changes.count, 0)

    rig.fixture.surface.isInfoPanelOpen = false
    await rig.tick()
    XCTAssertEqual(rig.fixture.model.metadata.description, PlayerMetadata.facts(for: .flown()))
    XCTAssertEqual(changes.count, 1)
    watch(rig, changes)
    await rig.tick(5)
    XCTAssertEqual(changes.count, 1, "the metadata was given again on a tick")
  }
}
