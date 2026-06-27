// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// A single message in a Chat Completions `messages` array.
///
/// OpenAI's shape is flatter than Anthropic's: the role lives on the message,
/// `content` is either a bare string or an array of typed parts, and tool calls
/// / tool results are sibling fields rather than content blocks.
package struct ChatMessage: Sendable, Hashable, Codable {
  package enum Role: String, Sendable, Hashable, Codable {
    case system, developer, user, assistant, tool
  }

  package var role: Role
  package var content: MessageContent?
  /// Assistant messages that call tools. `content` is then usually `nil`.
  package var toolCalls: [ToolCall]?
  /// Set on `tool` messages — the id of the call this result answers.
  package var toolCallID: String?
  /// Optional function name; some providers want it on `tool` messages.
  package var name: String?

  package init(
    role: Role,
    content: MessageContent? = nil,
    toolCalls: [ToolCall]? = nil,
    toolCallID: String? = nil,
    name: String? = nil
  ) {
    self.role = role
    self.content = content
    self.toolCalls = toolCalls
    self.toolCallID = toolCallID
    self.name = name
  }

  package static func system(_ text: String) -> ChatMessage {
    .init(role: .system, content: .text(text))
  }
  package static func user(_ text: String) -> ChatMessage {
    .init(role: .user, content: .text(text))
  }
  package static func assistant(_ text: String) -> ChatMessage {
    .init(role: .assistant, content: .text(text))
  }

  private enum CodingKeys: String, CodingKey {
    case role, content, name
    case toolCalls = "tool_calls"
    case toolCallID = "tool_call_id"
  }
}

/// `content` is either a string or an array of parts. A `nil`/absent content is
/// valid (assistant tool-call messages carry `content: null`).
package enum MessageContent: Sendable, Hashable, Codable {
  case text(String)
  case parts([ContentPart])

  package init(from decoder: Decoder) throws {
    let c = try decoder.singleValueContainer()
    if let string = try? c.decode(String.self) {
      self = .text(string)
    } else {
      self = .parts(try c.decode([ContentPart].self))
    }
  }

  package func encode(to encoder: Encoder) throws {
    var c = encoder.singleValueContainer()
    switch self {
    case .text(let string): try c.encode(string)
    case .parts(let parts): try c.encode(parts)
    }
  }
}

/// One element of a multi-part `content` array.
package enum ContentPart: Sendable, Hashable, Codable {
  case text(String)
  case imageURL(url: String, detail: String?)

  private enum CodingKeys: String, CodingKey {
    case type, text
    case imageURL = "image_url"
  }
  private struct ImageURL: Codable, Hashable { var url: String; var detail: String? }

  package init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    switch try c.decode(String.self, forKey: .type) {
    case "text":
      self = .text(try c.decode(String.self, forKey: .text))
    case "image_url":
      let image = try c.decode(ImageURL.self, forKey: .imageURL)
      self = .imageURL(url: image.url, detail: image.detail)
    case let other:
      throw DecodingError.dataCorruptedError(
        forKey: .type,
        in: c,
        debugDescription: "Unknown content part '\(other)'"
      )
    }
  }

  package func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .text(let text):
      try c.encode("text", forKey: .type)
      try c.encode(text, forKey: .text)
    case .imageURL(let url, let detail):
      try c.encode("image_url", forKey: .type)
      try c.encode(ImageURL(url: url, detail: detail), forKey: .imageURL)
    }
  }
}

/// An assistant tool call. `arguments` is a JSON **string**, not an object.
package struct ToolCall: Sendable, Hashable, Codable {
  package var id: String
  package var function: Function

  package struct Function: Sendable, Hashable, Codable {
    package var name: String
    package var arguments: String
    package init(name: String, arguments: String) {
      self.name = name
      self.arguments = arguments
    }
  }

  package init(id: String, function: Function) {
    self.id = id
    self.function = function
  }

  private enum CodingKeys: String, CodingKey { case id, type, function }

  package init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decode(String.self, forKey: .id)
    function = try c.decode(Function.self, forKey: .function)
  }

  package func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(id, forKey: .id)
    try c.encode("function", forKey: .type)
    try c.encode(function, forKey: .function)
  }
}
