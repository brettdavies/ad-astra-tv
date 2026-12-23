import Foundation

public enum TroubleButton: Sendable, Equatable {
  case tryAgain, showAll

  public var title: String {
    switch self {
    case .tryAgain: "Try Again"
    case .showAll: "Show All"
    }
  }
}

public struct TroubleNotice: Sendable, Equatable {
  public let title: String
  public let message: String?
  public let button: TroubleButton?

  public init(title: String, message: String?, button: TroubleButton?) {
    self.title = title
    self.message = message
    self.button = button
  }
}

public enum TroubleRules {
  /// Offline outranks every empty-list message. A saved copy with trouble on the server looks as usual.
  public static func notice(for state: CatalogState, filters: VideoFilters, now: Date) -> TroubleNotice? {
    switch state {
    case .waiting:
      return nil
    case let .noConnection(saved):
      let words =
        saved == nil
          ? "Videos will appear when this Apple TV is back online."
          : "Videos will be ready to play when this Apple TV is back online."
      return TroubleNotice(title: "No Connection", message: words, button: .tryAgain)
    case .unavailable:
      return TroubleNotice(title: "Videos aren't available right now.", message: nil, button: .tryAgain)
    case let .ready(catalog, _):
      return emptyNotice(in: catalog, filters: filters, now: now)
    }
  }

  public static func dimsStills(in state: CatalogState) -> Bool {
    if case .noConnection(.some) = state { true } else { false }
  }

  public static func tabLine(filters: VideoFilters) -> String {
    filters.showsBroadcasts || filters.showsVideos ? nothingYet : "Broadcasts and Videos are both turned off."
  }

  private static let nothingYet = "Nothing to show yet."

  private static func emptyNotice(in catalog: Catalog, filters: VideoFilters, now: Date) -> TroubleNotice? {
    guard VideoList.videos(in: catalog, filters: filters, now: now).isEmpty else { return nil }
    let hasFilterOff = !filters.showsBroadcasts || !filters.showsVideos
    let wouldShowSomething = !VideoList.videos(in: catalog, filters: VideoFilters(), now: now).isEmpty
    guard hasFilterOff, wouldShowSomething else {
      return TroubleNotice(title: nothingYet, message: nil, button: nil)
    }
    return TroubleNotice(title: "Nothing to Show", message: filterWords(filters), button: .showAll)
  }

  private static func filterWords(_ filters: VideoFilters) -> String {
    switch (filters.showsBroadcasts, filters.showsVideos) {
    case (false, false): "Broadcasts and Videos are both turned off."
    case (false, true): "Broadcasts are turned off."
    default: "Videos are turned off."
    }
  }
}
