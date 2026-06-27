# OpenAI for Foundation Models

Use **any OpenAI-compatible Chat Completions provider** — OpenRouter, xAI/Grok,
OpenAI, Together, local Ollama/vLLM — as a server-side language model through
Apple's [Foundation Models](https://developer.apple.com/documentation/foundationmodels)
framework. The package conforms a Chat Completions endpoint to the framework's
`LanguageModel` protocol, so you drive it with the same `LanguageModelSession`
API you use for Apple's on-device model — `respond(to:)`, streaming, guided
generation, and tool calling all work the same way.

> **Not an official OpenAI package.** It implements the OpenAI-compatible Chat
> Completions wire format shared by many providers. Point `baseURL` at whichever
> one you use.

> **Beta.** Targets the Foundation Models server-side language model API
> introduced in the OS 27 betas. APIs may change before general availability.



## Requirements

- iOS 27, macOS 27, or visionOS 27 (beta). watchOS is deferred for v1.
- Xcode 27 (beta).
- An API key (or a proxy) for your provider.



## Quick start

```swift
import FoundationModels
import OpenAIForFoundationModels

let model = OpenAILanguageModel(
  model: OpenAIModel(id: "openai/gpt-4o", capabilities: .standard),
  auth: .apiKey(ProcessInfo.processInfo.environment["OPENAI_API_KEY"] ?? ""),
  baseURL: URL(string: "https://openrouter.ai/api/v1")!
)

let session = LanguageModelSession(model: model)
let response = try await session.respond(to: "Plan a 4-day trip to Buenos Aires.")
print(response.content)
```

Point `baseURL` at any provider that speaks the OpenAI Chat Completions format
(`https://api.openai.com/v1`, `https://api.x.ai/v1`, `http://localhost:11434/v1`,
…). `baseURL` must already include the version segment the provider needs (e.g.
`/v1`); the client appends `chat/completions`.

## Two products

- `OpenAIForFoundationModels` — the Foundation Models bridge (most apps).
- `OpenAICompatAPI` — the standalone Chat Completions client, usable without
Foundation Models (`import OpenAICompatAPI`).



## Choosing a model

Because this targets *any* provider, capabilities can't be inferred from the id.
`OpenAIModel(id:)` defaults to the safe lowest common denominator
(`.textOnly` — text + streaming). Opt into more with a preset or custom
capabilities:

```swift
OpenAIModel(id: "openai/gpt-4o",          capabilities: .standard)   // tools, vision, JSON schema
OpenAIModel(id: "deepseek/deepseek-r1",   capabilities: .reasoning)  // reasoning + max_completion_tokens
OpenAIModel(id: "my-local-model")                                    // .textOnly
```

`Capabilities` flags: `tools`, `imageInput`, `structuredOutput`
(`.none`/`.jsonObject`/`.jsonSchema`), `reasoningEffort`, `surfacesReasoning`,
`tokenLimitParameter` (`.maxTokens`/`.maxCompletionTokens`/`.omit`),
`strictTools`, `samplingParams`. A capability that's *off* surfaces as a clean
framework error rather than an opaque provider 400.

## Streaming

```swift
let stream = session.streamResponse(to: "Summarize today's top science stories.")
for try await partial in stream {
  print(partial.content)  // cumulative snapshots
}
```



## Structured output

```swift
@Generable struct Trip {
  @Guide(description: "Destination city") var destination: String
  @Guide(description: "Length in days") var days: Int
}

let response = try await session.respond(to: "Plan a trip to Tokyo.", generating: Trip.self)
```

Requires a model whose `structuredOutput` is `.jsonSchema` (strict constrained
decoding) or `.jsonObject` (a prompt-hinted fallback for providers without
`json_schema`).

> **Strict mode forces every field required.** OpenAI strict `json_schema`
> requires all properties in `required` — so an optional `@Guide` field becomes
> a required schema key. If your provider/model can't do strict `json_schema`,
> use `structuredOutput = .jsonObject`.



## Reasoning

For reasoning-capable models, the framework's reasoning levels map to
`reasoning_effort` (`light`→`low`, `moderate`→`medium`, `deep`→`high`), or pin it
with `reasoningEffort:`. Surfaced reasoning text is **provider-reported** — a
summary, a partial chain, or nothing, depending on the provider — not a
guaranteed faithful chain-of-thought.

## Provider-specific extras (`extraBody`)

There are no built-in server tools. Inject any provider-specific top-level body
keys with `extraBody`:

```swift
OpenAILanguageModel(
  model: .gpt4o,
  auth: .apiKey(key),
  baseURL: URL(string: "https://openrouter.ai/api/v1")!,
  extraBody: ["plugins": [["id": "web"]]]   // OpenRouter web search
)
```

A key that collides with a field the bridge manages raises
`OpenAIError.extraBodyKeyCollision`; `model`, `messages`, `stream`, and
`stream_options` can never be set this way.

## Authentication

```swift
// Development. A bundled key is extractable from a shipping app.
.apiKey("...")

// Production via your own backend that adds the credential server-side.
OpenAILanguageModel(
  model: .gpt4o,
  auth: .proxied(headers: ["X-App-Token": "..."]),
  baseURL: URL(string: "https://api.yourapp.com/openai/v1")!
)
```



## Notes & limits

- **Single stream.** The bridge consumes one assistant stream; multi-choice
(`n>1`) completions are ignored except `index == 0`.
- **Usage.** Token usage is requested via `stream_options.include_usage`.
Providers that ignore it simply report no usage rather than fabricated counts.



## Example

```sh
OPENAI_API_KEY=<key> swift run OpenAIExample "What should I see in Kyoto?"
OPENAI_API_KEY=<key> OPENAI_BASE_URL=https://api.x.ai/v1 OPENAI_MODEL=grok-4 \
  swift run OpenAIExample "Top spaceflight news this week?"
```

