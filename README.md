# Split OpenFeature Provider for Dart (server-side)

Adapts the Split Dart server-side SDK (`splitio_server_side`) to the
OpenFeature [`FeatureProvider`](https://openfeature.dev/docs/reference/concepts/provider)
contract defined by `openfeature_dart_server_sdk`.

## Overview

This provider lets you evaluate Split feature flags through OpenFeature's
standard server-side (dynamic-context) API: one provider serves every user,
and the targeting key is passed on each evaluation.

The provider can be created from an SDK key, a Split factory, or a Split
client.

## Getting started

### Add the dependency

Both `openfeature_dart_server_sdk` and `splitio_server_side` are peer packages
and must be declared alongside this provider. The minimum supported
`openfeature_dart_server_sdk` is **0.0.26** (the first version whose
`ProviderLifecycleEvent` carries `flagsChanged`); 0.1.x is supported.

```yaml
dependencies:
  split_openfeature_provider_dart_server: ^0.2.0
  openfeature_dart_server_sdk: '>=0.0.26'
  splitio_server_side: '>=1.0.0'
```

### Register the Split provider with OpenFeature using the SDK key

```dart
import 'package:openfeature_dart_server_sdk/open_feature_api.dart';
import 'package:split_openfeature_provider_dart_server/split_openfeature_provider_dart_server.dart';

Future<void> main() async {
  final provider = OpenFeatureSplitProvider('SERVER_SIDE_SDK_KEY');

  // Waits for the Split SDK to become ready; throws on ready timeout.
  await OpenFeatureAPI().setProviderAndWait(provider);

  final client = OpenFeatureAPI().getClient('my-service');
}
```

Pass `config: SplitClientConfig(...)` to customize the SDK (only accepted with
an SDK key). Shutting the provider down destroys the factory it created.

### Register the Split provider with OpenFeature using a Split factory

```dart
import 'package:splitio_server_side/splitio_server_side.dart'
    show SplitFactory, SplitClientConfig;

final factory = SplitFactory.create(
  'SERVER_SIDE_SDK_KEY',
  const SplitClientConfig(),
);
await OpenFeatureAPI().setProviderAndWait(OpenFeatureSplitProvider(factory));
```

Shutting the provider down destroys the factory.

### Register the Split provider with OpenFeature using a Split client

```dart
final factory = SplitFactory.create(
  'SERVER_SIDE_SDK_KEY',
  const SplitClientConfig(),
);
await OpenFeatureAPI().setProviderAndWait(
  OpenFeatureSplitProvider(factory.client()),
);
```

Shutting the provider down destroys only the client; call
`factory.destroy()` yourself.

Any other argument type throws an `ArgumentError`.

## Evaluating flags

Every evaluation needs an `EvaluationContext` with a non-empty
`targetingKey` — it identifies the subject of evaluation. A missing key
returns the default value with `TARGETING_KEY_MISSING`.

```dart
final showBanner = await client.getBooleanFlag(
  'show_banner',
  defaultValue: false,
  context: const EvaluationContext(targetingKey: 'user-123', attributes: {}),
);
```

Attributes on the `EvaluationContext` (other than `trafficType` and
`bucketingKey`) are forwarded to Split as evaluation attributes.

### Bucketing key

Split can bucket on a key other than the targeting key (Split "bucketing
key"). Set the reserved `bucketingKey` attribute (a non-blank String) on the
`EvaluationContext`; the provider then evaluates with
`Key(matchingKey: targetingKey, bucketingKey: bucketingKey)`. The targeting
key is still required and is still used for targeting rules, segments and
individual targets; `track` keeps using the targeting key only.

```dart
final variant = await client.getStringFlag(
  'my_flag',
  defaultValue: 'default',
  context: const EvaluationContext(
    targetingKey: 'user-123',
    attributes: {'bucketingKey': 'account-42'},
  ),
);
```

- `bucketingKey` is never forwarded to Split as a targeting attribute. Only
  the exact name is reserved: `BucketingKey` or `bucketing_key` are ordinary
  attributes.
- A blank or non-String `bucketingKey` is ignored with a warning printed as
  `[split_openfeature_provider] Ignoring 'bucketingKey': ...` (the targeting
  key is used alone). The warning never includes the value.
- Leading/trailing whitespace is trimmed. The length is not checked by the
  provider: a value longer than 250 characters is rejected by the Split SDK
  and the evaluation returns the default value (`control`, error code
  `FLAG_NOT_FOUND`).

### Evaluate with details

Use the `get*Details` variants to retrieve the value alongside variant,
reason, error code, and flag metadata. This provider exposes the raw Split
treatment config JSON string under `flagMetadata['config']`.

```dart
final details = await client.getBooleanDetails(
  'bool_flag',
  context: const EvaluationContext(targetingKey: 'user-123', attributes: {}),
);
final config = details.flagMetadata['config']; // raw JSON string, or ''
```

### Treatment parsing

| OpenFeature method              | Accepted treatments                                        |
| ------------------------------- | ---------------------------------------------------------- |
| `getBooleanFlag` / Details      | `'on'`, `'true'` → `true`; `'off'`, `'false'` → `false`    |
| `getStringFlag` / Details       | Any Split treatment string                                 |
| `getIntegerFlag` / Details      | Any string parseable by `int.tryParse`                     |
| `getDoubleFlag` / Details       | Any string parseable by `double.tryParse` (NaN rejected)   |
| `getObjectFlag`                 | Any JSON object literal (arrays, scalars, `null` rejected) |

Boolean matching is case-insensitive. Any treatment that fails to parse
(e.g. `'32abc'`, `'1.5'` for an integer, `[1,2]` or `null` for an object)
returns the default with `PARSE_ERROR`. A Split `'control'` treatment returns
the default with `FLAG_NOT_FOUND`.

## Provider events

- Split SDK ready → `PROVIDER_READY`, also when it becomes ready after a
  timeout. Before that, evaluations return the default with
  `PROVIDER_NOT_READY`.
- Split SDK ready timeout → `PROVIDER_ERROR` (`'Split SDK ready timed out'`).
- Split flag and segment updates → `PROVIDER_CONFIGURATION_CHANGED` with the
  changed flag names in `event.flagsChanged` (empty for segment updates).

Events carry no ready/update metadata, and there is no `PROVIDER_STALE`
(no ready-from-cache signal). The OpenFeature SDK delivers `PROVIDER_READY`
twice (once from the provider and once from the SDK itself).

```dart
client.events.listen((event) {
  if (event.type == OpenFeatureEventType.PROVIDER_CONFIGURATION_CHANGED) {
    print('Flags changed: ${event.flagsChanged}');
  }
});
```

## Tracking

`track` forwards to Split's event tracker. The event name must be non-empty
and the `EvaluationContext` MUST carry a `targetingKey` and a non-empty String
`trafficType` attribute. It is never defaulted, and it is ignored on
evaluation.

```dart
await client.track(
  'checkout.completed',
  context: const EvaluationContext(
    targetingKey: 'user-123',
    attributes: {'trafficType': 'account'},
  ),
  trackingDetails: const TrackingEventDetails(
    value: 19.99,
    attributes: {'plan': 'pro'},
  ),
);
```

`TrackingEventDetails.value` is forwarded as a double; its `attributes` are
forwarded as Split event properties. The OpenFeature client's `track()`
catches and logs provider errors (e.g. a missing `trafficType`).

## Shutting down

`shutdown` is idempotent: it stops forwarding Split events, destroys the
Split factory (only the client when created from a client), and closes the
event stream. `initialize` after shutdown is rejected.

```dart
await OpenFeatureAPI().shutdownProvider();
```

## Platform support

Dart VM, the same platform as `splitio_server_side`.

## Submitting issues

The Split team monitors all issues submitted to this
[issue tracker](https://github.com/splitio/split-openfeature-provider-dart-server/issues).
We encourage you to use it for bug reports, feature requests, and questions.

## Contributing

Please see
[AGENTS.md](https://github.com/splitio/split-openfeature-provider-dart-server/blob/main/AGENTS.md) for the development commands and
conventions. Run `dart format --set-exit-if-changed . && dart analyze && dart test`
before opening a pull request.

## License

Licensed under the Apache License, Version 2.0. See
[Apache License](http://www.apache.org/licenses/).

## About Split

Split is the leading Feature Delivery Platform for engineering teams that want
to confidently deploy features as fast as they can develop them. Learn more at
[split.io](https://www.split.io/).
