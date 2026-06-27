// OpenAIForFoundationModels
// SPDX-License-Identifier: Apache-2.0

import Foundation
import FoundationModels
import Testing

@testable import OpenAICompatAPI
@testable import OpenAIForFoundationModels

@Suite struct OpenAILanguageModelTests {
  private func model(_ caps: OpenAIModel.Capabilities) -> OpenAILanguageModel {
    OpenAILanguageModel(
      model: OpenAIModel(id: "m", capabilities: caps),
      auth: .apiKey("k"),
      baseURL: URL(string: "https://host/v1")!
    )
  }

  @Test func textOnlyAdvertisesNoOptionalCapabilities() {
    let caps = model(.textOnly).capabilities
    #expect(!caps.contains(.toolCalling))
    #expect(!caps.contains(.vision))
    #expect(!caps.contains(.guidedGeneration))
    #expect(!caps.contains(.reasoning))
  }

  @Test func standardAdvertisesToolsVisionGuided() {
    let caps = model(.standard).capabilities
    #expect(caps.contains(.toolCalling))
    #expect(caps.contains(.vision))
    #expect(caps.contains(.guidedGeneration))
  }

  @Test func reasoningAdvertisesReasoning() {
    #expect(model(.reasoning).capabilities.contains(.reasoning))
  }

  @Test func surfacedReasoningAloneAdvertisesReasoning() {
    var caps = OpenAIModel.Capabilities.textOnly
    caps.surfacesReasoning = true
    #expect(model(caps).capabilities.contains(.reasoning))
  }

  @Test func executorConfigurationCarriesExtraBodyAndEffort() {
    let lm = OpenAILanguageModel(
      model: .gpt4o,
      auth: .apiKey("k"),
      baseURL: URL(string: "https://host/v1")!,
      reasoningEffort: .high,
      extraBody: ["seed": 7]
    )
    #expect(lm.executorConfiguration.reasoningEffort == .high)
    #expect(lm.executorConfiguration.extraBody["seed"] == 7)
  }

  @Test func genericInitDefaultsToTextOnly() {
    #expect(OpenAIModel(id: "anything").capabilities == .textOnly)
  }
}

@Suite struct AuthModeTests {
  @Test func distinctAuthHashesDistinctly() {
    #expect(AuthMode.apiKey("a") != AuthMode.apiKey("b"))
    #expect(AuthMode.proxied(headers: ["x": "1"]) != AuthMode.proxied(headers: ["x": "2"]))
    #expect(AuthMode.apiKey("a") != AuthMode.proxied(headers: [:]))
  }
}
