// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation
import FoundationModels
import OpenAICompatAPI

/// Maps Chat Completions failures onto the framework's typed errors so app
/// developers can pattern-match on well-known cases.
enum ErrorMapper {
  static func map(_ error: any Error) -> any Error {
    if let request = error as? RequestError {
      switch request {
      case .extraBodyKeyCollision(let key):
        return OpenAIError.extraBodyKeyCollision(key)
      }
    }
    if let api = error as? APIError {
      return map(api)
    }
    if let url = error as? URLError, url.code == .timedOut {
      return LanguageModelError.timeout(.init(debugDescription: url.localizedDescription))
    }
    if let image = error as? OpenAIImage.Error {
      return LanguageModelError.unsupportedTranscriptContent(
        .init(
          unsupportedContent: [],
          debugDescription: image.errorDescription ?? "Image could not be prepared for upload."
        )
      )
    }
    return error
  }

  static func map(_ error: APIError) -> any Error {
    let detail = error.requestID.map { "\(error.message) (request_id: \($0))" } ?? error.message
    let status = error.statusCode
    let code = error.code?.lowercased()
    let type = error.type?.lowercased()
    let message = error.message.lowercased()

    if status == 429 || code == "rate_limit_exceeded" || type == "rate_limit_error" {
      // Honor Retry-After when the provider sent it; otherwise leave the reset
      // date open and let callers pick their own backoff.
      let reset = error.retryAfter.map { Date(timeIntervalSinceNow: $0) }
      return LanguageModelError.rateLimited(.init(resetDate: reset, debugDescription: detail))
    }
    if code == "context_length_exceeded"
      || message.contains("context length")
      || message.contains("maximum context")
      || message.contains("reduce the length")
    {
      // The API reports neither the window nor the prompt's token count.
      return LanguageModelError.contextSizeExceeded(
        .init(contextSize: 0, tokenCount: 0, debugDescription: detail)
      )
    }
    if status == 401 || status == 403
      || code == "invalid_api_key"
      || type == "authentication_error"
    {
      return OpenAIError.missingCredential
    }
    // No honest framework-error equivalent — surface the API error itself.
    return error
  }
}
