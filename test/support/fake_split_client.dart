import 'dart:async';

import 'package:splitio_server_side/splitio_server_side.dart';

/// Recorded arguments of a ServerSplitClient.track call.
typedef TrackCall = ({
  Object key,
  String trafficType,
  String eventType,
  double? value,
  Map<String, Object?>? properties,
});

/// Controllable fake of the Split server-side client.
///
/// Treatments are programmed via [results]; unknown flags return 'control'.
/// Readiness is driven by [ready] / [timeout]; updates by [updates].
final class FakeSplitClient implements ServerSplitClient {
  final Map<String, EvaluationResult> results = {};
  final Completer<void> ready = Completer<void>();
  final Completer<void> timeout = Completer<void>();
  final StreamController<List<String>> updates =
      StreamController<List<String>>.broadcast();

  int evaluationCalls = 0;
  Object? lastKey;
  String? lastFlag;
  Map<String, Object?>? lastAttributes;
  TrackCall? lastTrack;
  int destroyCalls = 0;

  /// When set, decides the result of every evaluation (e.g. to mimic the
  /// SDK's own key validation); otherwise [results] is used.
  EvaluationResult Function(Object key, String flag)? onEvaluate;

  @override
  EvaluationResult getTreatmentWithConfig(
    Object key,
    String flag, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) {
    evaluationCalls++;
    lastKey = key;
    lastFlag = flag;
    lastAttributes = attributes;
    final custom = onEvaluate;
    if (custom != null) return custom(key, flag);
    return results[flag] ?? const EvaluationResult(treatment: 'control');
  }

  @override
  String getTreatment(
    Object key,
    String flag, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) => getTreatmentWithConfig(key, flag, attributes: attributes).treatment;

  @override
  Map<String, String> getTreatments(
    Object key,
    List<String> flags, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) => const {};

  @override
  Map<String, String> getTreatmentsByFlagSets(
    Object key,
    List<String> flagSets, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) => const {};

  @override
  Map<String, EvaluationResult> getTreatmentsWithConfig(
    Object key,
    List<String> flags, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) => const {};

  @override
  Map<String, EvaluationResult> getTreatmentsWithConfigByFlagSets(
    Object key,
    List<String> flagSets, {
    Map<String, Object?>? attributes,
    EvaluationOptions? opts,
  }) => const {};

  @override
  bool track(
    Object key,
    String trafficType,
    String eventType, {
    double? value,
    Map<String, Object?>? properties,
  }) {
    lastTrack = (
      key: key,
      trafficType: trafficType,
      eventType: eventType,
      value: value,
      properties: properties,
    );
    return true;
  }

  @override
  Future<void> whenReady() => ready.future;

  @override
  Future<void> whenTimeout() => timeout.future;

  @override
  Stream<List<String>> whenUpdated() => updates.stream;

  @override
  Future<void> flush() async {}

  @override
  Future<void> destroy() async {
    destroyCalls++;
  }
}
