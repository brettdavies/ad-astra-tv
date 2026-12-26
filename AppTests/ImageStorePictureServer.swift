import Foundation
import Network
import os

final class PictureServer: Sendable {
  let url: URL
  private let listener: NWListener
  private let served: OSAllocatedUnfairLock<Int>

  var requests: Int { served.withLock { $0 } }

  init(serving body: Data, answers: Bool = true) async throws {
    let counter = OSAllocatedUnfairLock(initialState: 0)
    let parameters = NWParameters.tcp
    parameters.requiredInterfaceType = .loopback
    let listener = try NWListener(using: parameters)
    listener.newConnectionHandler = { connection in
      connection.start(queue: .global())
      guard answers else { return }
      connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { request, _, _, _ in
        guard request != nil else { return connection.cancel() }
        counter.withLock { $0 += 1 }
        let head = [
          "HTTP/1.1 200 OK",
          "Content-Type: image/png",
          "Cache-Control: max-age=86400",
          "Date: \(Date.now.formatted(.http))",
          "Content-Length: \(body.count)",
          "Connection: close",
          "", "",
        ].joined(separator: "\r\n")
        connection.send(
          content: Data(head.utf8) + body,
          contentContext: .finalMessage,
          isComplete: true,
          completion: .contentProcessed { _ in connection.cancel() }
        )
      }
    }
    let port: NWEndpoint.Port = try await withCheckedThrowingContinuation { continuation in
      listener.stateUpdateHandler = { state in
        switch state {
        case .ready:
          listener.stateUpdateHandler = nil
          continuation.resume(returning: listener.port ?? 0)
        case let .failed(error):
          listener.stateUpdateHandler = nil
          continuation.resume(throwing: error)
        default:
          break
        }
      }
      listener.start(queue: .global())
    }
    self.listener = listener
    served = counter
    url = URL(string: "http://127.0.0.1:\(port.rawValue)/picture.png")!
  }

  func stop() {
    listener.cancel()
  }
}
