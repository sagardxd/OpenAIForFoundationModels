// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// `response_format` for structured output.
///
/// - `.text` — the default; free-form text.
/// - `.jsonObject` — `{type:"json_object"}`; valid JSON, no schema enforcement.
/// - `.jsonSchema` — `{type:"json_schema", json_schema:{name, strict, schema}}`;
///   constrained decoding against the schema.
package enum ResponseFormat: Sendable, Hashable, Codable {
  case text
  case jsonObject
  case jsonSchema(name: String, strict: Bool, schema: JSONValue)

  private enum CodingKeys: String, CodingKey {
    case type
    case jsonSchema = "json_schema"
  }
  private struct Schema: Codable, Hashable {
    var name: String
    var strict: Bool?
    var schema: JSONValue
  }

  package init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    switch try c.decode(String.self, forKey: .type) {
    case "text": self = .text
    case "json_object": self = .jsonObject
    case "json_schema":
      let s = try c.decode(Schema.self, forKey: .jsonSchema)
      self = .jsonSchema(name: s.name, strict: s.strict ?? false, schema: s.schema)
    case let other:
      throw DecodingError.dataCorruptedError(
        forKey: .type,
        in: c,
        debugDescription: "Unknown response_format '\(other)'"
      )
    }
  }

  package func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .text:
      try c.encode("text", forKey: .type)
    case .jsonObject:
      try c.encode("json_object", forKey: .type)
    case .jsonSchema(let name, let strict, let schema):
      try c.encode("json_schema", forKey: .type)
      try c.encode(Schema(name: name, strict: strict, schema: schema), forKey: .jsonSchema)
    }
  }
}
