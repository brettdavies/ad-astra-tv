@testable import AdAstraCore
import XCTest

final class VideoSearchTests: XCTestCase {
  private func video(_ id: String, _ title: String, _ description: String, kind: VideoKind = .broadcast) -> Video {
    Video(id: id, kind: kind, title: title, description: description, date: Date(timeIntervalSince1970: 0))
  }

  private static let drone = "A Falcon 9 launch from Vandenberg, California, carrying 27 Starlink satellites"

  private lazy var search = VideoSearch(videos: [
    video("starship9", "Starship's Ninth Flight Test", "The ninth flight of Starship from Texas, with a catch of the booster by the tower."),
    video("starship5", "Starship's Fifth Flight Test", "The fifth flight of Starship from Texas, with a booster caught by the tower."),
    video("s1519", "Starlink 15-19", "\(Self.drone), with a booster on its 16th flight headed for a drone ship."),
    video("s1521", "Starlink 15-21", "\(Self.drone), with a booster on its 10th flight headed for a drone ship."),
    video("s151", "Starlink 15-1", "\(Self.drone), with a booster on its 3rd flight headed for a drone ship."),
    video("s124", "Starlink 12-4", "A Falcon 9 launch carrying 21 Starlink satellites, with a booster on its 15th flight, landing on a drone ship."),
    video("crew9", "Crew-9 Mission", "A Falcon 9 launch of the Dragon spacecraft, carrying a crew to the space station."),
    video("ussf494", "USSF-494 Mission", "A Falcon 9 national security launch for the US Space Force, with a booster on its 28th flight."),
    video("x37b", "USSF-36 Mission", "An X-37B spaceplane launch for the US Space Force from Florida, on its second flight."),
    video("rideshare", "Transporter-17 Mission", "A Falcon 9 rideshare launch with a booster on its 9th flight, landing near Cape Canaveral; no crew on board."),
    video("oneweb", "OneWeb Launch 21 Mission", "A Falcon 9 launch of OneWeb satellites from California, in two batches."),
    video("roman", "Roman Space Telescope Mission", "A Falcon Heavy launch of a NASA telescope, planned for March from Florida, on the eleventh Heavy flight."),
    video("hera", "Hera Mission", "A European Space Agency probe to an asteroid, on a Falcon 9."),
    video("six98", "Test 6-98", "Short test."),
    video("six69", "Test 6-69", "Short test."),
    video("sixteen98", "Test 16-98", "A satellite test."),
    video("flights", "Flights Over Texas", "A summary."),
    video("starship16", "Starship Flight 16", "A catch of the booster with the tower."),
  ])

  private let rows: [(typed: String, ids: [String])] = [
    ("STARLINK 15-21", ["s1521"]),
    ("15-21", ["s1521"]),
    ("1521", ["s1521"]),
    ("１５－２１", ["s1521"]),
    ("15 21", ["s1521", "s124"]),
    ("starlink 21", ["s1521", "s124"]),
    ("Starlink 15-1", ["s151", "s1519"]),
    ("21 starlink", ["s1521", "s124"]),
    ("crew-9", ["crew9"]),
    ("crew9", ["crew9"]),
    ("crew 9", ["crew9", "rideshare"]),
    ("USSF 494", ["ussf494"]),
    ("ussf-494", ["ussf494"]),
    ("ussf494", ["ussf494"]),
    ("ussf", ["ussf494", "x37b"]),
    ("X-37B", ["x37b"]),
    ("x37b", ["x37b"]),
    ("ninth flight", ["starship9", "rideshare"]),
    ("9th", ["starship9", "rideshare"]),
    ("flight 9", ["starship9", "s1519", "s1521", "s151", "s124", "ussf494", "rideshare"]),
    ("flight nine", ["starship9", "s1519", "s1521", "s151", "s124", "ussf494", "rideshare"]),
    ("starship flight 9", ["starship9"]),
    ("starship 5", ["starship5"]),
    ("11th flight", ["roman"]),
    ("eleventh flight", ["roman"]),
    ("second flight", ["x37b"]),
    ("16th flight", ["s1519"]),
    ("one", ["oneweb"]),
    ("two", ["oneweb"]),
    ("three", ["s151"]),
    ("11", ["roman"]),
    ("mars", []),
    ("mar", ["roman"]),
    ("6-9", ["six98"]),
    ("6-69", ["six69"]),
    ("16-9", ["sixteen98"]),
    ("1-9", []),
    ("ÉUROPE", ["hera"]),
    ("ＮＡＳＡ", ["roman"]),
    ("starship's", ["starship9", "starship5", "starship16"]),
    ("starship’s", ["starship9", "starship5", "starship16"]),
    ("starship‘s", ["starship9", "starship5", "starship16"]),
    ("starshipʼs", ["starship9", "starship5", "starship16"]),
    ("starship", ["starship16", "starship9", "starship5"]),
    ("hera europe", ["hera"]),
    ("europe hera", ["hera"]),
    ("tarlink", []),
    ("flight", ["starship9", "starship5", "starship16", "flights", "s1519", "s1521", "s151", "s124", "ussf494", "x37b", "rideshare", "roman"]),
    ("flight 16", ["starship16", "s1519"]),
    ("drone ships", ["s1519", "s1521", "s151", "s124"]),
    ("landings", ["s124", "rideshare"]),
    ("crews", ["crew9", "rideshare"]),
    ("satellites", ["s1519", "s1521", "s151", "s124", "oneweb", "sixteen98"]),
    ("texas", ["flights", "starship9", "starship5"]),
    ("zzz", []),
  ]

  func testTheTableOfTypedTextAndTheVideosFoundInOrder() {
    for (typed, ids) in rows {
      XCTAssertEqual(search.results(for: typed)?.map(\.id), ids, "typed \(typed)")
    }
  }

  func testTextWithNoLetterOrNumberFindsNothingAtAll() {
    for typed in ["", "   ", "–", "---", "’", " ' - ' "] {
      XCTAssertNil(search.results(for: typed), "typed \(typed)")
    }
  }

  func testTheChunksAreSplitAtSpacesAndTheirPartsAtEverythingElse() {
    XCTAssertEqual(SearchWords.chunks(of: "Starlink 15-21"), [["starlink"], ["15", "21"]])
    XCTAssertEqual(SearchWords.chunks(of: "Starship’s  X-37B\nCrew–9"), [["starships"], ["x", "37b"], ["crew", "9"]])
  }

  func testTypedDigitsFitAnOrdinalWhileTheyAreStillTheStartOfItsNumber() {
    let list = VideoSearch(videos: [video("e", "Eleventh Test", ""), video("t", "Twelfth Test", "")])
    XCTAssertEqual(list.results(for: "1")?.map(\.id), ["e", "t"])
    XCTAssertEqual(list.results(for: "11")?.map(\.id), ["e"])
    XCTAssertEqual(list.results(for: "12")?.map(\.id), ["t"])
    XCTAssertEqual(list.results(for: "2")?.map(\.id), [])
  }

  func testBroadcastsComeBeforePostedVideosAndEachKindKeepsItsOrder() {
    let list = VideoSearch(videos: [
      video("clip-text", "A Look Back", "Starship", kind: .postedVideo), video("clip-title", "Starship", "", kind: .postedVideo),
      video("flight-text", "A Test Flight", "Starship"), video("flight-title", "Starship Flight 16", ""),
    ])
    XCTAssertEqual(list.results(for: "starship")?.map(\.id), ["flight-title", "flight-text", "clip-title", "clip-text"])
  }

  func testAVideoIsFoundOnceAndTheListKeepsTheOrderItWasGiven() {
    let list = VideoSearch(videos: [video("b", "Beta Test", "alpha"), video("a", "Alpha Test", "alpha alpha")])
    XCTAssertEqual(list.results(for: "alpha test")?.map(\.id), ["a", "b"])
  }
}
