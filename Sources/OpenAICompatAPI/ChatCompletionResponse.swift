// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// Response body for a non-streaming `POST /chat/completions`.
package struct ChatCompletionResponse: Sendable, Hashable, Codable {
  package var id: String?
  package var model: String?
  package var choices: [Choice]
  package var usage: Usage?

  package struct Choice: Sendable, Hashable, Codable {
    package var index: Int
    package var message: ChatMessage
    package var finishReason: String?
    private enum CodingKeys: String, CodingKey {
      case index, message
      case finishReason = "finish_reason"
    }
  }
}

/// Token counts. Every field is optional — many OpenAI-compatible providers
/// omit usage entirely or send only a subset. Unlike Anthropic, `promptTokens`
/// already includes any cached tokens, so no summation is needed.
package struct Usage: Sendable, Hashable, Codable {
  package var promptTokens: Int?
  package var completionTokens: Int?
  package var totalTokens: Int?
  package var promptTokensDetails: PromptDetails?
  package var completionTokensDetails: CompletionDetails?

  package struct PromptDetails: Sendable, Hashable, Codable {
    package var cachedTokens: Int?
    private enum CodingKeys: String, CodingKey { case cachedTokens = "cached_tokens" }
  }
  package struct CompletionDetails: Sendable, Hashable, Codable {
    package var reasoningTokens: Int?
    private enum CodingKeys: String, CodingKey { case reasoningTokens = "reasoning_tokens" }
  }

  private enum CodingKeys: String, CodingKey {
    case promptTokens = "prompt_tokens"
    case completionTokens = "completion_tokens"
    case totalTokens = "total_tokens"
    case promptTokensDetails = "prompt_tokens_details"
    case completionTokensDetails = "completion_tokens_details"
  }
}
