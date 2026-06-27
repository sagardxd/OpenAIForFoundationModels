// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation
import FoundationModels
import OpenAICompatAPI

/// Executes generation requests against a Chat Completions endpoint.
///
/// One executor is created per unique ``Configuration`` and reused. Heavy
/// resources (the HTTP client) live here, not on ``OpenAILanguageModel``.
public struct OpenAIExecutor: LanguageModelExecutor {
  public typealias Model = OpenAILanguageModel

  public struct Configuration: Hashable, Sendable {
    public let model: OpenAIModel
    public let baseURL: URL
    public let authMode: AuthMode
    public let timeout: TimeInterval
    public let extraBody: [String: JSONValue]
    public let reasoningEffort: ReasoningEffort?

    public init(
      model: OpenAIModel,
      baseURL: URL,
      authMode: AuthMode,
      timeout: TimeInterval,
      extraBody: [String: JSONValue] = [:],
      reasoningEffort: ReasoningEffort? = nil
    ) {
      self.model = model
      self.baseURL = baseURL
      self.authMode = authMode
      self.timeout = timeout
      self.extraBody = extraBody
      self.reasoningEffort = reasoningEffort
    }
  }

  private let configuration: Configuration
  private let client: ChatClient

  public init(configuration: Configuration) throws {
    let sessionConfig = URLSessionConfiguration.default
    sessionConfig.timeoutIntervalForRequest = configuration.timeout
    self.init(
      configuration: configuration,
      transport: URLSessionTransport(session: URLSession(configuration: sessionConfig))
    )
  }

  /// Injects the transport so the executor can be exercised without a network.
  /// The wire-auth mapping and client construction still run here.
  init(configuration: Configuration, transport: any HTTPTransport) {
    self.configuration = configuration

    let auth: OpenAICompatAPI.Configuration.Auth
    switch configuration.authMode {
    case .apiKey(let key) where !key.isEmpty:
      auth = .bearer(key)
    case .apiKey, .proxied:
      auth = .none
    }
    self.client = ChatClient(
      configuration: .init(auth: auth, baseURL: configuration.baseURL),
      transport: transport
    )
  }

  public func respond(
    to request: LanguageModelExecutorGenerationRequest,
    model: OpenAILanguageModel,
    streamingInto channel: LanguageModelExecutorGenerationChannel
  ) async throws {
    do {
      let chatRequest = try RequestBuilder.build(
        from: request,
        model: configuration.model,
        reasoningEffort: configuration.reasoningEffort,
        extraBody: configuration.extraBody
      )
      try await stream(chatRequest, into: channel)
    } catch {
      throw ErrorMapper.map(error)
    }
  }

  private func stream(
    _ request: ChatCompletionRequest,
    into channel: LanguageModelExecutorGenerationChannel
  ) async throws {
    let headers = try await authHeaders()
    let translator = EventTranslator(surfacesReasoning: configuration.model.capabilities.surfacesReasoning)
    try await translator.translate(client.stream(request, headers: headers), into: channel)
  }

  /// Per-request headers merged over `ChatClient`'s defaults. `.apiKey` sets
  /// `Authorization` via `ChatClient`, so this only enforces that a key was
  /// actually provided; `.proxied` forwards the developer's proxy headers.
  private func authHeaders() async throws -> [String: String] {
    switch configuration.authMode {
    case .apiKey(let key):
      guard !key.isEmpty else { throw OpenAIError.missingCredential }
      return [:]
    case .proxied(let headers):
      return headers
    }
  }
}
