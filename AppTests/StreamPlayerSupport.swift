import AdAstraTestSupport
import XCTest

@MainActor
extension XCTestCase {
  func silentSound(seconds: Int = 60) throws -> URL {
    let rate = 8000
    let byteCount = seconds * rate * 2
    var data = Data()
    func append(_ text: String) { data.append(Data(text.utf8)) }
    func append(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
    func append(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
    append("RIFF")
    append(UInt32(36 + byteCount))
    append("WAVEfmt ")
    append(UInt32(16))
    append(UInt16(1))
    append(UInt16(1))
    append(UInt32(rate))
    append(UInt32(rate * 2))
    append(UInt16(2))
    append(UInt16(16))
    append("data")
    append(UInt32(byteCount))
    data.append(Data(count: byteCount))
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).wav")
    try data.write(to: url)
    addTeardownBlock { try? FileManager.default.removeItem(at: url) }
    return url
  }
}

@MainActor
func eventually(rounds: Int = 5, _ condition: @MainActor () -> Bool) async -> Bool {
  for _ in 0 ..< rounds where await waitUntil(condition) { return true }
  return false
}
