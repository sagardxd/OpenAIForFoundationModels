// OpenAIForFoundationModels
// SPDX-License-Identifier: Apache-2.0

import Foundation
import FoundationModels
import Testing

@testable import OpenAICompatAPI
@testable import OpenAIForFoundationModels

@Suite struct EventTranslatorTests {
  private func translate(
    _ raw: String,
    surfacesReasoning: Bool = true
  ) async throws -> [RecordedEvent] {
    let translator = EventTranslator(
      responseEntryID: "resp",
      toolCallsEntryID: "tools",
      reasoningEntryID: "reason",
      surfacesReasoning: surfacesReasoning
    )
    return try await recordedEvents { channel in
      try await translator.translate(sseStream(raw), into: channel)
    }
  }

  @Test func textDeltasBecomeResponseText() async throws {
    let raw = """
      data: {"choices":[{"index":0,"delta":{"content":"Hel"}}]}

      data: {"choices":[{"index":0,"delta":{"content":"lo"}}]}

      data: [DONE]

      """
    let events = try await translate(raw)
    #expect(events == [
      .responseText(entryID: "resp", text: "Hel", tokenCount: 1),
      .responseText(entryID: "resp", text: "lo", tokenCount: 1),
    ])
  }

  @Test func reasoningSurfacedFromBothFields() async throws {
    let raw = """
      data: {"choices":[{"index":0,"delta":{"reasoning_content":"a"}}]}

      data: {"choices":[{"index":0,"delta":{"reasoning":"b"}}]}

      """
    let events = try await translate(raw)
    #expect(events == [
      .reasoningText(entryID: "reason", text: "a", tokenCount: 1),
      .reasoningText(entryID: "reason", text: "b", tokenCount: 1),
    ])
  }

  @Test func reasoningSuppressedWhenCapabilityOff() async throws {
    let raw = """
      data: {"choices":[{"index":0,"delta":{"reasoning_content":"a","content":"hi"}}]}

      """
    let events = try await translate(raw, surfacesReasoning: false)
    #expect(events == [.responseText(entryID: "resp", text: "hi", tokenCount: 1)])
  }

  @Test func toolCallsAccumulateByIndex() async throws {
    let raw = """
      data: {"choices":[{"index":0,"delta":{"tool_calls":[{"index":0,"id":"call_1","function":{"name":"weather","arguments":"{\\"ci"}}]}}]}

      data: {"choices":[{"index":0,"delta":{"tool_calls":[{"index":0,"function":{"arguments":"ty\\":\\"NYC\\"}"}}]}}]}

      data: [DONE]

      """
    let events = try await translate(raw)
    // Opening fragment, then two argument fragments — all on the same id/name.
    #expect(events == [
      .toolCallArguments(entryID: "tools", id: "call_1", name: "weather", arguments: "", tokenCount: 0),
      .toolCallArguments(entryID: "tools", id: "call_1", name: "weather", arguments: "{\"ci", tokenCount: 1),
      .toolCallArguments(entryID: "tools", id: "call_1", name: "weather", arguments: "ty\":\"NYC\"}", tokenCount: 1),
    ])
    let arguments = events.compactMap { event -> String? in
      if case .toolCallArguments(_, _, _, let args, _) = event { return args }
      return nil
    }.joined()
    #expect(arguments == "{\"city\":\"NYC\"}")
  }

  @Test func usageEmittedFromFinalChunk() async throws {
    let raw = """
      data: {"choices":[{"index":0,"delta":{"content":"hi"}}]}

      data: {"choices":[],"usage":{"prompt_tokens":12,"completion_tokens":4,"prompt_tokens_details":{"cached_tokens":3},"completion_tokens_details":{"reasoning_tokens":2}}}

      data: [DONE]

      """
    let events = try await translate(raw)
    #expect(events == [
      .responseText(entryID: "resp", text: "hi", tokenCount: 1),
      .responseUsage(entryID: "resp", inputTotal: 12, inputCached: 3, outputTotal: 4, outputReasoning: 2),
    ])
  }

  @Test func noUsageEmittedWhenAbsent() async throws {
    let raw = """
      data: {"choices":[{"index":0,"delta":{"content":"hi"}}]}

      data: [DONE]

      """
    let events = try await translate(raw)
    #expect(events == [.responseText(entryID: "resp", text: "hi", tokenCount: 1)])
  }

  @Test func ignoresChoicesPastIndexZero() async throws {
    let raw = """
      data: {"choices":[{"index":1,"delta":{"content":"nope"}}]}

      data: {"choices":[{"index":0,"delta":{"content":"yes"}}]}

      """
    let events = try await translate(raw)
    #expect(events == [.responseText(entryID: "resp", text: "yes", tokenCount: 1)])
  }
}
