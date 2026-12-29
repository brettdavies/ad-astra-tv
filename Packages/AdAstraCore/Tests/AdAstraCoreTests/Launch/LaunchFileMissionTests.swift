@testable import AdAstraCore
import XCTest

final class LaunchFileMissionTests: XCTestCase {
  func testABadKeyInsideTheMissionDropsOnlyThatKey() throws {
    let mission: [String: Any] = [
      "photo": "photo-a",
      "vehicle": ["version": 3, "booster": "23", "ship": "43", "dragon": false],
      "booster": ["serial": "B1095", "flight": 0],
      "payload": ["27"],
      "launchSite": " Pad 4E,\nVandenberg, California ",
      "landingSite": "Of Course I Still Love You, drone ship",
    ]
    let file = try LaunchFile.decode(Fixture.launchJSON(["mission": mission]))
    XCTAssertEqual(
      file.mission,
      MissionDetails(
        photoID: "photo-a", vehicle: .init(booster: "23", ship: "43", dragon: false), boosterSerial: "B1095",
        launchSite: "Pad 4E, Vandenberg, California", landingSite: "Of Course I Still Love You, drone ship"
      )
    )
  }

  func testAMissionOfTheWrongTypeKeepsTheFile() throws {
    for mission: Any in ["soon", 3, [String](), NSNull()] {
      let file = try LaunchFile.decode(Fixture.launchJSON(["mission": mission]))
      XCTAssertNil(file.mission, "\(mission)")
    }
  }
}
