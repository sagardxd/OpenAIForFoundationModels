// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation

package struct Configuration: Sendable {
  package enum Auth: Sendable, Hashable {
    /// Sent as `Authorization: Bearer <key>`.
    case bearer(String)
    /// No credential. Use when the caller injects auth per-request via
    /// ``ChatClient/send(_:headers:)`` / ``ChatClient/stream(_:headers:)``
    /// (rotating bearer tokens), or when `baseURL` is a proxy that adds
    /// authentication server-side.
    case none
  }

  package var auth: Auth
  /// Provider root that already includes any version path segment the provider
  /// needs (e.g. `https://openrouter.ai/api/v1`). The client appends
  /// `chat/completions`.
  package var baseURL: URL

  package init(auth: Auth, baseURL: URL) {
    self.auth = auth
    self.baseURL = Self.normalize(baseURL)
  }

  /// Trims a trailing slash so `https://host/v1` and `https://host/v1/` both
  /// produce `https://host/v1/chat/completions`.
  static func normalize(_ url: URL) -> URL {
    var string = url.absoluteString
    while string.hasSuffix("/") { string.removeLast() }
    return URL(string: string) ?? url
  }
}
