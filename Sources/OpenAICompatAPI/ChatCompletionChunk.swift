// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// One streamed `chat.completion.chunk`. The final usage-bearing chunk may have
/// an empty `choices` array.
package struct ChatCompletionChunk: Sendable, Hashable, Decodable {
  package var id: String?
  package var model: String?
  package var choices: [ChunkChoice]
  package var usage: Usage?
  /// Some providers inline an error here instead of an HTTP status.
  package var error: APIError?

  package init(
    id: String? = nil,
    model: String? = nil,
    choices: [ChunkChoice] = [],
    usage: Usage? = nil,
    error: APIError? = nil
  ) {
    self.id = id
    self.model = model
    self.choices = choices
    self.usage = usage
    self.error = error
  }

  private enum CodingKeys: String, CodingKey { case id, model, choices, usage, error }

  package init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decodeIfPresent(String.self, forKey: .id)
    model = try c.decodeIfPresent(String.self, forKey: .model)
    choices = try c.decodeIfPresent([ChunkChoice].self, forKey: .choices) ?? []
    usage = try c.decodeIfPresent(Usage.self, forKey: .usage)
    error = try c.decodeIfPresent(APIError.self, forKey: .error)
  }
}

package struct ChunkChoice: Sendable, Hashable, Decodable {
  package var index: Int
  package var delta: ChoiceDelta
  package var finishReason: String?

  private enum CodingKeys: String, CodingKey {
    case index, delta
    case finishReason = "finish_reason"
  }

  package init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    index = try c.decodeIfPresent(Int.self, forKey: .index) ?? 0
    delta = try c.decodeIfPresent(ChoiceDelta.self, forKey: .delta) ?? ChoiceDelta()
    finishReason = try c.decodeIfPresent(String.self, forKey: .finishReason)
  }
}

package struct ChoiceDelta: Sendable, Hashable, Decodable {
  package var role: String?
  package var content: String?
  /// DeepSeek / vLLM expose reasoning here.
  package var reasoningContent: String?
  /// OpenRouter / xAI expose reasoning here. Read whichever is present.
  package var reasoning: String?
  package var toolCalls: [ToolCallDelta]?

  package init(
    role: String? = nil,
    content: String? = nil,
    reasoningContent: String? = nil,
    reasoning: String? = nil,
    toolCalls: [ToolCallDelta]? = nil
  ) {
    self.role = role
    self.content = content
    self.reasoningContent = reasoningContent
    self.reasoning = reasoning
    self.toolCalls = toolCalls
  }

  /// Reasoning text from whichever field the provider used.
  package var reasoningText: String? { reasoningContent ?? reasoning }

  private enum CodingKeys: String, CodingKey {
    case role, content, reasoning
    case reasoningContent = "reasoning_content"
    case toolCalls = "tool_calls"
  }

  package init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    role = try c.decodeIfPresent(String.self, forKey: .role)
    content = try c.decodeIfPresent(String.self, forKey: .content)
    reasoningContent = try c.decodeIfPresent(String.self, forKey: .reasoningContent)
    // `reasoning` is documented as a string, but a few providers send an object
    // or null — tolerate by treating anything non-string as absent.
    reasoning = try? c.decodeIfPresent(String.self, forKey: .reasoning)
    toolCalls = try c.decodeIfPresent([ToolCallDelta].self, forKey: .toolCalls)
  }
}

/// A streamed tool-call fragment. `index` is the accumulation key; `id` and
/// `function.name` arrive on the first fragment for an index, `arguments`
/// streams as string pieces to concatenate.
package struct ToolCallDelta: Sendable, Hashable, Decodable {
  package var index: Int
  package var id: String?
  package var function: FunctionDelta?

  package struct FunctionDelta: Sendable, Hashable, Decodable {
    package var name: String?
    package var arguments: String?
  }

  package init(index: Int, id: String? = nil, function: FunctionDelta? = nil) {
    self.index = index
    self.id = id
    self.function = function
  }

  private enum CodingKeys: String, CodingKey { case index, id, function }

  package init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    index = try c.decodeIfPresent(Int.self, forKey: .index) ?? 0
    id = try c.decodeIfPresent(String.self, forKey: .id)
    function = try c.decodeIfPresent(FunctionDelta.self, forKey: .function)
  }
}
