import AdAstraCore
import ImageIO
import UIKit

@MainActor
final class ImageStore {
  static let shared = ImageStore(
    cacheDirectory: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
      .appending(path: "Pictures", directoryHint: .isDirectory)
  )

  nonisolated static let maxBytes = 20 * 1024 * 1024

  var isOffline = false
  let cache: URLCache
  private let session: URLSession

  init(cacheDirectory: URL, protocolClasses: [AnyClass] = []) {
    cache = URLCache(
      memoryCapacity: 20 * 1024 * 1024,
      diskCapacity: 300 * 1024 * 1024,
      directory: cacheDirectory
    )
    let configuration = URLSessionConfiguration.default
    configuration.urlCache = cache
    configuration.timeoutIntervalForRequest = 10
    if !protocolClasses.isEmpty { configuration.protocolClasses = protocolClasses }
    session = URLSession(configuration: configuration)
  }

  func image(at url: URL, maxPixelSize: Int) async -> UIImage? {
    guard let data = await data(at: url) else { return nil }
    return await Task.detached(priority: .userInitiated) {
      PictureDecoder.image(from: data, maxPixelSize: maxPixelSize)
    }.value
  }

  func tint(at url: URL) async -> FootageTint {
    guard let data = await data(at: url) else { return .fallback }
    return await Task.detached(priority: .utility) { PictureDecoder.tint(from: data) }.value
  }

  private func data(at url: URL) async -> Data? {
    let first = await fetch(url, policy: isOffline ? .returnCacheDataDontLoad : .returnCacheDataElseLoad)
    guard case .refused = first, !isOffline else { return first.data }
    return await fetch(url, policy: .reloadIgnoringLocalCacheData).data
  }

  private func fetch(_ url: URL, policy: URLRequest.CachePolicy) async -> Answer {
    var request = URLRequest(url: url)
    request.cachePolicy = policy
    return await Self.read(request, with: session)
  }

  @concurrent
  private nonisolated static func read(_ request: URLRequest, with session: URLSession) async -> Answer {
    guard let (bytes, response) = try? await session.bytes(for: request, delegate: RedirectGuard())
    else { return .unreachable }
    defer { bytes.task.cancel() }
    if let http = response as? HTTPURLResponse {
      if http.statusCode != 200 { return .refused }
      // URLSession unpacks a compressed body faster than it is read, so the byte limit cannot bound its memory.
      if let encoding = http.value(forHTTPHeaderField: "Content-Encoding"), encoding.lowercased() != "identity" {
        return .blocked
      }
    }
    guard response.expectedContentLength <= Int64(maxBytes) else { return .blocked }
    var data = Data()
    data.reserveCapacity(Int(max(response.expectedContentLength, 0)))
    do {
      for try await byte in bytes {
        data.append(byte)
        if data.count > maxBytes { return .blocked }
      }
    } catch {
      return .unreachable
    }
    return .data(data)
  }

  private enum Answer {
    case data(Data)
    case refused
    case blocked
    case unreachable

    var data: Data? {
      if case let .data(data) = self { data } else { nil }
    }
  }
}

enum PictureDecoder {
  static func image(from data: Data, maxPixelSize: Int) -> UIImage? {
    thumbnail(from: data, maxPixelSize: maxPixelSize).map { UIImage(cgImage: $0) }
  }

  static func tint(from data: Data) -> FootageTint {
    guard let small = thumbnail(from: data, maxPixelSize: 16),
          let tint = average(of: small)
    else { return .fallback }
    return tint
  }

  private static func thumbnail(from data: Data, maxPixelSize: Int) -> CGImage? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
    ]
    return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
  }

  private static func average(of image: CGImage) -> FootageTint? {
    guard
      let context = CGContext(
        data: nil,
        width: 1,
        height: 1,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      ),
      let pixels = context.data?.assumingMemoryBound(to: UInt8.self)
    else { return nil }
    context.interpolationQuality = .medium
    context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    return FootageTint(averaging: Double(pixels[0]) / 255, Double(pixels[1]) / 255, Double(pixels[2]) / 255)
  }
}
