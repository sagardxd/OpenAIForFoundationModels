// OpenAIForFoundationModels
// Derived from ClaudeForFoundationModels (Apache-2.0, Anthropic PBC).
// SPDX-License-Identifier: Apache-2.0

import Foundation
import FoundationModels
import OpenAICompatAPI

/// Translates the Chat Completions SSE chunk stream into channel events.
///
/// One translation produces at most one response entry, one reasoning entry,
/// and one tool-calls entry; their IDs are fixed at init so every event for a
/// turn targets the same entries.
struct EventTranslator: Sendable {
  let responseEntryID: String
  let toolCallsEntryID: String
  let reasoningEntryID: String
  /// Surface provider-reported reasoning deltas. Off for models that don't
  /// expose reasoning.
  let surfacesReasoning: Bool

  init(
    responseEntryID: String = UUID().uuidString,
    toolCallsEntryID: String = UUID().uuidString,
    reasoningEntryID: String = UUID().uuidString,
    surfacesReasoning: Bool
  ) {
    self.responseEntryID = responseEntryID
    self.toolCallsEntryID = toolCallsEntryID
    self.reasoningEntryID = reasoningEntryID
    self.surfacesReasoning = surfacesReasoning
  }

  func translate(
    _ chunks: AsyncThrowingStream<ChatCompletionChunk, Error>,
    into channel: LanguageModelExecutorGenerationChannel
  ) async throws {
    /// Open tool calls by delta index → the (id, name) every fragment targets.
    var openToolCalls: [Int: (id: String, name: String)] = [:]
    /// Argument fragments that arrived before the call's id was known.
    var bufferedArguments: [Int: String] = [:]
    /// Usage may arrive on a dedicated final chunk or attached to a content
    /// chunk; keep the latest non-nil.
    var usage: Usage?

    for try await chunk in chunks {
      try Task.checkCancellation()

      if let chunkUsage = chunk.usage { usage = chunkUsage }

      // The bridge requests a single completion; ignore any choice past index 0
      // so a provider returning n>1 doesn't double-emit.
      guard let choice = chunk.choices.first(where: { $0.index == 0 }) else { continue }
      let delta = choice.delta

      if let content = delta.content, !content.isEmpty {
        await channel.send(
          .response(
            entryID: responseEntryID,
            action: .appendText(content, tokenCount: Self.deltaTokenCount)
          )
        )
      }

      if surfacesReasoning, let reasoning = delta.reasoningText, !reasoning.isEmpty {
        await channel.send(
          .reasoning(
            entryID: reasoningEntryID,
            action: .appendText(reasoning, tokenCount: Self.deltaTokenCount)
          )
        )
      }

      for fragment in delta.toolCalls ?? [] {
        await handle(
          fragment,
          openToolCalls: &openToolCalls,
          bufferedArguments: &bufferedArguments,
          channel: channel
        )
      }
    }

    if let usage {
      // OpenAI's `prompt_tokens` already includes cached tokens — no summation.
      await channel.send(
        .response(
          entryID: responseEntryID,
          action: .updateUsage(
            input: .init(
              totalTokenCount: usage.promptTokens ?? 0,
              cachedTokenCount: usage.promptTokensDetails?.cachedTokens ?? 0
            ),
            output: .init(
              totalTokenCount: usage.completionTokens ?? 0,
              reasoningTokenCount: usage.completionTokensDetails?.reasoningTokens ?? 0
            )
          )
        )
      )
    }
  }

  // MARK: - Private

  /// Placeholder token count for streamed deltas. The API reports usage only at
  /// the end, so no real per-delta count exists, and a count of 0 suppresses
  /// partial-snapshot delivery. Authoritative totals arrive via `updateUsage`.
  private static let deltaTokenCount = 1

  private func handle(
    _ fragment: ToolCallDelta,
    openToolCalls: inout [Int: (id: String, name: String)],
    bufferedArguments: inout [Int: String],
    channel: LanguageModelExecutorGenerationChannel
  ) async {
    // Open the call once its id is known. `name` arrives with the id on the
    // first fragment for nearly all providers; fall back to empty if absent.
    if openToolCalls[fragment.index] == nil, let id = fragment.id {
      let name = fragment.function?.name ?? ""
      openToolCalls[fragment.index] = (id, name)
      await channel.send(
        .toolCalls(
          entryID: toolCallsEntryID,
          action: .toolCall(id: id, name: name, action: .appendArguments("", tokenCount: 0))
        )
      )
      // Flush anything that streamed before we had the id.
      if let buffered = bufferedArguments.removeValue(forKey: fragment.index), !buffered.isEmpty {
        await channel.send(
          .toolCalls(
            entryID: toolCallsEntryID,
            action: .toolCall(
              id: id,
              name: name,
              action: .appendArguments(buffered, tokenCount: Self.deltaTokenCount)
            )
          )
        )
      }
    }

    guard let arguments = fragment.function?.arguments, !arguments.isEmpty else { return }
    if let open = openToolCalls[fragment.index] {
      await channel.send(
        .toolCalls(
          entryID: toolCallsEntryID,
          action: .toolCall(
            id: open.id,
            name: open.name,
            action: .appendArguments(arguments, tokenCount: Self.deltaTokenCount)
          )
        )
      )
    } else {
      // id not yet seen — buffer until it arrives.
      bufferedArguments[fragment.index, default: ""] += arguments
    }
  }
}
