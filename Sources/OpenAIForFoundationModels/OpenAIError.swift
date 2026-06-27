// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// Errors surfaced by the provider bridge that don't map onto a
/// ``LanguageModelError`` case. App developers can pattern-match on these to
/// drive product flows (key entry, fixing a bad request).
public enum OpenAIError: LocalizedError, Equatable, Sendable {
  /// No usable credential. Provide an API key via ``AuthMode/apiKey(_:)``, or,
  /// when using ``AuthMode/proxied(headers:)``, check that the proxy supplies
  /// authentication.
  case missingCredential
  /// An `extraBody` key collided with a field the bridge manages. Remove it
  /// from `extraBody` (it's set through the typed API) — the named key was the
  /// collision.
  case extraBodyKeyCollision(String)

  public var errorDescription: String? {
    switch self {
    case .missingCredential:
      "No credential. Provide an API key."
    case .extraBodyKeyCollision(let key):
      "extraBody key '\(key)' collides with a field the bridge manages."
    }
  }
}
