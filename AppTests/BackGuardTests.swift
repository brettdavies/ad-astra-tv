@testable import AdAstraTV
import UIKit
import XCTest

final class BackGuardTests: XCTestCase {
  private func verdict(
    _ focus: BackGuardRule.Focus, barShown: Bool = false, covered: Bool = false, fromMultiview: Bool = false,
    pictureShown: Bool = false
  ) -> BackGuardRule.Verdict {
    BackGuardRule.verdict(
      focus: focus, barShown: barShown, covered: covered, fromMultiview: fromMultiview, pictureShown: pictureShown
    )
  }

  func testBackStaysWithAnyItemThatCanAnswerItAndOtherwiseIsUsedUpOrLeaves() {
    for barShown in [true, false] {
      XCTAssertEqual(verdict(.controller, barShown: barShown), .pass)
    }
    for focus in [BackGuardRule.Focus.none, .hosted] {
      XCTAssertEqual(verdict(focus, barShown: true), .absorb)
      XCTAssertEqual(verdict(focus, barShown: false), .leave)
    }
  }

  func testBackWithACoverUpAndNothingInFocusLeavesThePlayer() {
    XCTAssertEqual(verdict(.none, covered: true), .leave)
  }

  func testBackWithACoverUpAndAnItemInFocusGoesToThatItem() {
    for focus in [BackGuardRule.Focus.hosted, .controller] {
      XCTAssertEqual(verdict(focus, covered: true), .pass, "\(focus)")
    }
  }

  func testBackInAPlayerOpenedFromMultiviewGoesToTheItemInFocusWhateverTheFocus() {
    for focus in [BackGuardRule.Focus.none, .hosted, .controller] {
      for barShown in [true, false] {
        for covered in [true, false] {
          XCTAssertEqual(
            verdict(focus, barShown: barShown, covered: covered, fromMultiview: true), .pass,
            "\(focus) bar \(barShown) cover \(covered)"
          )
        }
      }
    }
  }

  func testBackWhileTheOpeningPictureIsUpLeavesThePlayerAndOnlyAControllerAnswersItself() {
    for focus in [BackGuardRule.Focus.none, .hosted] {
      for barShown in [true, false] {
        XCTAssertEqual(verdict(focus, barShown: barShown, pictureShown: true), .leave, "\(focus) bar \(barShown)")
      }
    }
    XCTAssertEqual(verdict(.controller, pictureShown: true), .pass)
  }

  func testBackInAPlayerOpenedFromMultiviewStaysUnchangedUnderThePicture() {
    for focus in [BackGuardRule.Focus.none, .hosted, .controller] {
      XCTAssertEqual(verdict(focus, fromMultiview: true, pictureShown: true), .pass, "\(focus)")
    }
  }

  @MainActor
  func testFocusClassFollowsTheControllerThatOwnsTheItem() {
    let root = UIViewController()
    let child = UIViewController()
    root.addChild(child)
    root.view.addSubview(child.view)
    child.didMove(toParent: root)
    let underRoot = UIView()
    root.view.addSubview(underRoot)
    let underChild = UIView()
    child.view.addSubview(underChild)

    XCTAssertEqual(BackGuardRule.focus(of: nil, root: root), .none)
    XCTAssertEqual(BackGuardRule.focus(of: underRoot, root: root), .hosted)
    XCTAssertEqual(BackGuardRule.focus(of: underChild, root: root), .controller)

    let page = UIViewController()
    let stack = UINavigationController(rootViewController: page)
    root.addChild(stack)
    root.view.addSubview(stack.view)
    stack.view.layoutIfNeeded()
    let onPage = UIView()
    page.view.addSubview(onPage)
    XCTAssertEqual(BackGuardRule.focus(of: onPage, root: root), .hosted)
    XCTAssertEqual(BackGuardRule.focus(of: onPage, root: child), .controller)
  }

  @MainActor
  func testTheRecognizerLeavesThePlayerWhenBackComesWhileTheOpeningPictureIsUp() throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    let recognizer = BackGuard.Recognizer(player: fixture.model)
    recognizer.pictureShown = { true }
    recognizer.pressesBegan([], with: UIPressesEvent())
    XCTAssertEqual(fixture.model.leaveRequests, 1)
  }
}
