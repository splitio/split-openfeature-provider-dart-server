# AGENTS.md

## Project Overview

**Split OpenFeature Provider for Dart (server-side)** — a pure-Dart package
that adapts an **injected** Split server-side `SplitFactory`
(`splitio_server_side`) to the `FeatureProvider` contract of
`openfeature_dart_server_sdk`.

Package name: **`split_openfeature_provider_dart_server`**
Paradigm: **server-side / dynamic-context** OpenFeature (key passed per call).
Target platform: **Dart VM** (same as `splitio_server_side`).

The design contract (decisions D1–D21) lives in
`docs/superpowers/plans/2026-10-28-split-openfeature-provider-dart-server.md`.

## Sibling repos (read, never edit from here)

| Repo | Role |
| --- | --- |
| `../split-openfeature-provider-dart-client` | Primary alignment target (layout, messages, parsers, track rules) |
| `../split-openfeature-provider-js` | Node server provider — server-side reference |
| `../dart-server-sdk/packages/openfeature_dart_server_sdk` | OF interfaces we implement (`FeatureProvider`, `ProviderEventSource`) |
| `../harness/dart-client/packages/splitio_server_side` | Split SDK we wrap (`SplitFactory`, `ServerSplitClient`) |
| `../harness/testing-dart-server` | e2e harness (owned separately) |

## Commands

- Install: `dart pub get`
- Test: `dart test`
- Lint: `dart analyze`
- Format: `dart format .` (check: `dart format --set-exit-if-changed .`)
- Gate before every commit: `dart format --set-exit-if-changed . && dart analyze && dart test`

Local development against sibling checkouts uses a **gitignored**
`pubspec_overrides.yaml`:

```yaml
dependency_overrides:
  splitio_server_side:
    path: ../harness/dart-client/packages/splitio_server_side
  splitio_commons:
    path: ../harness/dart-client/packages/splitio_commons
  openfeature_dart_server_sdk:
    path: ../dart-server-sdk/packages/openfeature_dart_server_sdk
```

## Git Workflow

- Branches: `feature/<description>` or `fix/<description>`. Default branch `main`.
- Commit format: `feat|fix|chore|test|docs|refactor: Description`.
- **Never add `Co-Authored-By` lines** to commit messages (mirrors `dart-client`).

## DOs

- Keep the layout `lib/src/{version,types,context,parsers,evaluation,events,provider}.dart`, one test file per module.
- Export only `OpenFeatureSplitProvider` from the barrel.
- `///` doc comments on every public symbol; update `CHANGELOG.md` for user-facing changes.
- Keep SDK dependencies as caret ranges — the provider version must stay decoupled from SDK versions.
- Bump `version:` in `pubspec.yaml` and `lib/src/version.dart` together.

## DON'Ts

- Never construct a `SplitFactory` inside `lib/` — it is always injected.
- Never leak `splitio_*` types through the public API beyond the constructor parameter.
- Never extend `CachedFeatureProvider` (would swallow impressions and ignore updates).
- Never default `trafficType` — it is required only by `track()`.
- Never add dependencies beyond the two SDKs (+ `lints`/`test`) without user sign-off.
- Never run `dart pub publish` without user confirmation.
- Never edit sibling repos from this workflow.

## Dart Guidelines

- `final class` for concrete types; `abstract interface class` for contracts.
- No `dart:html`, `dart:mirrors`, `dart:ffi`, codegen.
- Class size: 200 LOC hard limit, 150 soft.
- TDD: failing test first, RED → GREEN → REFACTOR; Tidy First.
