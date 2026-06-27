// OpenAIForFoundationModels
// SPDX-License-Identifier: Apache-2.0

import Foundation
import Testing

@testable import OpenAICompatAPI

@Suite struct ChatClientTests {
  private func client(_ transport: FakeTransport, auth: Configuration.Auth = .bearer("k")) -> ChatClient {
    ChatClient(
      configuration: .init(auth: auth, baseURL: URL(string: "https://host/v1")!),
      transport: transport
    )
  }

  private let request = ChatCompletionRequest(model: "m", messages: [.user("hi")])

  @Test func streamSetsBearerHeaderAndPath() async throws {
    let transport = FakeTransport(body: "data: [DONE]\n\n")
    let c = client(transport)
    for try await _ in c.stream(request) {}
    let req = try #require(transport.lastRequest)
    #expect(req.url?.absoluteString == "https://host/v1/chat/completions")
    #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer k")
  }

  @Test func normalizesTrailingSlashBaseURL() async throws {
    let transport = FakeTransport(body: "data: [DONE]\n\n")
    let c = ChatClient(
      configuration: .init(auth: .bearer("k"), baseURL: URL(string: "https://host/v1/")!),
      transport: transport
    )
    for try await _ in c.stream(request) {}
    #expect(transport.lastRequest?.url?.absoluteString == "https://host/v1/chat/completions")
  }

  @Test func streamRequestsUsage() async throws {
    let transport = FakeTransport(body: "data: [DONE]\n\n")
    let c = client(transport)
    for try await _ in c.stream(request) {}
    let body = try #require(transport.lastRequest?.httpBody)
    let text = String(decoding: body, as: UTF8.self)
    #expect(text.contains("\"include_usage\":true"))
    #expect(text.contains("\"stream\":true"))
  }

  @Test func decodesErrorBodyOnHTTPError() async throws {
    let transport = FakeTransport(
      status: 401,
      body: "{\"error\":{\"message\":\"bad key\",\"type\":\"authentication_error\",\"code\":\"invalid_api_key\"}}",
      headers: ["x-request-id": "req_1"]
    )
    let c = client(transport)
    await #expect {
      for try await _ in c.stream(request) {}
    } throws: { error in
      guard let api = error as? APIError else { return false }
      return api.statusCode == 401 && api.code == "invalid_api_key" && api.requestID == "req_1"
    }
  }

  @Test func nonStreamingSendDecodesResponse() async throws {
    let transport = FakeTransport(
      body: "{\"id\":\"r1\",\"choices\":[{\"index\":0,\"message\":{\"role\":\"assistant\",\"content\":\"hi\"},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":5,\"completion_tokens\":1}}"
    )
    let c = client(transport)
    let response = try await c.send(request)
    #expect(response.id == "r1")
    #expect(response.choices.first?.message.content == .text("hi"))
    #expect(response.usage?.promptTokens == 5)
  }
}
