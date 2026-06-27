// OpenAIForFoundationModels
// SPDX-License-Identifier: Apache-2.0

import Foundation
import Testing

@testable import OpenAICompatAPI

@Suite struct CodableTests {
  private let encoder: JSONEncoder = {
    let e = JSONEncoder()
    e.outputFormatting = .sortedKeys
    return e
  }()

  private func json(_ value: some Encodable) throws -> String {
    String(decoding: try encoder.encode(value), as: UTF8.self)
  }

  @Test func loneTextContentEncodesAsBareString() throws {
    let message = ChatMessage.user("hello")
    let text = try json(message)
    #expect(text.contains("\"content\":\"hello\""))
  }

  @Test func multiPartContentEncodesAsArray() throws {
    let message = ChatMessage(
      role: .user,
      content: .parts([.text("look"), .imageURL(url: "data:image/jpeg;base64,AAA", detail: nil)])
    )
    let text = try json(message)
    #expect(text.contains("\"type\":\"image_url\""))
    #expect(text.contains("base64,AAA"))
  }

  @Test func decodesNullContentOnToolCallMessage() throws {
    let raw = """
      {"role":"assistant","content":null,"tool_calls":[{"id":"call_1","type":"function","function":{"name":"f","arguments":"{}"}}]}
      """
    let message = try JSONDecoder().decode(ChatMessage.self, from: Data(raw.utf8))
    #expect(message.content == nil)
    #expect(message.toolCalls?.first?.id == "call_1")
    #expect(message.toolCalls?.first?.function.name == "f")
  }

  @Test func toolCallEncodesFunctionType() throws {
    let call = ToolCall(id: "c1", function: .init(name: "weather", arguments: "{\"city\":\"NYC\"}"))
    let text = try json(call)
    #expect(text.contains("\"type\":\"function\""))
    #expect(text.contains("\"name\":\"weather\""))
  }

  @Test func responseFormatJSONSchema() throws {
    let format = ResponseFormat.jsonSchema(
      name: "response",
      strict: true,
      schema: .object(["type": "object"])
    )
    let text = try json(format)
    #expect(text.contains("\"type\":\"json_schema\""))
    #expect(text.contains("\"strict\":true"))
  }

  @Test func toolChoiceFunctionRoundTrips() throws {
    let choice = ToolChoice.function(name: "f")
    let data = try encoder.encode(choice)
    let decoded = try JSONDecoder().decode(ToolChoice.self, from: data)
    #expect(decoded == .function(name: "f"))
  }

  @Test func toolChoiceRequiredEncodesAsString() throws {
    let text = try json(ToolChoice.required)
    #expect(text == "\"required\"")
  }

  @Test func extraBodyMergesAtTopLevel() throws {
    let request = ChatCompletionRequest(
      model: "m",
      messages: [.user("hi")],
      extraBody: ["seed": 42, "provider": .object(["sort": "price"])]
    )
    let text = try json(request)
    #expect(text.contains("\"seed\":42"))
    #expect(text.contains("\"provider\":{\"sort\":\"price\"}"))
  }

  @Test func extraBodyCollisionThrows() throws {
    let request = ChatCompletionRequest(
      model: "m",
      messages: [.user("hi")],
      extraBody: ["model": "evil"]
    )
    #expect(throws: RequestError.self) {
      try encoder.encode(request)
    }
  }

  @Test func requestRoundTripPreservesExtraBody() throws {
    let request = ChatCompletionRequest(
      model: "m",
      messages: [.user("hi")],
      temperature: 0.5,
      extraBody: ["seed": 7]
    )
    let data = try encoder.encode(request)
    let decoded = try JSONDecoder().decode(ChatCompletionRequest.self, from: data)
    #expect(decoded.model == "m")
    #expect(decoded.temperature == 0.5)
    #expect(decoded.extraBody["seed"] == 7)
  }

  @Test func chunkDecodesReasoningFromBothFields() throws {
    let a = """
      {"choices":[{"index":0,"delta":{"reasoning_content":"think"}}]}
      """
    let b = """
      {"choices":[{"index":0,"delta":{"reasoning":"ponder"}}]}
      """
    let chunkA = try JSONDecoder().decode(ChatCompletionChunk.self, from: Data(a.utf8))
    let chunkB = try JSONDecoder().decode(ChatCompletionChunk.self, from: Data(b.utf8))
    #expect(chunkA.choices.first?.delta.reasoningText == "think")
    #expect(chunkB.choices.first?.delta.reasoningText == "ponder")
  }

  @Test func chunkToleratesNonStringReasoning() throws {
    // A provider sends reasoning as an object — treat as absent, don't throw.
    let raw = """
      {"choices":[{"index":0,"delta":{"reasoning":{"summary":"x"},"content":"hi"}}]}
      """
    let chunk = try JSONDecoder().decode(ChatCompletionChunk.self, from: Data(raw.utf8))
    #expect(chunk.choices.first?.delta.content == "hi")
    #expect(chunk.choices.first?.delta.reasoningText == nil)
  }
}
