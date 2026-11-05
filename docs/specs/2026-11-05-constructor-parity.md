# Spec: constructor parity with the JS server provider

Date: 2026-11-05. Package: `split_openfeature_provider_dart_server` 0.1.0 (unreleased).
Catalog row: META-02 (`catalogs/of-server.md`), feature `keyConstruction`.

## Problem

The JS server provider (`split-openfeature-provider-js` 1.3.0,
`src/lib/client-resolver.ts`) accepts three constructor inputs:

| JS input | JS behavior |
|---|---|
| SDK key `string` | builds `SplitFactory({ core: { authorizationKey } })`, uses `.client()` |
| Split factory | uses `factory.client()` |
| `{ splitClient }` | uses the client as-is |

`onClose` calls `client.destroy()` in every case.

The Dart provider accepts only a `SplitFactory`. So Dart users write one extra
line (`SplitFactory.create(...)`), and META-02 is scored N/A with
`keyConstruction: not_supported`.

## Goal

Accept the same three inputs as JS, with clear factory ownership, and without
copying the JS limits (key-only path has no config).

## API

One constructor, like JS. Dart has no union types, so `source` is `Object`
and its type is checked at runtime.

```dart
OpenFeatureSplitProvider(Object source, {SplitClientConfig? config});
```

| `source` | Behavior | `shutdown()` destroys |
|---|---|---|
| `String` | `SplitFactory.create(source, config ?? const SplitClientConfig())` | the factory |
| `SplitFactory` | uses `factory.client()` | the factory |
| `ServerSplitClient` | uses the client as-is | the client only; the caller must call `factory.destroy()` |
| anything else | `ArgumentError` (`source`) | n/a |

`config` passed with a factory or client throws `ArgumentError` (`config`)
instead of being silently ignored. The accepted types are documented in the
constructor's dartdoc, shown on hover and on pub.dev.

## Behavior

1. **Same provider behavior for all three.** Readiness, events, evaluation,
   tracking and shutdown are identical; only the source of the client and what
   `shutdown()` tears down differ.
2. **The SDK key source accepts a config** (unlike JS, which hard-codes it).
3. **Invalid SDK key.** No extra validation in the provider. `SplitFactory.create`
   logs the error and returns a no-op factory whose ready timeout fires after
   `config.sync.readyTimeout`, so `initialize` fails with `PROVIDER_ERROR`
   (`'Split SDK ready timed out'`), as with any other ready timeout.
4. **Client source ownership.** In Dart, `ServerSplitClient.destroy()` only
   flushes and closes the update stream; it does not stop synchronization.
   JS's `client.destroy()` on the main client stops the factory. To avoid a
   hidden leak, the README states that the caller destroys the factory.
5. **Shutdown stays idempotent** and rejects a pending `initialize` in all three
   cases.
6. **No default traffic type.** JS defaults `trafficType` to `user`; this
   provider still does not (TRK-06 unchanged, separate decision).

## Implementation

- `provider.dart`: replace the `SplitFactory _factory` field with
  `Future<void> Function() _destroy`, set per source
  (`factory.destroy` / `client.destroy`). The public constructor becomes a
  `factory` that switches on the source type.
- No new public exports: `SplitClientConfig` and `ServerSplitClient` come from
  `splitio_server_side`.

## Tests (`test/constructor_test.dart`)

- SDK key source with an invalid key and `readyTimeout: 1`: `initialize` fails
  with `PROVIDER_ERROR` / `'Split SDK ready timed out'`; `shutdown()` completes.
- SDK key source: metadata name is `split`; shutdown is idempotent.
- Client source: evaluates through the given client; `shutdown()` calls
  `client.destroy()` once and never the factory's `destroy()`.
- Factory source: unchanged (existing `provider_test.dart`).
- Unsupported source type, and `config` with a factory or client: `ArgumentError`.

## Docs

- README "Register the provider": show all three sources and who owns
  the factory. Replace behavior note "Injection-only constructor".
- CHANGELOG 0.1.0: one `Added` line.
- Validation skill: `keyConstruction: {status: supported}` in the server
  manifest; META-02 becomes applicable (SRC row).

## Out of scope

- Default traffic type (TRK-06).
- Client-side provider: matches JS web (factory only).
