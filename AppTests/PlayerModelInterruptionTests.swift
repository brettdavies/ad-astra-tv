import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import AVKit
import Observation
import SwiftUI
import UIKit
import XCTest

@MainActor
final class PlayerModelInterruptionTests: XCTestCase {
  private func interrupt(_ center: NotificationCenter, _ type: AVAudioSession.InterruptionType, resume: Bool = false) {
    center.post(
      name: AVAudioSession.interruptionNotification, object: nil,
      userInfo: [
        AVAudioSessionInterruptionTypeKey: type.rawValue,
        AVAudioSessionInterruptionOptionKey: resume ? AVAudioSession.InterruptionOptions.shouldResume.rawValue : 0,
      ]
    )
  }

  func testGoingToTheBackgroundDuringAnInterruptionIsNotUndoneWhenItEnds() async throws {
    let center = NotificationCenter()
    let fixture = try PlayerFixture.make(session: PlaybackSession(center: center), test: self)
    fixture.model.start()
    XCTAssertEqual(fixture.player.state, .playing)

    interrupt(center, .began)
    try await Task.sleep(for: .milliseconds(100))
    fixture.model.scenePhaseChanged(.background)
    interrupt(center, .ended, resume: true)
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(fixture.player.state, .paused, "going to the background was undone when the interruption ended")
  }

  func testAnInterruptionThatEndsWithoutTheSystemsSayClearsTheRequestToPlay() async throws {
    let center = NotificationCenter()
    let fixture = try PlayerFixture.make(session: PlaybackSession(center: center), test: self)
    fixture.model.start()
    XCTAssertTrue(fixture.player.wantsToPlay)

    interrupt(center, .began)
    fixture.player.state = .paused
    try await Task.sleep(for: .milliseconds(100))
    interrupt(center, .ended)
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(fixture.player.state, .paused)
    XCTAssertFalse(fixture.player.wantsToPlay, "the player still wanted to play after the system declined")
  }

  func testAnInterruptionThatEndsWithoutTheSystemsSayLeavesAVideoTheViewerRestarted() async throws {
    let center = NotificationCenter()
    let fixture = try PlayerFixture.make(session: PlaybackSession(center: center), test: self)
    fixture.model.start()

    interrupt(center, .began)
    fixture.player.state = .paused
    try await Task.sleep(for: .milliseconds(100))
    fixture.player.play()
    interrupt(center, .ended)
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(fixture.player.state, .playing, "a video the viewer restarted during the interruption was paused")
  }

  func testAnInterruptionResumesAPlayingVideoAndLeavesAPausedOneAlone() async throws {
    let center = NotificationCenter()
    let fixture = try PlayerFixture.make(session: PlaybackSession(center: center), test: self)
    fixture.model.start()
    XCTAssertEqual(fixture.player.state, .playing)

    fixture.player.state = .paused
    interrupt(center, .began)
    try await Task.sleep(for: .milliseconds(100))
    interrupt(center, .ended, resume: true)
    let resumed = await waitUntil { fixture.player.state == .playing }
    XCTAssertTrue(resumed, "a playing video was not resumed")

    fixture.player.pause()
    interrupt(center, .began)
    try await Task.sleep(for: .milliseconds(100))
    interrupt(center, .ended, resume: true)
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(fixture.player.state, .paused, "a video the viewer paused started playing")
  }
}
