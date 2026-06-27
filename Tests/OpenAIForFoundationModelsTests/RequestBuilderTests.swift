// OpenAIForFoundationModels
// SPDX-License-Identifier: Apache-2.0

import Foundation
import FoundationModels
import Testing

@testable import OpenAICompatAPI
@testable import OpenAIForFoundationModels

@Suite struct RequestBuilderTests {
  private let standard = OpenAIModel(id: "openai/gpt-4o", capabilities: .standard)
  private let reasoning = OpenAIModel(id: "openai/o4-mini", capabilities: .reasoning)
  private let textOnly = OpenAIModel(id: "local-model")

  @Test func instructionsBecomeLeadingSystemMessage() throws {
    let transcript = Transcript(entries: [
      .instructions(.init(segments: [.text(.init(content: "Be concise."))], toolDefinitions: [])),
      .prompt(.init(segments: [.text(.init(content: "Hello"))])),
    ])
    let request = try RequestBuilder.build(from: .make(transcript: transcript), model: standard)
    #expect(request.messages.count == 2)
    #expect(request.messages[0].role == .system)
    #expect(request.messages[0].content == .text("Be concise."))
    #expect(request.messages[1].role == .user)
    #expect(request.messages[1].content == .text("Hello"))
  }

  @Test func multiTurnEntriesMapToRoles() throws {
    let transcript = Transcript(entries: [
      .prompt(.init(segments: [.text(.init(content: "Hi"))])),
      .response(.init(assetIDs: [], segments: [.text(.init(content: "Hello!"))])),
      .prompt(.init(segments: [.text(.init(content: "More?"))])),
    ])
    let request = try RequestBuilder.build(from: .make(transcript: transcript), model: standard)
    #expect(request.messages.map(\.role) == [.user, .assistant, .user])
  }

  @Test func toolCallsAndOutputsMap() throws {
    let transcript = Transcript(entries: [
      .prompt(.init(segments: [.text(.init(content: "Weather in SF?"))])),
      .toolCalls(
        .init(id: "tc1", [
          .init(id: "call_1", toolName: "getWeather", arguments: try GeneratedContent(json: #"{"city":"SF"}"#))
        ])
      ),
      .toolOutput(.init(id: "call_1", toolName: "getWeather", segments: [.text(.init(content: "72F sunny"))])),
    ])
    let request = try RequestBuilder.build(from: .make(transcript: transcript), model: standard)
    #expect(request.messages.count == 3)
    let assistant = request.messages[1]
    #expect(assistant.role == .assistant)
    #expect(assistant.content == nil)
    #expect(assistant.toolCalls?.first?.id == "call_1")
    #expect(assistant.toolCalls?.first?.function.name == "getWeather")
    #expect(assistant.toolCalls?.first?.function.arguments.contains("SF") == true)
    let tool = request.messages[2]
    #expect(tool.role == .tool)
    #expect(tool.toolCallID == "call_1")
    #expect(tool.content == .text("72F sunny"))
  }

  @Test func enabledToolsBecomeFunctionDefinitions() throws {
    let request = LanguageModelExecutorGenerationRequest.make(
      transcript: Transcript(entries: [.prompt(.init(segments: [.text(.init(content: "Hi"))]))]),
      enabledTools: [.init(name: "getWeather", description: "Returns weather.", parameters: TestArgs.generationSchema)]
    )
    let built = try RequestBuilder.build(from: request, model: standard)
    #expect(built.tools?.count == 1)
    #expect(built.tools?[0].name == "getWeather")
    #expect(built.tools?[0].strict == true)  // .standard has strictTools
    guard case .object(let schema) = built.tools?[0].parameters,
      case .object(let props)? = schema["properties"]
    else {
      Issue.record("expected object schema with properties")
      return
    }
    #expect(props["city"] != nil)
    #expect(schema["additionalProperties"] == .bool(false))
  }

  @Test func toolsOmittedWhenCapabilityOff() throws {
    let request = LanguageModelExecutorGenerationRequest.make(
      transcript: Transcript(entries: [.prompt(.init(segments: [.text(.init(content: "Hi"))]))]),
      enabledTools: [.init(name: "f", description: "d", parameters: TestArgs.generationSchema)]
    )
    let built = try RequestBuilder.build(from: request, model: textOnly)
    #expect(built.tools == nil)
  }

  @Test func jsonSchemaModeMakesStrictResponseFormatWithAllRequired() throws {
    let request = LanguageModelExecutorGenerationRequest.make(
      transcript: Transcript(entries: [.prompt(.init(segments: [.text(.init(content: "Plan"))]))]),
      schema: OptionalArgs.generationSchema
    )
    let built = try RequestBuilder.build(from: request, model: standard)
    guard case .jsonSchema(_, let strict, let schema) = built.responseFormat else {
      Issue.record("expected json_schema response format")
      return
    }
    #expect(strict == true)
    guard case .object(let object) = schema,
      case .array(let required)? = object["required"]
    else {
      Issue.record("expected required array")
      return
    }
    // Both fields are required even though `b` is optional in the @Generable.
    #expect(Set(required) == [.string("a"), .string("b")])
    #expect(object["additionalProperties"] == .bool(false))
  }

  @Test func jsonObjectModeFallsBackWithSchemaHint() throws {
    var caps = OpenAIModel.Capabilities.standard
    caps.structuredOutput = .jsonObject
    let model = OpenAIModel(id: "m", capabilities: caps)
    let request = LanguageModelExecutorGenerationRequest.make(
      transcript: Transcript(entries: [.prompt(.init(segments: [.text(.init(content: "Plan"))]))]),
      schema: TestArgs.generationSchema
    )
    let built = try RequestBuilder.build(from: request, model: model)
    #expect(built.responseFormat == .jsonObject)
    // The hint carries the schema into the system message.
    guard case .text(let system)? = built.messages.first(where: { $0.role == .system })?.content else {
      Issue.record("expected system message with schema hint")
      return
    }
    #expect(system.contains("city"))
  }

  @Test func schemaOnNoneModeThrows() throws {
    let request = LanguageModelExecutorGenerationRequest.make(
      transcript: Transcript(entries: [.prompt(.init(segments: [.text(.init(content: "Hi"))]))]),
      schema: TestArgs.generationSchema
    )
    #expect(throws: LanguageModelError.self) {
      try RequestBuilder.build(from: request, model: textOnly)
    }
  }

  @Test func reasoningEffortGatedAndMapped() throws {
    var contextOptions = ContextOptions()
    contextOptions.reasoningLevel = .deep
    let request = LanguageModelExecutorGenerationRequest.make(
      transcript: Transcript(entries: [.prompt(.init(segments: [.text(.init(content: "Hi"))]))]),
      contextOptions: contextOptions
    )
    // Reasoning-capable model maps .deep → "high".
    #expect(try RequestBuilder.build(from: request, model: reasoning).reasoningEffort == "high")
    // Standard model doesn't accept reasoning_effort — omitted.
    #expect(try RequestBuilder.build(from: request, model: standard).reasoningEffort == nil)
  }

  @Test func pinnedReasoningEffortWins() throws {
    var contextOptions = ContextOptions()
    contextOptions.reasoningLevel = .light
    let request = LanguageModelExecutorGenerationRequest.make(
      transcript: Transcript(entries: [.prompt(.init(segments: [.text(.init(content: "Hi"))]))]),
      contextOptions: contextOptions
    )
    let built = try RequestBuilder.build(from: request, model: reasoning, reasoningEffort: .high)
    #expect(built.reasoningEffort == "high")
  }

  @Test func tokenLimitParameterSelectsField() throws {
    let transcript = Transcript(entries: [.prompt(.init(segments: [.text(.init(content: "Hi"))]))])
    let std = try RequestBuilder.build(from: .make(transcript: transcript), model: standard)
    #expect(std.maxTokens != nil)
    #expect(std.maxCompletionTokens == nil)
    let rsn = try RequestBuilder.build(from: .make(transcript: transcript), model: reasoning)
    #expect(rsn.maxTokens == nil)
    #expect(rsn.maxCompletionTokens != nil)
  }

  @Test func samplingGatedByCapability() throws {
    var options = GenerationOptions()
    options.temperature = 0.5
    let transcript = Transcript(entries: [.prompt(.init(segments: [.text(.init(content: "Hi"))]))])
    let std = try RequestBuilder.build(
      from: .make(transcript: transcript, generationOptions: options), model: standard)
    #expect(std.temperature == 0.5)
    // Reasoning model rejects sampling — dropped.
    let rsn = try RequestBuilder.build(
      from: .make(transcript: transcript, generationOptions: options), model: reasoning)
    #expect(rsn.temperature == nil)
  }

  @Test func extraBodyAndStreamingFlowThrough() throws {
    let request = try RequestBuilder.build(
      from: .make(transcript: Transcript(entries: [.prompt(.init(segments: [.text(.init(content: "Hi"))]))])),
      model: standard,
      extraBody: ["seed": 7]
    )
    #expect(request.stream == true)
    #expect(request.streamOptions?.includeUsage == true)
    #expect(request.extraBody["seed"] == 7)
  }

  @Test func imageAttachmentBecomesImagePart() throws {
    let attachment = Transcript.Segment.attachment(.init(content: .image(.init(makeTestImage()))))
    let request = try RequestBuilder.build(
      from: .make(transcript: Transcript(entries: [.prompt(.init(segments: [.text(.init(content: "look")), attachment]))])),
      model: standard
    )
    guard case .parts(let parts)? = request.messages.last?.content else {
      Issue.record("expected multi-part content")
      return
    }
    let hasImage = parts.contains { if case .imageURL = $0 { return true } else { return false } }
    #expect(hasImage)
  }
}

@Generable
private struct TestArgs {
  var city: String
}

@Generable
private struct OptionalArgs {
  var a: String
  var b: String?
}
