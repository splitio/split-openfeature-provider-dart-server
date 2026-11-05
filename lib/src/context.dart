/// Transform an OpenFeature provider context map into a Split Consumer.
///
/// This file is NOT exported from the public API barrel.
library;

import 'package:openfeature_dart_server_sdk/feature_provider.dart';

import 'types.dart';

/// Transforms the map-based OpenFeature server context into a [Consumer].
///
/// - targetingKey: MUST be a non-empty String, otherwise throws
///   [ProviderException] with [ErrorCode.TARGETING_KEY_MISSING]. Split
///   server-side evaluation requires a key on every call.
/// - trafficType: optional and never defaulted. It only matters for `track()`
///   (see [transformTrackContext], which validates it strictly). Here it is
///   stripped from the attributes and kept only when it is a non-blank
///   String (verbatim); anything else becomes null without throwing.
/// - attributes: shallow copy of the context without targetingKey and
///   trafficType.
Consumer transformContext(Map<String, dynamic>? context) {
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
    ..remove('trafficType');

  return Consumer(
    targetingKey: targetingKey,
    trafficType:
        trafficTypeValue is String && trafficTypeValue.trim().isNotEmpty
        ? trafficTypeValue
        : null,
    attributes: attributes,
  );
}

/// Validates a `track()` call and returns the Split key and traffic type.
///
/// Throws [ProviderException]: empty [eventName] → [ErrorCode.PARSE_ERROR];
/// then the targetingKey rules of [transformContext]; then a missing
/// trafficType ([missingTrafficTypeMessage]) or a blank / non-String one
/// ([invalidTrafficTypeMessage]) → [ErrorCode.INVALID_CONTEXT].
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
  final consumer = transformContext(context);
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
