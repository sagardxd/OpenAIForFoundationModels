// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation
import FoundationModels
import OpenAICompatAPI

/// A pinned `reasoning_effort` level.
public enum ReasoningEffort: String, Sendable, Hashable {
  case low, medium, high
}

/// Any OpenAI-compatible Chat Completions provider as a Foundation Models
/// server-side language model.
///
/// ```swift
/// let model = OpenAILanguageModel(
///   model: .gpt4o,
///   auth: .apiKey(key),
///   baseURL: URL(string: "https://openrouter.ai/api/v1")!
/// )
/// let session = LanguageModelSession(model: model)
/// let response = try await session.respond(to: "Plan a 4-day trip to Buenos Aires")
/// ```
///
/// > Not an official OpenAI package. It speaks the OpenAI-compatible Chat
/// > Completions wire format shared by OpenRouter, xAI/Grok, Together, Ollama,
/// > vLLM, and others — point `baseURL` at your provider.
public struct OpenAILanguageModel: Sendable {
  public let model: OpenAIModel
  /// Provider root, e.g. `https://openrouter.ai/api/v1`. Must include any
  /// version path segment the provider needs; the client appends
  /// `chat/completions`.
  public let baseURL: URL
  public let timeout: TimeInterval
  /// Provider-specific top-level body keys (OpenRouter `plugins`/`provider`,
  /// xAI `search_parameters`, `seed`, …). Merged into every request; a key that
  /// collides with a managed field raises ``OpenAIError/extraBodyKeyCollision(_:)``.
  public let extraBody: [String: JSONValue]
  /// Pins `reasoning_effort` for every request, taking precedence over the
  /// framework's per-request reasoning hint. Requires a model whose
  /// capabilities include `reasoningEffort`.
  public let reasoningEffort: ReasoningEffort?
  let authMode: AuthMode

  /// - Parameters:
  ///   - model: Model id + capabilities. Use ``OpenAIModel/init(id:)`` (text +
  ///     streaming) or pass a preset / custom capabilities for tools, vision,
  ///     structured output, or reasoning.
  ///   - auth: `.apiKey` for prototyping; `.proxied` to route through a
  ///     developer-run relay that adds credentials server-side.
  ///   - baseURL: Provider root (required — there is no default host).
  ///   - reasoningEffort: Optional pinned effort, for reasoning-capable models.
  ///   - extraBody: Provider-specific passthrough body keys.
  public init(
    model: OpenAIModel,
    auth: AuthMode,
    baseURL: URL,
    reasoningEffort: ReasoningEffort? = nil,
    extraBody: [String: JSONValue] = [:],
    timeout: TimeInterval = 60
  ) {
    self.model = model
    self.authMode = auth
    self.baseURL = baseURL
    self.reasoningEffort = reasoningEffort
    self.extraBody = extraBody
    self.timeout = timeout
  }

  /// Idempotent. Currently a no-op — the API-key and proxy modes need no
  /// preparation. Kept as part of the protocol surface so a future interactive
  /// auth mode has a slot.
  public func authenticateIfNeeded() async throws {}
}

extension OpenAILanguageModel: LanguageModel {
  public typealias Executor = OpenAIExecutor

  /// Derived from the model's ``OpenAIModel/Capabilities`` so the framework only
  /// routes work the bridge will actually send.
  public var capabilities: LanguageModelCapabilities {
    var capabilities: [LanguageModelCapabilities.Capability] = []
    if model.capabilities.tools { capabilities.append(.toolCalling) }
    if model.capabilities.imageInput { capabilities.append(.vision) }
    if model.capabilities.structuredOutput != .none { capabilities.append(.guidedGeneration) }
    if model.capabilities.reasoningEffort || model.capabilities.surfacesReasoning {
      capabilities.append(.reasoning)
    }
    return LanguageModelCapabilities(capabilities: capabilities)
  }

  public var executorConfiguration: OpenAIExecutor.Configuration {
    .init(
      model: model,
      baseURL: baseURL,
      authMode: authMode,
      timeout: timeout,
      extraBody: extraBody,
      reasoningEffort: reasoningEffort
    )
  }
}
