import Foundation

public struct TroubleNotice: Sendable, Equatable {
  public let title: String
  public let message: String?
  public let offersTryAgain: Bool
  public let afterFailedTry: String?

  public init(title: String, message: String?, offersTryAgain: Bool = true, afterFailedTry: String? = nil) {
    self.title = title
    self.message = message
    self.offersTryAgain = offersTryAgain
    self.afterFailedTry = afterFailedTry
  }
}

public enum TroubleRules {
  public static let tryAgain = "Try Again"
  public static let couldNotCheck = "Couldn't check. Try again."

  /// Offline outranks every empty-list message. A saved copy with trouble on the server looks as usual.
  public static func notice(for state: CatalogState, now: Date) -> TroubleNotice? {
    switch state {
    case .waiting:
      return nil
    case let .noConnection(saved):
      let words =
        saved == nil
          ? "Videos will appear when this Apple TV is back online."
          : "Videos will be ready to play when this Apple TV is back online."
      return TroubleNotice(
        title: "No Connection", message: words, afterFailedTry: "Checked again. Still offline."
      )
    case .unavailable:
      return TroubleNotice(
        title: "Videos aren't available right now.", message: nil,
        afterFailedTry: "Checked again. Still unavailable."
      )
    case let .ready(catalog, freshness):
      return emptyNotice(in: catalog, isFresh: freshness == .fresh, now: now)
    }
  }

  public static func dimsStills(in state: CatalogState) -> Bool {
    if case .noConnection(.some) = state { true } else { false }
  }

  public static let nothingYet = "Nothing to show yet."

  private static func emptyNotice(in catalog: Catalog, isFresh: Bool, now: Date) -> TroubleNotice? {
    guard VideoList.videos(in: catalog, now: now).isEmpty else { return nil }
    return TroubleNotice(
      title: "No Videos Yet", message: "The list is empty right now. Try again in a few minutes.",
      afterFailedTry: isFresh ? "Checked again. Still empty." : couldNotCheck
    )
  }
}
