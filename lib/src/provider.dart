/// The OpenFeature provider backed by an injected Split server-side SDK.
library;

import 'dart:async';

import 'package:openfeature_dart_server_sdk/feature_provider.dart';
import 'package:openfeature_dart_server_sdk/provider_lifecycle.dart';
import 'package:splitio_server_side/splitio_server_side.dart';

import 'context.dart';
import 'evaluation.dart';
import 'events.dart';
import 'parsers.dart';
import 'types.dart';
import 'version.dart';

/// OpenFeature [FeatureProvider] that evaluates flags with the Split
/// server-side SDK.
final class OpenFeatureSplitProvider
    implements FeatureProvider, ProviderEventSource {
  /// Creates the provider from [source], which must be one of:
  ///
  /// * `String`: a server-side SDK key. The provider creates the factory with
  ///   `SplitFactory.create(source, config)` and [shutdown] destroys it.
  /// * [SplitFactory]: [shutdown] destroys the factory.
  /// * [ServerSplitClient]: [shutdown] destroys the client only; the caller
  ///   still owns and must destroy the factory.
  ///
  /// [config] is only accepted with an SDK key. Throws [ArgumentError] for any
  /// other [source] type, or when [config] is passed with a factory or client.
  ///
  /// ```dart
  /// OpenFeatureSplitProvider('SDK_KEY');
  /// OpenFeatureSplitProvider('SDK_KEY', config: const SplitClientConfig());
  /// OpenFeatureSplitProvider(factory);
  /// OpenFeatureSplitProvider(factory.client());
  /// ```
  factory OpenFeatureSplitProvider(Object source, {SplitClientConfig? config}) {
    if (config != null && source is! String) {
      throw ArgumentError.value(
        config,
        'config',
        'is only accepted with an SDK key',
      );
    }
    return switch (source) {
      final String sdkKey => OpenFeatureSplitProvider._fromFactory(
        SplitFactory.create(sdkKey, config ?? const SplitClientConfig()),
      ),
      final SplitFactory factory => OpenFeatureSplitProvider._fromFactory(
        factory,
      ),
      final ServerSplitClient client => OpenFeatureSplitProvider._(
        client,
        client.destroy,
      ),
      _ => throw ArgumentError.value(
        source,
        'source',
        'must be a String (SDK key), SplitFactory or ServerSplitClient, '
            'got ${source.runtimeType}',
      ),
    };
  }

  OpenFeatureSplitProvider._fromFactory(SplitFactory factory)
    : this._(factory.client(), factory.destroy);

  OpenFeatureSplitProvider._(this._client, this._destroy);

  final ServerSplitClient _client;
  final Future<void> Function() _destroy;
  final _events = StreamController<ProviderLifecycleEvent>.broadcast();
  ProviderState _state = ProviderState.NOT_READY;
  SplitEventBridge? _bridge;
  Future<void>? _init;
  Completer<void>? _pendingInit;
  Future<void>? _shutdown;

  @override
  String get name => providerName;

  @override
  ProviderState get state => _state;

  @override
  ProviderConfig get config => const ProviderConfig();

  @override
  ProviderMetadata get metadata =>
      const ProviderMetadata(name: providerName, version: packageVersion);

  @override
  Stream<ProviderLifecycleEvent> get providerEvents => _events.stream;

  /// Waits for the Split SDK to be ready. Memoized: every call returns the
  /// same future. Fails with GENERAL when the SDK times out first.
  @override
  Future<void> initialize([Map<String, dynamic>? config]) {
    if (_state == ProviderState.SHUTDOWN) {
      return Future.error(shutDownError);
    }
    return _init ??= _start();
  }

  @override
  Future<void> connect() => initialize();

  Future<void> _start() {
    final done = _pendingInit = Completer<void>();
    _bridge = SplitEventBridge(
      _client,
      _events,
      onReady: () {
        _state = ProviderState.READY;
        if (!done.isCompleted) done.complete();
      },
      onTimeout: () {
        _state = ProviderState.ERROR;
        if (!done.isCompleted) done.completeError(readyTimedOutError);
      },
    )..attach();
    return done.future;
  }

  @override
  Future<FlagEvaluationResult<bool>> getBooleanFlag(
    String flagKey,
    bool defaultValue, {
    Map<String, dynamic>? context,
  }) async => _evaluate(flagKey, defaultValue, context, parseBooleanTreatment);

  @override
  Future<FlagEvaluationResult<String>> getStringFlag(
    String flagKey,
    String defaultValue, {
    Map<String, dynamic>? context,
  }) async => _evaluate(flagKey, defaultValue, context, (t) => t);

  @override
  Future<FlagEvaluationResult<int>> getIntegerFlag(
    String flagKey,
    int defaultValue, {
    Map<String, dynamic>? context,
  }) async => _evaluate(flagKey, defaultValue, context, parseValidInt);

  @override
  Future<FlagEvaluationResult<double>> getDoubleFlag(
    String flagKey,
    double defaultValue, {
    Map<String, dynamic>? context,
  }) async => _evaluate(flagKey, defaultValue, context, parseValidDouble);

  @override
  Future<FlagEvaluationResult<Map<String, dynamic>>> getObjectFlag(
    String flagKey,
    Map<String, dynamic> defaultValue, {
    Map<String, dynamic>? context,
  }) async => _evaluate(flagKey, defaultValue, context, parseValidJsonObject);

  FlagEvaluationResult<T> _evaluate<T>(
    String flagKey,
    T defaultValue,
    Map<String, dynamic>? context,
    T Function(String) parse,
  ) {
    if (_state != ProviderState.READY) {
      return FlagEvaluationResult.error(
        flagKey,
        defaultValue,
        ErrorCode.PROVIDER_NOT_READY,
        notReadyMessage,
        evaluatorId: providerName,
      );
    }
    return evaluateTreatment(_client, flagKey, defaultValue, context, parse);
  }

  /// Sends a Split track event. Requires a non-empty event name, a
  /// `targetingKey` and a `trafficType` on [evaluationContext].
  @override
  Future<void> track(
    String trackingEventName, {
    Map<String, dynamic>? evaluationContext,
    TrackingEventDetails? trackingDetails,
  }) async {
    final target = transformTrackContext(trackingEventName, evaluationContext);
    _client.track(
      target.key,
      target.trafficType,
      trackingEventName,
      value: trackingDetails?.value?.toDouble(),
      properties: trackingDetails?.attributes,
    );
  }

  /// Destroys the Split factory (only the client when created from a client)
  /// and closes [providerEvents]. Idempotent.
  @override
  Future<void> shutdown() => _shutdown ??= _close();

  Future<void> _close() async {
    _state = ProviderState.SHUTDOWN;
    await _bridge?.detach();
    final pending = _pendingInit;
    if (pending != null && !pending.isCompleted) {
      _events.add(shutDownEvent());
      pending.completeError(shutDownError);
    }
    await _destroy();
    await _events.close();
  }
}
