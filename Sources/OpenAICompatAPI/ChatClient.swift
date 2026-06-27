// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// Thin HTTP client for an OpenAI-compatible `POST {baseURL}/chat/completions`.
package struct ChatClient: Sendable {
  package let configuration: Configuration
  private let transport: any HTTPTransport

  /// Production initializer — talks to the API over `URLSession`.
  package init(configuration: Configuration, session: URLSession = .shared) {
    self.init(configuration: configuration, transport: URLSessionTransport(session: session))
  }

  /// Inject a transport. Production passes ``URLSessionTransport``; tests pass
  /// a fake so the client can be exercised without a network.
  package init(configuration: Configuration, transport: any HTTPTransport) {
    self.configuration = configuration
    self.transport = transport
  }

  // MARK: - Non-streaming

  /// - Parameter headers: Additional headers for this request, merged over the
  ///   configuration's defaults. Use for rotating credentials (`Authorization`)
  ///   or proxy headers.
  package func send(
    _ request: ChatCompletionRequest,
    headers: [String: String] = [:]
  ) async throws -> ChatCompletionResponse {
    var req = request
    req.stream = false
    req.streamOptions = nil
    let (data, response) = try await transport.data(for: urlRequest(for: req, headers: headers))
    try Self.check(response, body: data)
    return try JSONDecoder().decode(ChatCompletionResponse.self, from: data)
  }

  // MARK: - Streaming

  /// Streams the response as it generates. HTTP error statuses and inline
  /// stream errors both surface by throwing ``APIError`` from the stream.
  /// `headers` behaves as in ``send(_:headers:)``.
  package func stream(
    _ request: ChatCompletionRequest,
    headers: [String: String] = [:]
  ) -> AsyncThrowingStream<ChatCompletionChunk, Error> {
    AsyncThrowingStream { continuation in
      let task = Task {
        do {
          var req = request
          req.stream = true
          // Usage is only reported when explicitly requested.
          if req.streamOptions == nil {
            req.streamOptions = .init(includeUsage: true)
          }
          let (bytes, response) = try await transport.bytes(
            for: urlRequest(for: req, headers: headers)
          )
          if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            // Error responses arrive as a JSON (or HTML) body, not SSE.
            var body = Data()
            for try await byte in bytes { body.append(byte) }
            try Self.check(response, body: body)
          }
          for try await event in SSEParser.events(from: bytes) {
            continuation.yield(event)
          }
          continuation.finish()
        } catch {
          continuation.finish(throwing: error)
        }
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }

  /// Convenience over ``stream(_:headers:)``: yields the accumulated text after
  /// each delta — snapshots of the full text so far, not increments.
  package func streamText(
    _ request: ChatCompletionRequest,
    headers: [String: String] = [:]
  ) -> AsyncThrowingStream<String, Error> {
    AsyncThrowingStream { continuation in
      let task = Task {
        do {
          var acc = ""
          for try await chunk in stream(request, headers: headers) {
            if let text = chunk.choices.first(where: { $0.index == 0 })?.delta.content {
              acc += text
              continuation.yield(acc)
            }
          }
          continuation.finish()
        } catch {
          continuation.finish(throwing: error)
        }
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }

  // MARK: - Request building

  private func urlRequest(
    for body: ChatCompletionRequest,
    headers: [String: String]
  ) throws -> URLRequest {
    var req = URLRequest(url: configuration.baseURL.appending(path: "chat/completions"))
    req.httpMethod = "POST"
    req.setValue("application/json", forHTTPHeaderField: "content-type")
    req.setValue(Telemetry.userAgent, forHTTPHeaderField: "User-Agent")
    switch configuration.auth {
    case .bearer(let key):
      req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
    case .none:
      break
    }
    for (key, value) in headers {
      req.setValue(value, forHTTPHeaderField: key)
    }
    let encoder = JSONEncoder()
    // Sorted keys for cache stability; unescaped slashes keep data: URLs readable.
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    req.httpBody = try encoder.encode(body)
    return req
  }

  private static func check(_ response: URLResponse, body: Data) throws {
    guard let http = response as? HTTPURLResponse else { return }
    guard http.statusCode >= 400 else { return }
    let requestID =
      http.value(forHTTPHeaderField: "x-request-id")
      ?? http.value(forHTTPHeaderField: "openai-request-id")
    let retryAfter = http.value(forHTTPHeaderField: "retry-after").flatMap(TimeInterval.init)
    if let envelope = try? JSONDecoder().decode(APIErrorEnvelope.self, from: body) {
      var err = envelope.error
      err.statusCode = http.statusCode
      err.requestID = requestID
      err.retryAfter = retryAfter
      throw err
    }
    // Cap the body excerpt so unexpected error pages (often HTML from proxies)
    // can't flood logs via errorDescription.
    let maxBodyExcerpt = 512
    var excerpt = String(decoding: body.prefix(maxBodyExcerpt), as: UTF8.self)
    if body.count > maxBodyExcerpt {
      excerpt += "… [truncated, \(body.count) bytes total]"
    }
    throw APIError(
      message: "HTTP \(http.statusCode): \(excerpt)",
      type: "http_error",
      statusCode: http.statusCode,
      requestID: requestID,
      retryAfter: retryAfter
    )
  }
}
