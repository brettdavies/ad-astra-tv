import SwiftUI

/// The rule of every page that lays Watch Live over a list of stills: the list scrolls so that the still in focus is
/// never under the notice, and nothing moves when it is not covered.
@MainActor
final class NoticeCover {
  private static let gap: CGFloat = 16

  var offset: CGFloat = 0
  var scroll: (CGFloat) -> Void = { _ in }
  var notice: CGRect? { didSet { if notice != oldValue { settle() } } }
  private var still: (id: String, frame: CGRect)?
  private var wait: Task<Void, Never>?

  /// `frame` is the still as it is drawn, and nil when the still does not have focus.
  func note(_ id: String, frame: CGRect?) {
    if let frame {
      still = (id, frame)
      settle()
    } else if still?.id == id {
      still = nil
    }
  }

  /// Waits until both stand still, so that it does not fight the scroll that follows focus.
  private func settle() {
    wait?.cancel()
    wait = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(100))
      guard !Task.isCancelled, let self, let notice, let frame = still?.frame, frame.intersects(notice) else { return }
      scroll(max(0, offset - (notice.maxY + Self.gap - frame.minY)))
    }
  }
}

extension EnvironmentValues {
  @Entry var noticeCover: NoticeCover?
}

extension View {
  /// For the scroll view that holds the stills.
  func standsClear(of cover: NoticeCover, position: Binding<ScrollPosition>) -> some View {
    onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, new in cover.offset = new }
      .onAppear {
        cover.scroll = { y in
          withAnimation(.easeOut(duration: ReducedMotion.duration)) { position.wrappedValue.scrollTo(y: y) }
        }
      }
  }
}
