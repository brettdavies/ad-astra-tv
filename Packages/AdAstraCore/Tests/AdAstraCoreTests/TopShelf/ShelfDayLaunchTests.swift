@testable import AdAstraCore
import XCTest

final class ShelfDayLaunchTests: XCTestCase {
  typealias Shelf = ShelfFixture

  private func dayOnly(_ calendar: Calendar) -> ShelfItem? {
    let catalog = Shelf.catalog(launches: [Shelf.launch("next", at: "2026-12-28T01:48:00Z", precision: .day)])
    return Shelf.items(catalog, calendar: calendar).first
  }

  func testADayOnlyLaunchShowsNoTime() {
    XCTAssertEqual(dayOnly(NextFixture.calendar("America/Chicago"))?.contextTitle, "Next Launch, December 27")
    XCTAssertEqual(dayOnly(NextFixture.calendar("Asia/Tokyo"))?.contextTitle, "Next Launch, December 28")
  }

  func testADayOnlyLaunchExpiresAtTheEndOfItsDayInTheViewersCalendar() {
    XCTAssertEqual(dayOnly(NextFixture.calendar("America/Chicago"))?.expiration, Fixture.date("2026-12-28T06:00:00Z"))
    XCTAssertEqual(dayOnly(NextFixture.calendar("Asia/Tokyo"))?.expiration, Fixture.date("2026-12-28T15:00:00Z"))
  }

  func testADayOnlyLaunchIsStillShownLaterOnItsOwnDay() {
    let catalog = Shelf.catalog(launches: [Shelf.launch("next", at: "2026-12-23T07:00:00Z", precision: .day)])
    let items = Shelf.items(catalog, calendar: NextFixture.calendar("America/Chicago"))
    XCTAssertEqual(items.map(\.identifier), ["launch-next"])
    XCTAssertEqual(items[0].expiration, Fixture.date("2026-12-24T06:00:00Z"))
  }
}
