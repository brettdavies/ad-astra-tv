import XCTest

@MainActor
extension LaunchTogetherUITestCase {
  var sharedClockSays: String { sharedClock.value as? String ?? "" }

  var focusIsInTheRow: Bool {
    app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'add-' AND hasFocus == true")).count > 0
  }

  /// With four pictures a Down from the top row moves to the row below, so Down is pressed until the controls open.
  func openTheControls() {
    for _ in 0 ..< 4 where !controlsAreOpen {
      XCUIRemote.shared.press(.down)
      _ = wait(upTo: 2) { controlsAreOpen }
    }
    XCTAssertTrue(controlsAreOpen, "Down did not open the controls")
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not settle in the controls")
  }

  func closeTheControls() {
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(wait { !controlsAreOpen }, "Back did not close the controls")
  }

  var focusedIDs: [String] {
    app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).allElementsBoundByIndex.map(\.identifier)
  }

  /// Opens the controls if they are closed and moves focus along the row to the button that adds `id`.
  func focusInTheRow(_ id: String) {
    var trace = ["start \(focusedIDs) open=\(controlsAreOpen)"]
    openTheControls()
    trace.append("opened \(focusedIDs)")
    XCTAssertTrue(wait(upTo: 30) { element("add-\(id)").exists }, "the row lacks \(id): \(focusedIDs)")
    for _ in 0 ..< 2 where !focusIsInTheRow {
      XCUIRemote.shared.press(.up)
      _ = wait(upTo: 1) { focusIsInTheRow }
      trace.append("up \(focusedIDs)")
    }
    moveFocus(to: "add-\(id)", pressing: .right, upTo: 8)
    moveFocus(to: "add-\(id)", pressing: .left, upTo: 8)
    trace.append("end \(focusedIDs)")
    XCTAssertTrue(
      element("add-\(id)").hasFocus, "focus did not reach the button that adds \(id): \(trace.joined(separator: " > "))"
    )
  }

  /// Adds the recording `id` from the row and waits until `count` pictures have a clock again.
  func add(_ id: String, making count: Int) {
    focusInTheRow(id)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(upTo: 30) { clocks.count == count }, "\(id) was not added: \(clocks)")
    closeTheControls()
    XCTAssertTrue(wait(upTo: 30) { sharedClock.exists }, "the clock did not come back")
    XCTAssertTrue(wait(upTo: 30) { currentSpread(pictures: count) < 0.5 }, "the pictures did not meet at one clock: \(clocks)")
  }

  /// Next Moment, then the wait until every picture is within four seconds of `target`.
  func nextMoment(reaching target: Double) {
    openTheControls()
    focus("control-nextMoment")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { !controlsAreOpen }, "Next Moment left the controls open")
    XCTAssertTrue(
      wait(upTo: 30) { !clocks.isEmpty && clocks.values.allSatisfy { abs($0 - target) < 4 } },
      "Next Moment did not go to \(target): \(clocks)"
    )
  }

  func everyClock(isBetween low: Double, and high: Double) -> Bool {
    !clocks.isEmpty && clocks.values.allSatisfy { $0 > low && $0 < high }
  }

  /// The pictures' clocks within half a second of each other, read for up to 2 s. A run that fails names the gap at the
  /// first read, the gap at the last, and how long the clocks were watched.
  func waitForTheClocksToMeet(pictures count: Int) {
    let began = Date()
    var first: Double?
    var last = Double.infinity
    let met = wait(upTo: 2) {
      last = currentSpread(pictures: count)
      first = first ?? last
      return last < 0.5
    }
    let elapsed = Date().timeIntervalSince(began)
    XCTContext.runActivity(named: "clocks met: \(met), first read \(first ?? .infinity) s apart, after \(elapsed) s") { _ in }
    XCTAssertTrue(met, "the clocks stayed apart for \(elapsed) s: first \(first ?? .infinity) s apart, last \(last) s: \(clocks)")
  }

  func currentSpread(pictures count: Int) -> Double {
    let values = Array(clocks.values)
    guard values.count == count, let low = values.min(), let high = values.max() else { return .infinity }
    return high - low
  }

  /// The largest gap between any two of the clocks seen over `seconds`, and how many times they were read.
  func largestSpread(over seconds: Double, pictures count: Int) -> (gap: Double, reads: Int) {
    var largest = 0.0
    var reads = 0
    _ = wait(upTo: seconds) {
      let values = Array(clocks.values)
      if values.count == count, let low = values.min(), let high = values.max() {
        largest = max(largest, high - low)
        reads += 1
      }
      return false
    }
    return (largest, reads)
  }
}
