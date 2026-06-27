// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// A client-side function tool: `{type:"function", function:{...}}`. The
/// framework invokes it via `Tool.call(arguments:)`.
package struct ToolDefinition: Sendable, Hashable, Codable {
  package var name: String
  package var description: String?
  package var parameters: JSONValue
  /// `strict: true` constrains the model to the schema. Only set when the model
  /// supports strict function calling.
  package var strict: Bool?

  package init(name: String, description: String?, parameters: JSONValue, strict: Bool? = nil) {
    self.name = name
    self.description = description
    self.parameters = parameters
    self.strict = strict
  }

  private enum CodingKeys: String, CodingKey { case type, function }
  private struct Function: Codable, Hashable {
    var name: String
    var description: String?
    var parameters: JSONValue
    var strict: Bool?
  }

  package init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let function = try c.decode(Function.self, forKey: .function)
    name = function.name
    description = function.description
    parameters = function.parameters
    strict = function.strict
  }

  package func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode("function", forKey: .type)
    try c.encode(
      Function(name: name, description: description, parameters: parameters, strict: strict),
      forKey: .function
    )
  }
}

/// `tool_choice`: a bare string (`"auto"`, `"none"`, `"required"`) or an object
/// pinning one function.
package enum ToolChoice: Sendable, Hashable, Codable {
  case auto
  case none
  case required
  case function(name: String)

  private enum CodingKeys: String, CodingKey { case type, function }
  private struct FunctionName: Codable, Hashable { var name: String }

  package init(from decoder: Decoder) throws {
    let single = try decoder.singleValueContainer()
    if let string = try? single.decode(String.self) {
      switch string {
      case "auto": self = .auto
      case "none": self = .none
      case "required": self = .required
      default:
        throw DecodingError.dataCorruptedError(
          in: single,
          debugDescription: "Unknown tool_choice '\(string)'"
        )
      }
      return
    }
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let function = try c.decode(FunctionName.self, forKey: .function)
    self = .function(name: function.name)
  }

  package func encode(to encoder: Encoder) throws {
    switch self {
    case .auto, .none, .required:
      var c = encoder.singleValueContainer()
      try c.encode(string)
    case .function(let name):
      var c = encoder.container(keyedBy: CodingKeys.self)
      try c.encode("function", forKey: .type)
      try c.encode(FunctionName(name: name), forKey: .function)
    }
  }

  private var string: String {
    switch self {
    case .auto: "auto"
    case .none: "none"
    case .required: "required"
    case .function: "function"
    }
  }
}
