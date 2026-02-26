# Repository Guidelines

## Project Structure & Module Organization
- `Sources/LegadoKit` contains the main Swift package code.
  - `Engine/` holds parsing and orchestration (`AnalyzeRule`, `WebBookEngine`, `RssEngine`).
  - `Engine/Analyzers/` contains CSS/XPath/JSONPath/Regex analyzers.
  - `Models/` and `Models/Rules/` define Codable domain models and rule payloads.
  - `Network/`, `JavaScript/`, `Protocols/`, and `Errors/` hold infrastructure and shared contracts.
- `Sources/CQuickJS`, `Sources/Fuzi`, and `Sources/Clibxml2` provide C/system interop dependencies.
- `Tests/LegadoKitTests` mirrors production modules (`Engine/`, `Models/`, etc.) and keeps fixtures in `Tests/LegadoKitTests/Fixtures`.

## Build, Test, and Development Commands
- `swift build` — compile all targets in debug mode.
- `swift build -c release` — build optimized artifacts.
- `swift test` — run the full test suite.
- `swift test --filter AnalyzeRuleTests` — run a focused suite while iterating.
- `swift package resolve` — refresh dependency resolution when `Package.swift` changes.

On Linux, ensure `libxml2` headers are installed (`libxml2-dev`) for `Clibxml2`.

## Coding Style & Naming Conventions
- Use Swift 6 conventions: 4-space indentation, no tabs, and descriptive names.
- Types/protocols: `UpperCamelCase`; properties/functions: `lowerCamelCase`; constants should be meaningful, not abbreviated.
- Keep files focused on one primary type or responsibility.
- Follow the existing organization pattern with `// MARK:` sections in larger files.

## Testing Guidelines
- This repo uses Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`), not XCTest.
- Name test files `*Tests.swift`; group assertions by behavior (parsing mode, URL resolution, JS bridge, etc.).
- Add or update fixtures under `Tests/LegadoKitTests/Fixtures` for parser/integration scenarios.
- Prefer deterministic tests with fixed HTML/JSON inputs and explicit expected outputs.

## Commit & Pull Request Guidelines
- Match current history style: concise, imperative subjects, often with phase context (example: `Phase 4: AnalyzeUrl and HTTP client wiring`).
- Keep each commit scoped to one logical change and include tests for behavior changes.
- PRs should include: purpose, key design notes, test evidence (`swift test` output), and linked issue(s) when applicable.
- For parser or networking changes, include a minimal example input/output in the PR description.
