// OpenAIForFoundationModels
// SPDX-License-Identifier: Apache-2.0

import Foundation

@testable import OpenAICompatAPI

/// A fake ``HTTPTransport`` that records the request and replays a canned
/// response, so the client can be exercised without a network.
final class FakeTransport: HTTPTransport, @unchecked Sendable {
  let status: Int
  let body: Data
  let headers: [String: String]
  private(set) var lastRequest: URLRequest?

  init(status: Int = 200, body: Data, headers: [String: String] = [:]) {
    self.status = status
    self.body = body
    self.headers = headers
  }

  convenience init(status: Int = 200, body: String, headers: [String: String] = [:]) {
    self.init(status: status, body: Data(body.utf8), headers: headers)
  }

  private func response(for request: URLRequest) -> HTTPURLResponse {
    HTTPURLResponse(
      url: request.url!,
      statusCode: status,
      httpVersion: "HTTP/1.1",
      headerFields: headers
    )!
  }

  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    lastRequest = request
    return (body, response(for: request))
  }

  func bytes(
    for request: URLRequest
  ) async throws -> (AsyncThrowingStream<UInt8, Error>, URLResponse) {
    lastRequest = request
    let body = self.body
    let stream = AsyncThrowingStream<UInt8, Error> { continuation in
      for byte in body { continuation.yield(byte) }
      continuation.finish()
    }
    return (stream, response(for: request))
  }
}

/// Turns a string into the byte stream `SSEParser` consumes.
func byteStream(_ string: String) -> AsyncThrowingStream<UInt8, Error> {
  AsyncThrowingStream { continuation in
    for byte in Data(string.utf8) { continuation.yield(byte) }
    continuation.finish()
  }
}
