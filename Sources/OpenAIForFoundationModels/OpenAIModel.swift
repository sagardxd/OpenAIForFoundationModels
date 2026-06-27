// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// A model id plus what it accepts. Capabilities drive which request fields the
/// bridge includes — sending a field a provider/model rejects is typically a
/// hard 400.
///
/// Because this package targets *any* OpenAI-compatible provider, capabilities
/// can't be guessed from the id. The generic ``init(id:)`` therefore defaults to
/// the safe lowest common denominator (``Capabilities/textOnly``: text +
/// streaming only). Opt into richer behavior with a preset or a custom
/// ``Capabilities``:
///
/// ```swift
/// OpenAIModel(id: "openai/gpt-4o", capabilities: .standard)
/// OpenAIModel(id: "deepseek/deepseek-r1", capabilities: .reasoning)
/// ```
public struct OpenAIModel: Sendable, Hashable {
  public let id: String
  public let capabilities: Capabilities

  /// Generic model. Defaults to ``Capabilities/textOnly`` — declare a richer
  /// preset or custom capabilities to enable tools, vision, structured output,
  /// or reasoning.
  public init(id: String, capabilities: Capabilities = .textOnly) {
    self.id = id
    self.capabilities = capabilities
  }

  public struct Capabilities: Sendable, Hashable {
    /// Server-sent streaming. Effectively always true for this ecosystem.
    public var streaming: Bool
    /// Function/tool calling.
    public var tools: Bool
    /// Image content parts (`image_url`).
    public var imageInput: Bool
    /// How the model accepts structured output.
    public var structuredOutput: StructuredOutputMode
    /// Send `reasoning_effort`.
    public var reasoningEffort: Bool
    /// Surface provider-reported reasoning text from streaming deltas. This is
    /// whatever the provider chooses to expose (a summary, a partial chain, or
    /// nothing) — not a guaranteed faithful chain-of-thought.
    public var surfacesReasoning: Bool
    /// Which token-limit field the model expects.
    public var tokenLimitParameter: TokenLimitParameter
    /// Emit `strict: true` on function definitions.
    public var strictTools: Bool
    /// Send `temperature` / `top_p`. Reasoning models often reject non-default
    /// sampling.
    public var samplingParams: Bool

    public init(
      streaming: Bool = true,
      tools: Bool = false,
      imageInput: Bool = false,
      structuredOutput: StructuredOutputMode = .none,
      reasoningEffort: Bool = false,
      surfacesReasoning: Bool = false,
      tokenLimitParameter: TokenLimitParameter = .maxTokens,
      strictTools: Bool = false,
      samplingParams: Bool = true
    ) {
      self.streaming = streaming
      self.tools = tools
      self.imageInput = imageInput
      self.structuredOutput = structuredOutput
      self.reasoningEffort = reasoningEffort
      self.surfacesReasoning = surfacesReasoning
      self.tokenLimitParameter = tokenLimitParameter
      self.strictTools = strictTools
      self.samplingParams = samplingParams
    }

    /// Safe lowest common denominator: text + streaming only. The default for
    /// ``OpenAIModel/init(id:)``.
    public static let textOnly = Capabilities()

    /// Mainstream cloud chat model: tools, vision, strict JSON-schema output,
    /// sampling, `max_tokens`.
    public static let standard = Capabilities(
      tools: true,
      imageInput: true,
      structuredOutput: .jsonSchema,
      strictTools: true,
      samplingParams: true
    )

    /// Reasoning model: tools, strict JSON-schema output, `reasoning_effort`,
    /// surfaced reasoning, no sampling, `max_completion_tokens`.
    public static let reasoning = Capabilities(
      tools: true,
      structuredOutput: .jsonSchema,
      reasoningEffort: true,
      surfacesReasoning: true,
      tokenLimitParameter: .maxCompletionTokens,
      strictTools: true,
      samplingParams: false
    )
  }

  /// How a model accepts constrained/structured output.
  public enum StructuredOutputMode: Sendable, Hashable {
    /// No structured output. A schema request fails loudly.
    case none
    /// `response_format: {type:"json_object"}` plus a schema hint in the prompt.
    case jsonObject
    /// `response_format: {type:"json_schema", strict:true, …}`.
    case jsonSchema
  }

  /// Which field carries the response token budget.
  public enum TokenLimitParameter: Sendable, Hashable {
    case maxTokens
    case maxCompletionTokens
    /// Send neither — for providers that reject both.
    case omit
  }

  // MARK: - Convenience constants
  //
  // A small starter set. Arbitrary ids work via `OpenAIModel(id:)` (text-only)
  // or by passing a preset. Ids go stale; adjust to your provider.

  /// A GPT-class vision/tools model (`.standard`).
  public static let gpt4o = OpenAIModel(id: "openai/gpt-4o", capabilities: .standard)
  /// An OpenAI reasoning model (`.reasoning`).
  public static let o4Mini = OpenAIModel(id: "openai/o4-mini", capabilities: .reasoning)
  /// xAI Grok (`.standard`, plus surfaced reasoning).
  public static let grok = OpenAIModel(
    id: "x-ai/grok-4",
    capabilities: {
      var caps = Capabilities.standard
      caps.surfacesReasoning = true
      return caps
    }()
  )
  /// A local text-only model served via Ollama/vLLM (`.textOnly`).
  public static let localTextOnly = OpenAIModel(id: "local-model", capabilities: .textOnly)
}
