/// Transform an OpenFeature provider context map into a Split Consumer.
///
/// This file is NOT exported from the public API barrel.
library;

import 'package:openfeature_dart_server_sdk/feature_provider.dart';
import 'package:splitio_server_side/splitio_server_side.dart' show Key;

import 'types.dart';

/// Reserved context attribute carrying the Split bucketing key.
const bucketingKeyAttribute = 'bucketingKey';

/// Transforms the map-based OpenFeature server context into a [Consumer].
///
/// - targetingKey: MUST be a non-empty String, otherwise throws
///   [ProviderException] with [ErrorCode.TARGETING_KEY_MISSING]. Split
///   server-side evaluation requires a key on every call.
/// - trafficType: optional and never defaulted. It only matters for `track()`
///   (see [transformTrackContext], which validates it strictly). Here it is
///   stripped from the attributes and kept only when it is a non-blank
///   String (verbatim); anything else becomes null without throwing.
/// - bucketingKey: optional, exact name only (`BucketingKey` and
///   `bucketing_key` stay ordinary attributes). Read only after the
///   targetingKey check; see [readBucketingKey]. Always stripped from the
///   attributes, valid or not.
/// - attributes: shallow copy of the context without targetingKey,
///   trafficType and bucketingKey.
Consumer transformContext(Map<String, dynamic>? context) =>
    _transform(context, warn: true);

Consumer _transform(Map<String, dynamic>? context, {required bool warn}) {
  final targetingKey = context?['targetingKey'];
  if (targetingKey is! String || targetingKey.isEmpty) {
    throw const ProviderException(
      targetingKeyMissingMessage,
      code: ErrorCode.TARGETING_KEY_MISSING,
    );
  }

  final trafficTypeValue = context!['trafficType'];

  final attributes = Map<String, Object?>.from(context)
    ..remove('targetingKey')
    ..remove('trafficType')
    ..remove(bucketingKeyAttribute);

  return Consumer(
    targetingKey: targetingKey,
    trafficType:
        trafficTypeValue is String && trafficTypeValue.trim().isNotEmpty
        ? trafficTypeValue
        : null,
    bucketingKey: readBucketingKey(context[bucketingKeyAttribute], warn: warn),
    attributes: attributes,
  );
}

/// Validates the reserved `bucketingKey` value (CONTRACT C2, in order):
/// null → null; not a String → null + warning; blank after `trim()` → null +
/// warning; otherwise the trimmed value. Length is left to the Split SDK
/// (over 250 chars it returns 'control'). Warnings (only when [warn]) name
/// `bucketingKey` and the reason, never the value.
String? readBucketingKey(Object? value, {bool warn = true}) {
  if (value == null) return null;
  if (value is! String) {
    if (warn) _warn(bucketingKeyNotStringMessage);
    return null;
  }
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    if (warn) _warn(bucketingKeyBlankMessage);
    return null;
  }
  return trimmed;
}

/// The Split key for [consumer]: the plain targeting key String when there
/// is no bucketing key (unchanged behavior), otherwise
/// `Key(matchingKey: targetingKey, bucketingKey: bucketingKey)`.
Object splitKey(Consumer consumer) {
  final bucketingKey = consumer.bucketingKey;
  return bucketingKey == null
      ? consumer.targetingKey
      : Key(matchingKey: consumer.targetingKey, bucketingKey: bucketingKey);
}

void _warn(String message) => print('$logPrefix $message');

/// Validates a `track()` call and returns the Split key and traffic type.
///
/// Throws [ProviderException]: empty [eventName] → [ErrorCode.PARSE_ERROR];
/// then the targetingKey rules of [transformContext]; then a missing
/// trafficType ([missingTrafficTypeMessage]) or a blank / non-String one
/// ([invalidTrafficTypeMessage]) → [ErrorCode.INVALID_CONTEXT].
/// `bucketingKey` is ignored here (tracking uses the targeting key only) and
/// never logs a warning.
({String key, String trafficType}) transformTrackContext(
  String eventName,
  Map<String, dynamic>? context,
) {
  if (eventName.isEmpty) {
    throw const ProviderException(
      missingEventNameMessage,
      code: ErrorCode.PARSE_ERROR,
    );
  }
  final consumer = _transform(context, warn: false);
  final raw = context!['trafficType'];
  if (raw == null) {
    throw const ProviderException(
      missingTrafficTypeMessage,
      code: ErrorCode.INVALID_CONTEXT,
    );
  }
  final trafficType = consumer.trafficType;
  if (trafficType == null) {
    throw const ProviderException(
      invalidTrafficTypeMessage,
      code: ErrorCode.INVALID_CONTEXT,
    );
  }
  return (key: consumer.targetingKey, trafficType: trafficType);
}
