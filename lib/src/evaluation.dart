/// Bridges ServerSplitClient.getTreatmentWithConfig to OpenFeature's
/// FlagEvaluationResult.
///
/// This file is NOT exported from the public API barrel.
library;

import 'package:openfeature_dart_server_sdk/feature_provider.dart';
import 'package:splitio_server_side/splitio_server_side.dart';

import 'context.dart';
import 'types.dart';

/// Provider name, reported as the evaluator id on every result.
const providerName = 'split';

/// Evaluates [flagKey] for the targeting key (plus the optional
/// `bucketingKey`, see [splitKey]) in [context] and converts the treatment
/// with [parse].
///
/// Never throws: every failure is returned as an error result carrying
/// [defaultValue] and reason 'ERROR', so the OpenFeature client applies the
/// caller's fallback.
///  - empty [flagKey] or Split 'control' → [ErrorCode.FLAG_NOT_FOUND]
///  - context / parse failures → the [ProviderException]'s code
///
/// On success: reason 'TARGETING_MATCH', variant = treatment, and
/// flagMetadata `{'config': config ?? ''}`.
FlagEvaluationResult<T> evaluateTreatment<T>(
  ServerSplitClient client,
  String flagKey,
  T defaultValue,
  Map<String, dynamic>? context,
  T Function(String treatment) parse,
) {
  try {
    if (flagKey.isEmpty) {
      throw const ProviderException(
        'flagKey must be a non-empty string',
        code: ErrorCode.FLAG_NOT_FOUND,
      );
    }
    final consumer = transformContext(context);
    final result = client.getTreatmentWithConfig(
      splitKey(consumer),
      flagKey,
      attributes: consumer.attributes,
    );
    if (result.treatment == controlTreatment) {
      throw const ProviderException(
        controlValueErrorMessage,
        code: ErrorCode.FLAG_NOT_FOUND,
      );
    }
    return FlagEvaluationResult<T>(
      flagKey: flagKey,
      value: parse(result.treatment),
      reason: 'TARGETING_MATCH',
      variant: result.treatment,
      flagMetadata: {'config': result.config ?? ''},
      evaluatedAt: DateTime.now(),
      evaluatorId: providerName,
    );
  } on ProviderException catch (e) {
    return FlagEvaluationResult.error<T>(
      flagKey,
      defaultValue,
      e.code,
      e.message,
      evaluatorId: providerName,
    );
  }
}
