// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation
import FoundationModels
import OpenAICompatAPI

/// Pure translation: framework request → Chat Completions request body.
enum RequestBuilder {
  static func build(
    from request: LanguageModelExecutorGenerationRequest,
    model: OpenAIModel,
    reasoningEffort: ReasoningEffort? = nil,
    extraBody: [String: JSONValue] = [:]
  ) throws -> ChatCompletionRequest {
    var systemText: String?
    var messages: [ChatMessage] = []
    let allowImages = model.capabilities.imageInput

    for entry in request.transcript {
      switch entry {
      case .instructions(let i):
        systemText = (systemText.map { $0 + "\n\n" } ?? "") + text(of: i.segments)

      case .prompt(let p):
        messages.append(
          .init(role: .user, content: try messageContent(from: p.segments, allowImages: allowImages))
        )

      case .reasoning:
        // Reasoning is surfaced on the way out but never replayed — no provider
        // round-trips it in a standard way.
        continue

      case .toolCalls(let calls):
        let toolCalls = calls.map {
          ToolCall(id: $0.id, function: .init(name: $0.toolName, arguments: $0.arguments.jsonString))
        }
        messages.append(.init(role: .assistant, toolCalls: toolCalls))

      case .toolOutput(let out):
        // The `tool` role takes a string; flatten (no image parts here).
        messages.append(.init(role: .tool, content: .text(text(of: out.segments)), toolCallID: out.id))

      case .response(let r):
        messages.append(
          .init(role: .assistant, content: try messageContent(from: r.segments, allowImages: allowImages))
        )

      @unknown default:
        break
      }
    }

    // Structured output + an optional schema hint appended to the system text.
    var responseFormat: ResponseFormat?
    if let schema = request.schema {
      let includeInPrompt = request.contextOptions.includeSchemaInPrompt ?? true
      switch model.capabilities.structuredOutput {
      case .none:
        // A schema is a contract, not a hint — failing loudly beats silently
        // dropping it and getting an undecodable response.
        throw LanguageModelError.unsupportedGenerationGuide(
          .init(
            schemaName: nil,
            debugDescription: "\(model.id) does not support structured output."
          )
        )
      case .jsonSchema:
        let sanitized = jsonSchema(from: schema, allRequired: true)
        responseFormat = .jsonSchema(name: "response", strict: true, schema: sanitized)
        if includeInPrompt {
          systemText = append(
            "Respond with a single JSON object matching the required schema.",
            to: systemText
          )
        }
      case .jsonObject:
        responseFormat = .jsonObject
        // No schema is sent, so the hint carries it.
        let sanitized = jsonSchema(from: schema, allRequired: false)
        systemText = append(
          "Respond with a single JSON object matching this schema:\n\(sanitized.jsonText)",
          to: systemText
        )
      }
    }

    if let systemText, !systemText.isEmpty {
      messages.insert(.init(role: .system, content: .text(systemText)), at: 0)
    }

    let tools =
      model.capabilities.tools
      ? request.enabledToolDefinitions.map { toolDefinition($0, strict: model.capabilities.strictTools) }
      : []

    let (maxTokens, maxCompletionTokens) = tokenLimits(
      request.generationOptions.maximumResponseTokens ?? 16_000,
      parameter: model.capabilities.tokenLimitParameter
    )
    let (temperature, topP) = sampling(request.generationOptions, model: model)

    return ChatCompletionRequest(
      model: model.id,
      messages: messages,
      tools: tools.isEmpty ? nil : tools,
      toolChoice: toolChoice(for: request.generationOptions.toolCallingMode),
      responseFormat: responseFormat,
      temperature: temperature,
      topP: topP,
      maxTokens: maxTokens,
      maxCompletionTokens: maxCompletionTokens,
      reasoningEffort: resolvedEffort(
        override: reasoningEffort,
        options: request.contextOptions,
        model: model
      ),
      stream: true,
      streamOptions: .init(includeUsage: true),
      extraBody: extraBody
    )
  }

  // MARK: - Schema → JSON Schema

  /// `GenerationSchema` is `Codable` and encodes as JSON Schema, but with
  /// framework-specific keys (`x-order`, `title`) and validation keys
  /// (`minimum`, `pattern`, …) that strict mode rejects. Strip them recursively.
  /// When `allRequired`, OpenAI strict mode also requires every property listed
  /// in `required` — so optional `@Guide` fields become required schema keys.
  static func jsonSchema(from schema: GenerationSchema, allRequired: Bool) -> JSONValue {
    guard let value = JSONValue.encoded(schema) else {
      return .object(["type": "object", "additionalProperties": false])
    }
    return sanitize(value, allRequired: allRequired)
  }

  /// Keys OpenAI's strict schema validator accepts. Everything else is dropped.
  private static let allowedSchemaKeys: Set<String> = [
    "type", "properties", "required", "items", "enum", "const",
    "anyOf", "allOf", "oneOf", "$ref", "$defs", "definitions",
    "description", "additionalProperties",
  ]

  /// Keys whose values are `{name: schema}` maps — the names are arbitrary and
  /// must be preserved; only the nested schemas are sanitized.
  private static let mapValuedKeys: Set<String> = ["properties", "$defs", "definitions"]

  private static func sanitize(_ value: JSONValue, allRequired: Bool) -> JSONValue {
    switch value {
    case .object(let dict):
      var out: [String: JSONValue] = [:]
      for (key, v) in dict where allowedSchemaKeys.contains(key) {
        if mapValuedKeys.contains(key), case .object(let nested) = v {
          out[key] = .object(nested.mapValues { sanitize($0, allRequired: allRequired) })
        } else {
          out[key] = sanitize(v, allRequired: allRequired)
        }
      }
      if out["type"] == .string("object") {
        if out["additionalProperties"] == nil {
          out["additionalProperties"] = .bool(false)
        }
        if allRequired, case .object(let props)? = out["properties"] {
          out["required"] = .array(props.keys.sorted().map { .string($0) })
        }
      }
      return .object(out)
    case .array(let arr):
      return .array(arr.map { sanitize($0, allRequired: allRequired) })
    default:
      return value
    }
  }

  // MARK: - Private

  private static func append(_ hint: String, to system: String?) -> String {
    (system.map { $0 + "\n\n" } ?? "") + hint
  }

  private static func text(of segments: [Transcript.Segment]) -> String {
    segments.compactMap {
      switch $0 {
      case .text(let t): t.content
      case .structure(let s): s.content.jsonString
      case .attachment, .custom: nil
      @unknown default: nil
      }
    }
    .joined(separator: "\n")
  }

  private static func messageContent(
    from segments: [Transcript.Segment],
    allowImages: Bool
  ) throws -> MessageContent {
    var parts: [ContentPart] = []
    for segment in segments {
      switch segment {
      case .text(let t) where !t.content.isEmpty:
        parts.append(.text(t.content))
      case .text:
        break
      case .structure(let s):
        parts.append(.text(s.content.jsonString))
      case .attachment(let a):
        switch a.content {
        case .image(let image):
          guard allowImages else { break }
          parts.append(try OpenAIImage(cgImage: image.cgImage, orientation: image.orientation).imageURLPart)
        @unknown default:
          break
        }
      case .custom:
        break
      @unknown default:
        break
      }
    }
    // A lone text part keeps the compact string form on the wire.
    if parts.count == 1, case .text(let t) = parts[0] { return .text(t) }
    if parts.isEmpty { return .text("") }
    return .parts(parts)
  }

  private static func toolDefinition(
    _ def: Transcript.ToolDefinition,
    strict: Bool
  ) -> ToolDefinition {
    ToolDefinition(
      name: def.name,
      description: def.description,
      parameters: jsonSchema(from: def.parameters, allRequired: strict),
      strict: strict ? true : nil
    )
  }

  /// `.allowed` is the API's default — omitted rather than sent.
  private static func toolChoice(
    for mode: GenerationOptions.ToolCallingMode?
  ) -> ToolChoice? {
    guard let mode else { return nil }
    switch mode.kind {
    case .required: return .required
    case .disallowed: return ToolChoice.none
    case .allowed: return nil
    @unknown default: return nil
    }
  }

  private static func tokenLimits(
    _ limit: Int,
    parameter: OpenAIModel.TokenLimitParameter
  ) -> (maxTokens: Int?, maxCompletionTokens: Int?) {
    switch parameter {
    case .maxTokens: (limit, nil)
    case .maxCompletionTokens: (nil, limit)
    case .omit: (nil, nil)
    }
  }

  /// Pinned effort wins; otherwise map the framework's reasoning level. Gated on
  /// the `reasoningEffort` capability — sending it to a non-reasoning model is a
  /// 400 on OpenAI.
  private static func resolvedEffort(
    override: ReasoningEffort?,
    options: ContextOptions,
    model: OpenAIModel
  ) -> String? {
    guard model.capabilities.reasoningEffort else { return nil }
    if let override { return override.rawValue }
    switch options.reasoningLevel {
    case .none: return nil
    case .light: return "low"
    case .moderate: return "medium"
    case .deep: return "high"
    case .custom(let level): return ["low", "medium", "high"].contains(level) ? level : nil
    @unknown default: return nil
    }
  }

  private static func sampling(
    _ options: GenerationOptions,
    model: OpenAIModel
  ) -> (temperature: Double?, topP: Double?) {
    guard model.capabilities.samplingParams else { return (nil, nil) }
    var temperature = options.temperature
    var topP: Double?
    switch options.samplingMode?.kind {
    case .greedy:
      temperature = 0
    case .top:
      // OpenAI-compatible Chat Completions has no standard top_k — drop it.
      break
    case .nucleus(let threshold, _):
      topP = threshold
    case nil:
      break
    @unknown default:
      break
    }
    return (temperature, topP)
  }
}
