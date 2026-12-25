import Foundation

struct SearchWord: Sendable, Equatable {
  let text: String
  let ordinal: Int?
}

private struct TypedPart {
  let text: String
  let isDigits: Bool
  let ordinal: Int?
  let number: Int?
  let singular: String?

  init(_ text: String) {
    self.text = text
    isDigits = text.allSatisfy { $0.isASCII && $0.isNumber }
    ordinal = SearchNumbers.ordinal(of: text)
    number = SearchNumbers.cardinalWords[text]
    singular = text.count >= 4 && text.hasSuffix("s") && text.allSatisfy(\.isLetter) ? String(text.dropLast()) : nil
  }

  func fits(_ word: SearchWord, whole: Bool) -> Bool {
    if whole ? word.text == text : word.text.hasPrefix(text) { return true }
    if isDigits, let wordOrdinal = word.ordinal {
      let digits = String(wordOrdinal)
      if whole ? digits == text : digits.hasPrefix(text) { return true }
    }
    if let ordinal, word.ordinal == ordinal { return true }
    if let number, word.text == String(number) || word.ordinal == number { return true }
    return !whole && word.text == singular
  }
}

private enum SearchNumbers {
  static let ordinalWords: [String: Int] = Dictionary(
    uniqueKeysWithValues: [
      "first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth", "eleventh",
      "twelfth", "thirteenth", "fourteenth", "fifteenth", "sixteenth", "seventeenth", "eighteenth", "nineteenth",
      "twentieth",
    ].enumerated().map { ($1, $0 + 1) }
  )

  /// "one" and "two" are left out: read as numbers they found videos for any 1 or 2 in a name.
  static let cardinalWords: [String: Int] = Dictionary(
    uniqueKeysWithValues: [
      "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen",
      "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty",
    ].enumerated().map { ($1, $0 + 3) }
  )

  static let ordinalSuffixes = ["st", "nd", "rd", "th"]

  static func ordinal(of part: String) -> Int? {
    if let number = ordinalWords[part] { return number }
    guard let suffix = ordinalSuffixes.first(where: part.hasSuffix) else { return nil }
    let digits = part.dropLast(suffix.count)
    return digits.allSatisfy { $0.isASCII && $0.isNumber } ? Int(digits) : nil
  }
}

struct SearchWords: Sendable, Equatable {
  let words: [SearchWord]
  let joined: [String]

  init(_ text: String) {
    let chunks = Self.chunks(of: text)
    words = chunks.flatMap(\.self).map { SearchWord(text: $0, ordinal: SearchNumbers.ordinal(of: $0)) }
    joined = chunks.filter { $0.count >= 2 }.map { $0.joined() }
  }

  static func chunks(of text: String) -> [[String]] {
    let folded = text
      .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
      .filter { !"'’‘ʼ".contains($0) }
    return folded.components(separatedBy: .whitespacesAndNewlines)
      .map { $0.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty } }
      .filter { !$0.isEmpty }
  }

  func holds(_ chunk: [String], whole: Bool) -> Bool {
    let parts = chunk.map(TypedPart.init)
    guard let first = parts.first else { return false }
    if parts.count == 1 {
      return words.contains { first.fits($0, whole: whole) } || !whole && joined.contains { $0.hasPrefix(first.text) }
    }
    guard words.count >= parts.count else { return false }
    return (0 ... words.count - parts.count).contains { start in
      parts.indices.allSatisfy { parts[$0].fits(words[start + $0], whole: whole || $0 < parts.count - 1) }
    }
  }
}
