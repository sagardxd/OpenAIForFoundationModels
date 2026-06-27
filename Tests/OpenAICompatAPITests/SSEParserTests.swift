// OpenAIForFoundationModels
// SPDX-License-Identifier: Apache-2.0

import Foundation
import Testing

@testable import OpenAICompatAPI

@Suite struct SSEParserTests {
  private func chunks(_ raw: String) async throws -> [ChatCompletionChunk] {
    var out: [ChatCompletionChunk] = []
    for try await chunk in SSEParser.events(from: byteStream(raw)) {
      out.append(chunk)
    }
    return out
  }

  @Test func parsesContentDeltasAndStopsAtDONE() async throws {
    let raw = """
      data: {"choices":[{"index":0,"delta":{"content":"Hel"}}]}

      data: {"choices":[{"index":0,"delta":{"content":"lo"}}]}

      data: [DONE]

      """
    let result = try await chunks(raw)
    #expect(result.count == 2)
    #expect(result[0].choices.first?.delta.content == "Hel")
    #expect(result[1].choices.first?.delta.content == "lo")
  }

  @Test func handlesCRLFLineEndings() async throws {
    let raw = "data: {\"choices\":[{\"index\":0,\"delta\":{\"content\":\"x\"}}]}\r\n\r\n"
    let result = try await chunks(raw)
    #expect(result.count == 1)
    #expect(result[0].choices.first?.delta.content == "x")
  }

  @Test func ignoresCommentKeepAlives() async throws {
    let raw = """
      : OPENROUTER PROCESSING

      data: {"choices":[{"index":0,"delta":{"content":"ok"}}]}

      """
    let result = try await chunks(raw)
    #expect(result.count == 1)
    #expect(result[0].choices.first?.delta.content == "ok")
  }

  @Test func parsesFinalUsageChunkWithEmptyChoices() async throws {
    let raw = """
      data: {"choices":[{"index":0,"delta":{"content":"hi"}}]}

      data: {"choices":[],"usage":{"prompt_tokens":10,"completion_tokens":3,"total_tokens":13}}

      data: [DONE]

      """
    let result = try await chunks(raw)
    #expect(result.count == 2)
    #expect(result[1].choices.isEmpty)
    #expect(result[1].usage?.promptTokens == 10)
    #expect(result[1].usage?.completionTokens == 3)
  }

  @Test func throwsOnInlineError() async throws {
    let raw = """
      data: {"error":{"message":"boom","type":"server_error"}}

      """
    await #expect(throws: APIError.self) {
      for try await _ in SSEParser.events(from: byteStream(raw)) {}
    }
  }
}
