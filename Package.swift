// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "OpenAIForFoundationModels",
  // Every OS where Foundation Models supports server-side language models.
  // Spelled as strings because the .v27 constants require tools-version 6.4.
  // watchOS is deferred for v1.
  platforms: [
    .iOS("27.0"), .macOS("27.0"), .visionOS("27.0"),
  ],
  products: [
    .library(name: "OpenAIForFoundationModels", targets: ["OpenAIForFoundationModels"])
  ],
  targets: [
    // Internal OpenAI-compatible Chat Completions client. No FoundationModels
    // dependency — usable on its own.
    .target(name: "OpenAICompatAPI"),

    // FoundationModels ↔ Chat Completions bridge.
    .target(
      name: "OpenAIForFoundationModels",
      dependencies: ["OpenAICompatAPI"]
    ),

    // Runnable usage example (`swift run OpenAIExample`). Deliberately not a
    // product — it exists to document the SDK, not to be depended on.
    .executableTarget(
      name: "OpenAIExample",
      dependencies: ["OpenAIForFoundationModels"],
      path: "Examples/OpenAIExample"
    ),

    .testTarget(
      name: "OpenAICompatAPITests",
      dependencies: ["OpenAICompatAPI"]
    ),
    .testTarget(
      name: "OpenAIForFoundationModelsTests",
      dependencies: ["OpenAIForFoundationModels"]
    ),
  ]
)
