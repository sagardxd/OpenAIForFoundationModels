// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation
import FoundationModels
import OpenAICompatAPI
import OpenAIForFoundationModels

/// Streams one chat turn against an OpenAI-compatible provider through
/// `LanguageModelSession` and renders it in the terminal, with token usage on a
/// trailing line.
///
///     OPENAI_API_KEY=<key> swift run OpenAIExample "What should I see in Kyoto?"
///
/// Point at any provider with `OPENAI_BASE_URL` and pick a model with
/// `OPENAI_MODEL` (defaults to OpenRouter + a GPT-class model):
///
///     OPENAI_API_KEY=<key> \
///     OPENAI_BASE_URL=https://openrouter.ai/api/v1 \
///     OPENAI_MODEL=openai/gpt-4o \
///     swift run OpenAIExample "Plan a trip to Tokyo."
///
/// Pass `--online` to demo the `extraBody` passthrough (OpenRouter web search):
///
///     OPENAI_API_KEY=<key> swift run OpenAIExample --online "Top spaceflight news this week?"
@main
struct OpenAIExample {
  static func main() async {
    let env = ProcessInfo.processInfo.environment
    guard let key = env["OPENAI_API_KEY"], !key.isEmpty else {
      fail("Set OPENAI_API_KEY to run this example.")
    }
    let baseURLString = env["OPENAI_BASE_URL"] ?? "https://openrouter.ai/api/v1"
    guard let baseURL = URL(string: baseURLString) else {
      fail("OPENAI_BASE_URL is not a valid URL: \(baseURLString)")
    }
    let modelID = env["OPENAI_MODEL"] ?? "openai/gpt-4o"

    var arguments = Array(CommandLine.arguments.dropFirst())
    let online = arguments.contains("--online")
    arguments.removeAll { $0 == "--online" }
    let prompt =
      arguments.isEmpty
      ? "Plan a 4-day trip to Buenos Aires."
      : arguments.joined(separator: " ")

    // `.standard` enables tools/vision/structured output; the generic
    // `OpenAIModel(id:)` would be text-only.
    let model = OpenAILanguageModel(
      model: OpenAIModel(id: modelID, capabilities: .standard),
      auth: .apiKey(key),
      baseURL: baseURL,
      // OpenRouter routes the model through its web plugin when asked online.
      extraBody: online ? ["plugins": [["id": "web"]]] : [:]
    )

    let session = LanguageModelSession(
      model: model,
      instructions: "You are a concise assistant."
    )

    do {
      // Snapshots are cumulative; print only what's new since the last one.
      var printed = ""
      for try await snapshot in session.streamResponse(to: prompt) {
        print(snapshot.content.dropFirst(printed.count), terminator: "")
        fflush(stdout)  // deltas are sub-line; stdout is line-buffered
        printed = snapshot.content
      }
      print()

      let usage = session.usage
      print(
        "— \(usage.input.totalTokenCount) tokens in"
          + " (\(usage.input.cachedTokenCount) cached),"
          + " \(usage.output.totalTokenCount) out"
      )
    } catch OpenAIError.missingCredential {
      fail("No usable credential. Check OPENAI_API_KEY.")
    } catch let error as LanguageModelError {
      switch error {
      case .rateLimited(let details):
        let until = details.resetDate.map { " until \($0.formatted())" } ?? ""
        fail("Rate limited\(until). Try again later.")
      case .contextSizeExceeded:
        fail("The conversation no longer fits the model's context window.")
      default:
        fail(error.localizedDescription)
      }
    } catch {
      fail("\(error)")
    }
  }
}

private func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data((message + "\n").utf8))
  exit(1)
}
