import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class MultiviewHintDrawTests: XCTestCase {
  private let strip: CGFloat = 34
  private var rigs: [AnyObject] = []

  private func ink(of model: MultiviewModel, strip: CGFloat? = nil, within area: CGRect? = nil) throws -> CGRect? {
    try ink(of: ControlsHint(multiview: model, strip: strip ?? self.strip), within: area)
  }

  private func ink(of drawn: some View, within area: CGRect? = nil) throws -> CGRect? {
    let view = ZStack(alignment: .topLeading) {
      Color.black
      drawn
    }
    .frame(width: 1920, height: 1080, alignment: .topLeading)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 1
    let image = try XCTUnwrap(renderer.cgImage)
    let (width, height) = (image.width, image.height)
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    try pixels.withUnsafeMutableBytes { bytes in
      let context = try XCTUnwrap(CGContext(
        data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      ))
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    }
    var box = CGRect.null
    for y in 0 ..< height {
      for x in 0 ..< width where pixels[(y * width + x) * 4] > 100 && area?.contains(CGPoint(x: x, y: y)) ?? true {
        box = box.union(CGRect(x: x, y: y, width: 1, height: 1))
      }
    }
    return box.isNull ? nil : box
  }

  private func place(pictures: Int, mode: TogetherMode?, strip: CGFloat? = nil) -> CGRect {
    let strip = strip ?? self.strip
    let avoiding = mode.map { [TogetherRules.clockFrame(forPictures: pictures, strip: strip, mode: $0, usesTerms: true)] } ?? []
    let rect = TileLayout.hint(forPictures: pictures, strip: strip, avoiding: avoiding)
    return CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
  }

  private func playingRig(pictures: Int, shown: Int? = nil) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(pictures), test: self)
    rigs.append(rig)
    rig.start()
    rig.show()
    let allPlaying = await waitUntil { rig.model.tiles.count == shown ?? pictures && rig.model.tiles.allSatisfy { $0.phase == .playing } }
    XCTAssertTrue(allPlaying, "\(pictures) pictures did not all reach playing")
    return rig
  }

  private func model(pictures: Int, mode: TogetherMode?) async throws -> MultiviewModel {
    guard let mode else { return try await playingRig(pictures: pictures).model }
    let flights = Array([Flights.a, Flights.b, Flights.c, Flights.d].prefix(pictures))
    let rig = try await TogetherRig.make(showing: flights, test: self)
    rigs.append(rig)
    await rig.turnOn()
    rig.together.mode = mode
    return rig.model
  }

  func testTheHintIsDrawnInsideItsPlaceForTwoThreeAndFourPicturesPlainInLaunchAndInLand() async throws {
    let modes: [(String, TogetherMode?)] = [("plain", nil), ("launch", .launch), ("land", .land(.booster))]
    for (name, mode) in modes {
      for pictures in 2 ... 4 {
        let model = try await model(pictures: pictures, mode: mode)
        let label = "\(pictures) pictures, \(name)"
        XCTAssertEqual(model.tiles.count, pictures, label)
        XCTAssertTrue(model.showsHint, "\(label): the model does not show the hint")

        let drawn = try XCTUnwrap(ink(of: model), "\(label): nothing was drawn")
        let room = place(pictures: pictures, mode: mode).insetBy(dx: -1, dy: -1)
        XCTAssertTrue(room.contains(drawn), "\(label): drawn at \(drawn), outside its place \(room)")
        XCTAssertGreaterThan(drawn.width, 60, "\(label): too narrow to be the arrow and the word: \(drawn)")

        model.openControls(.first)
        XCTAssertNil(try ink(of: model), "\(label): the hint stayed with the controls open")
      }
    }
  }

  func testTheLineForAFifthLivestreamLeavesWithTheTitlesAndUpStillOpensTheControls() async throws {
    let rig = try await playingRig(pictures: 5, shown: 4)
    let line = LiveLineView(multiview: rig.model, strip: strip)
    XCTAssertNotNil(try ink(of: line), "no line for the fifth")

    await rig.advance(MultiviewModel.idleSeconds + 1)
    XCTAssertFalse(rig.model.holdsTitles)
    XCTAssertNil(try ink(of: line), "the line stayed after the titles left")
    rig.model.upPressed(on: "v1")
    XCTAssertTrue(rig.model.controls.isOpen)
  }

  func testAnEventStandsOnTheNamesLineInTheNamesStyle() async throws {
    let rig = try await playingRig(pictures: 2)
    let tile = try XCTUnwrap(rig.model.tile("v1"))
    let words = tile.video.shortName
    func drawn(moment: String? = nil, headsUp: String? = nil, within area: CGRect? = nil) throws -> CGRect {
      tile.readout.update(behind: headsUp, headsUp: headsUp, holdsTitle: true, progress: nil)
      let title = TileTitle(tile: tile, hasSound: false, width: 900, height: 34, moment: moment)
      return try XCTUnwrap(ink(of: title, within: area))
    }
    let area = CGRect(x: 0, y: 0, width: 900, height: 40)
    for (moment, headsUp) in [(words, nil), (nil, words)] as [(String?, String?)] {
      let whole = try drawn(moment: moment, headsUp: headsUp)
      let name = try drawn(moment: moment, headsUp: headsUp, within: CGRect(x: 0, y: 0, width: whole.width / 2 - 2, height: 40))
      let event = try drawn(moment: moment, headsUp: headsUp, within: area.offsetBy(dx: name.maxX + 4, dy: 0))
      XCTAssertEqual(event.minY, name.minY, accuracy: 1, "\(name) \(event)")
      XCTAssertEqual(event.maxY, name.maxY, accuracy: 1, "\(name) \(event)")
      XCTAssertEqual(event.width, name.width, accuracy: 2, "\(name) \(event)")
    }
  }

  func testANarrowTitleKeepsTheNameBesideAnEvent() async throws {
    let rig = try await playingRig(pictures: 2)
    func width(ofLabel label: String?, size: DynamicTypeSize = .large, room: CGFloat = 520) throws -> CGFloat {
      let tile = try XCTUnwrap(rig.model.tile("v1"))
      tile.readout.update(behind: nil, headsUp: label, holdsTitle: true, progress: nil)
      let title = TileTitle(tile: tile, hasSound: false, width: room, height: 34).environment(\.dynamicTypeSize, size)
      return try XCTUnwrap(ink(of: title)).width
    }
    XCTAssertGreaterThan(try width(ofLabel: "."), 160, "the name was not drawn beside the event")
    let long = "Booster Landing in about 1 min"
    XCTAssertGreaterThan(try width(ofLabel: long), 450, "the event left where half the name fits")
    for size in [DynamicTypeSize.xxxLarge, .accessibility5] {
      let alone = try width(ofLabel: nil, size: size, room: 460)
      XCTAssertEqual(try width(ofLabel: long, size: size, room: 460), alone, "\(size): the event stayed")
    }
  }

  func testTheHeardPicturesEventShortensAndThenLeavesBeforeItsNameIsCut() async throws {
    let rig = try await playingRig(pictures: 2)
    let tile = try XCTUnwrap(rig.model.tile("v1"))
    let event = "Stage Separation in about 1 min"
    for size in [DynamicTypeSize.large, .accessibility5] {
      func width(_ label: String?, room: CGFloat = 1800) throws -> CGFloat {
        tile.readout.update(behind: nil, headsUp: label, holdsTitle: true, progress: nil)
        let title = TileTitle(tile: tile, hasSound: true, width: room, height: 34).environment(\.dynamicTypeSize, size)
        return try XCTUnwrap(ink(of: title)).width
      }
      let (whole, short, alone) = try (width(event), width(TileWords.short(event)), width(nil))
      XCTAssertEqual(try width(event, room: whole + 10), whole, accuracy: 1, "\(size): cut though it fits")
      XCTAssertEqual(try width(event, room: whole - 10), short, accuracy: 1, "\(size): the short event did not take over")
      XCTAssertEqual(try width(event, room: short - 10), alone, accuracy: 1, "\(size): the event did not leave")
    }
  }

  func testFullScreenIsDrawnBesideControlsOnlyWhileSelectOnTheSoundPictureGoesFullScreen() async throws {
    for pictures in 2 ... 3 {
      let rig = try await playingRig(pictures: pictures)
      let both = try XCTUnwrap(ink(of: rig.model), "\(pictures) pictures: nothing was drawn")
      XCTAssertTrue(rig.model.showsFullScreenHint)

      rig.fake("v1").fail("down")
      _ = await rig.candidate(pictures + 1)
      XCTAssertFalse(rig.model.showsFullScreenHint, "\(pictures) pictures: the model still promises it")
      let alone = try XCTUnwrap(ink(of: rig.model), "\(pictures) pictures: Controls went away with Full Screen")
      XCTAssertGreaterThan(both.width - alone.width, 60, "\(pictures) pictures: Full Screen was drawn over a picture it cannot open")
      XCTAssertEqual(both.maxX, alone.maxX, accuracy: 1, "\(pictures) pictures: Controls moved when Full Screen left")
    }
  }

  func testWithFourPicturesAtTheLargestTextFullScreenIsDrawnApartFromControlsOnlyWhileItIsTrue() async throws {
    let large: CGFloat = 47
    let rig = try await playingRig(pictures: 4)
    for id in ["v1", "v3"] { rig.model.focusMoved(to: .tile(id)) }
    let split = try XCTUnwrap(TileLayout.fullScreenHint(forPictures: 4, strip: large, moreLineInUse: false))
    let apart = CGRect(x: split.x, y: split.y, width: split.width, height: split.height)
    let controls = place(pictures: 4, mode: nil, strip: large)

    let shown = try XCTUnwrap(ink(of: rig.model, strip: large, within: apart), "Full Screen was not drawn in its own place")
    XCTAssertTrue(apart.insetBy(dx: -1, dy: -1).contains(shown))
    let beside = try XCTUnwrap(ink(of: rig.model, strip: large, within: controls))
    XCTAssertLessThan(beside.width, 200, "Full Screen was drawn in Controls' place as well: \(beside)")

    rig.fake("v3").fail("down")
    _ = await rig.candidate(5)
    XCTAssertNil(try ink(of: rig.model, strip: large, within: apart), "Full Screen stayed over a picture it cannot open")
    XCTAssertNotNil(try ink(of: rig.model, strip: large, within: controls), "Controls went away")
  }
}
