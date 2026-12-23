extension GalleryFocus: Hashable {
  func hash(into hasher: inout Hasher) {
    hasher.combine(String(describing: self))
  }
}
