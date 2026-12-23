import Accessibility
import Foundation

@MainActor
enum Announcer {
  static func post(_ words: String) {
    var announcement = AttributedString(words)
    announcement[AttributeScopes.AccessibilityAttributes.AnnouncementPriorityAttribute.self] = .high
    AccessibilityNotification.Announcement(announcement).post()
  }
}
