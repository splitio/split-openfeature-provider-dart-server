/// Internal types and constants for the Split OpenFeature provider.
///
/// This file is NOT exported from the public API barrel.
library;

import 'package:openfeature_dart_server_sdk/feature_provider.dart';

/// The literal Split treatment string that means "no flag / evaluation
/// failed". Callers translate this into ErrorCode.FLAG_NOT_FOUND.
const controlTreatment = 'control';

/// Error message surfaced when Split returns the control treatment.
const controlValueErrorMessage = 'Received the "control" value from Split.';

/// Error message used when the evaluation context lacks a usable targetingKey.
const targetingKeyMissingMessage =
    "EvaluationContext requires a non-empty String 'targetingKey'.";

/// Error message used when the context has a present-but-invalid trafficType.
const invalidTrafficTypeMessage =
    "EvaluationContext requires a non-empty String 'trafficType' attribute.";

/// Error message used when track() is called without a trafficType.
const missingTrafficTypeMessage =
    "track() requires a 'trafficType' attribute on the EvaluationContext.";

/// Prefix of every warning the provider prints.
const logPrefix = '[split_openfeature_provider]';

/// Warning printed when the reserved `bucketingKey` attribute is not a String.
/// Never includes the value.
const bucketingKeyNotStringMessage =
    "Ignoring 'bucketingKey': value is not a String. "
    'Evaluating with the targeting key only.';

/// Warning printed when the reserved `bucketingKey` attribute is blank.
/// Never includes the value.
const bucketingKeyBlankMessage =
    "Ignoring 'bucketingKey': value is blank. "
    'Evaluating with the targeting key only.';

/// Error message used when evaluating before the Split SDK is ready.
const notReadyMessage = 'Split SDK is not ready';

/// Error message used when track() is called with an empty event name.
const missingEventNameMessage = 'Missing eventName, required to track';

/// Error message used when the Split SDK times out before becoming ready.
const readyTimedOutMessage = 'Split SDK ready timed out';

/// Error thrown by initialize() after shutdown().
const shutDownError = ProviderException(
  'Provider has been shut down',
  code: ErrorCode.GENERAL,
);

/// Error thrown by initialize() when the SDK ready timeout fires first.
const readyTimedOutError = ProviderException(
  readyTimedOutMessage,
  code: ErrorCode.GENERAL,
);

/// Targeting key, traffic type, bucketing key and Split attributes extracted
/// from an OpenFeature evaluation context. Not part of the public API.
final class Consumer {
  const Consumer({
    required this.targetingKey,
    required this.trafficType,
    required this.attributes,
    this.bucketingKey,
  });

  /// Split matching key, passed per call to `ServerSplitClient`.
  final String targetingKey;

  /// Split traffic type. Nullable; required only when calling track().
  final String? trafficType;

  /// Split bucketing key: the trimmed reserved `bucketingKey` attribute, or
  /// null when it is absent or invalid (blank / not a String).
  final String? bucketingKey;

  /// Everything on the context other than targetingKey / trafficType /
  /// bucketingKey — forwarded to Split as evaluation attributes.
  final Map<String, Object?> attributes;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Consumer &&
          targetingKey == other.targetingKey &&
          trafficType == other.trafficType &&
          bucketingKey == other.bucketingKey &&
          _mapEquals(attributes, other.attributes);

  @override
  int get hashCode => Object.hash(
    targetingKey,
    trafficType,
    bucketingKey,
    _mapHash(attributes),
  );

  @override
  String toString() =>
      'Consumer(targetingKey: $targetingKey, '
      'trafficType: $trafficType, '
      'bucketingKey: $bucketingKey, '
      'attributes: $attributes)';
}

/// Shallow map equality helper for Consumer.attributes.
bool _mapEquals(Map<String, Object?> a, Map<String, Object?> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final key in a.keys) {
    if (!b.containsKey(key)) return false;
    if (a[key] != b[key]) return false;
  }
  return true;
}

/// Order-independent hash for Consumer.attributes.
int _mapHash(Map<String, Object?> m) {
  var h = 0;
  for (final entry in m.entries) {
    h ^= Object.hash(entry.key, entry.value);
  }
  return h;
}
