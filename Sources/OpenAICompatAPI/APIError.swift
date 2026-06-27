// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// Error envelope returned by an OpenAI-compatible API (both in HTTP error
/// bodies and, rarely, as an inline `error` field on a stream chunk).
///
/// `type` and `code` are loosely-typed strings rather than a closed enum:
/// providers in this ecosystem invent their own values, so the bridge's
/// `ErrorMapper` matches on them with sensible fallbacks instead of failing to
/// decode. `statusCode` and `requestID` are filled in by the client from the
/// HTTP response.
package struct APIError: Error, Sendable, Hashable, Codable {
  package var message: String
  /// e.g. `"invalid_request_error"`, `"insufficient_quota"`, `"server_error"`.
  package var type: String?
  /// e.g. `"context_length_exceeded"`, `"rate_limit_exceeded"`,
  /// `"invalid_api_key"`. Often `nil`.
  package var code: String?
  package var param: String?
  /// HTTP status, filled by the client (not part of the wire body).
  package var statusCode: Int?
  /// From the `x-request-id` / `openai-request-id` response header.
  package var requestID: String?
  /// Seconds from the `Retry-After` response header, when present.
  package var retryAfter: TimeInterval?

  package init(
    message: String,
    type: String? = nil,
    code: String? = nil,
    param: String? = nil,
    statusCode: Int? = nil,
    requestID: String? = nil,
    retryAfter: TimeInterval? = nil
  ) {
    self.message = message
    self.type = type
    self.code = code
    self.param = param
    self.statusCode = statusCode
    self.requestID = requestID
    self.retryAfter = retryAfter
  }

  private enum CodingKeys: String, CodingKey { case message, type, code, param }

  package init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    // Some providers send `code` as a number; tolerate both.
    message = try c.decodeIfPresent(String.self, forKey: .message) ?? "Unknown error"
    type = try c.decodeIfPresent(String.self, forKey: .type)
    if let codeString = try? c.decodeIfPresent(String.self, forKey: .code) {
      code = codeString
    } else if let codeNumber = try? c.decodeIfPresent(Int.self, forKey: .code) {
      code = String(codeNumber)
    } else {
      code = nil
    }
    param = try c.decodeIfPresent(String.self, forKey: .param)
    statusCode = nil
    requestID = nil
    retryAfter = nil
  }

  package func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(message, forKey: .message)
    try c.encodeIfPresent(type, forKey: .type)
    try c.encodeIfPresent(code, forKey: .code)
    try c.encodeIfPresent(param, forKey: .param)
  }
}

extension APIError: LocalizedError {
  package var errorDescription: String? {
    var parts: [String] = []
    if let type { parts.append(type) }
    if let code, code != type { parts.append(code) }
    let prefix = parts.isEmpty ? "" : "\(parts.joined(separator: "/")): "
    let suffix = requestID.map { " (request_id: \($0))" } ?? ""
    return prefix + message + suffix
  }
}

/// Top-level error body: `{ "error": { "message", "type", "code", "param" } }`.
struct APIErrorEnvelope: Decodable {
  var error: APIError
}
