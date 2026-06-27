// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// Errors raised while building/encoding a request body.
package enum RequestError: Error, Sendable, Hashable {
  /// An `extraBody` key collided with a field the bridge already manages.
  case extraBodyKeyCollision(String)
}

/// Request body for `POST {baseURL}/chat/completions`.
///
/// `extraBody` carries provider-specific keys the typed surface doesn't model
/// (OpenRouter `plugins`/`provider`, xAI `search_parameters`, `seed`, …). It is
/// merged at the top level of the JSON body. A key that collides with a managed
/// field throws ``RequestError/extraBodyKeyCollision(_:)`` rather than silently
/// picking a winner; `model`, `messages`, `stream`, and `stream_options` can
/// never be set this way.
package struct ChatCompletionRequest: Sendable, Hashable {
  package var model: String
  package var messages: [ChatMessage]
  package var tools: [ToolDefinition]?
  package var toolChoice: ToolChoice?
  package var responseFormat: ResponseFormat?
  package var temperature: Double?
  package var topP: Double?
  package var maxTokens: Int?
  package var maxCompletionTokens: Int?
  /// `"low"` / `"medium"` / `"high"`.
  package var reasoningEffort: String?
  package var stream: Bool
  package var streamOptions: StreamOptions?
  package var extraBody: [String: JSONValue]

  package init(
    model: String,
    messages: [ChatMessage],
    tools: [ToolDefinition]? = nil,
    toolChoice: ToolChoice? = nil,
    responseFormat: ResponseFormat? = nil,
    temperature: Double? = nil,
    topP: Double? = nil,
    maxTokens: Int? = nil,
    maxCompletionTokens: Int? = nil,
    reasoningEffort: String? = nil,
    stream: Bool = false,
    streamOptions: StreamOptions? = nil,
    extraBody: [String: JSONValue] = [:]
  ) {
    self.model = model
    self.messages = messages
    self.tools = tools
    self.toolChoice = toolChoice
    self.responseFormat = responseFormat
    self.temperature = temperature
    self.topP = topP
    self.maxTokens = maxTokens
    self.maxCompletionTokens = maxCompletionTokens
    self.reasoningEffort = reasoningEffort
    self.stream = stream
    self.streamOptions = streamOptions
    self.extraBody = extraBody
  }

  package struct StreamOptions: Sendable, Hashable, Codable {
    package var includeUsage: Bool
    package init(includeUsage: Bool = true) { self.includeUsage = includeUsage }
    private enum CodingKeys: String, CodingKey { case includeUsage = "include_usage" }
  }
}

extension ChatCompletionRequest: Codable {
  /// Wire keys the bridge owns. `extraBody` may never set these four.
  static let managedKeys: Set<String> = ["model", "messages", "stream", "stream_options"]

  private struct DynamicKey: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }
    init(_ stringValue: String) { self.stringValue = stringValue }
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
  }

  package func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: DynamicKey.self)
    var written = Set<String>()
    func put(_ value: some Encodable, _ key: String) throws {
      try container.encode(value, forKey: DynamicKey(key))
      written.insert(key)
    }

    try put(model, "model")
    try put(messages, "messages")
    try put(stream, "stream")
    if let streamOptions { try put(streamOptions, "stream_options") }
    if let tools { try put(tools, "tools") }
    if let toolChoice { try put(toolChoice, "tool_choice") }
    if let responseFormat { try put(responseFormat, "response_format") }
    if let temperature { try put(temperature, "temperature") }
    if let topP { try put(topP, "top_p") }
    if let maxTokens { try put(maxTokens, "max_tokens") }
    if let maxCompletionTokens { try put(maxCompletionTokens, "max_completion_tokens") }
    if let reasoningEffort { try put(reasoningEffort, "reasoning_effort") }

    // Sorted for a stable wire order (prompt-cache friendliness).
    for (key, value) in extraBody.sorted(by: { $0.key < $1.key }) {
      guard !written.contains(key) else {
        throw RequestError.extraBodyKeyCollision(key)
      }
      try container.encode(value, forKey: DynamicKey(key))
      written.insert(key)
    }
  }

  package init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: DynamicKey.self)
    func get<T: Decodable>(_ key: String, _ type: T.Type = T.self) throws -> T? {
      try c.decodeIfPresent(T.self, forKey: DynamicKey(key))
    }
    model = try get("model") ?? ""
    messages = try get("messages") ?? []
    tools = try get("tools")
    toolChoice = try get("tool_choice")
    responseFormat = try get("response_format")
    temperature = try get("temperature")
    topP = try get("top_p")
    maxTokens = try get("max_tokens")
    maxCompletionTokens = try get("max_completion_tokens")
    reasoningEffort = try get("reasoning_effort")
    stream = try get("stream") ?? false
    streamOptions = try get("stream_options")

    let known: Set<String> = [
      "model", "messages", "tools", "tool_choice", "response_format", "temperature",
      "top_p", "max_tokens", "max_completion_tokens", "reasoning_effort", "stream",
      "stream_options",
    ]
    var extra: [String: JSONValue] = [:]
    for key in c.allKeys where !known.contains(key.stringValue) {
      extra[key.stringValue] = try c.decode(JSONValue.self, forKey: key)
    }
    extraBody = extra
  }
}
