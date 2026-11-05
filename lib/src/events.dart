/// Bridges ServerSplitClient readiness and update signals to OpenFeature
/// provider lifecycle events.
///
/// This file is NOT exported from the public API barrel.
library;

import 'dart:async';

import 'package:openfeature_dart_server_sdk/feature_provider.dart';
import 'package:openfeature_dart_server_sdk/provider_lifecycle.dart';
import 'package:splitio_server_side/splitio_server_side.dart';

import 'types.dart';

/// PROVIDER_ERROR emitted when shutdown aborts a pending initialize.
ProviderLifecycleEvent shutDownEvent() => ProviderLifecycleEvent(
  ProviderLifecycleEventType.PROVIDER_ERROR,
  shutDownError.message,
  errorCode: ErrorCode.GENERAL,
);

/// Translates Split SDK signals into [ProviderLifecycleEvent]s on [_sink].
///
///  - `whenReady` → PROVIDER_READY, then [_onReady] (also after a timeout,
///    so a late ready recovers the provider).
///  - `whenTimeout` before ready → PROVIDER_ERROR (GENERAL), then
///    [_onTimeout].
///  - `whenUpdated` → PROVIDER_CONFIGURATION_CHANGED with the changed flag
///    names in `flagsChanged` (also kept in `data` as `{'flagsChanged': names}`).
///
/// Every event is emitted before its callback runs.
final class SplitEventBridge {
  /// Creates a bridge from [_client] to [_sink]; call [attach] to start.
  SplitEventBridge(
    this._client,
    this._sink, {
    required this._onReady,
    required this._onTimeout,
  });

  final ServerSplitClient _client;
  final StreamController<ProviderLifecycleEvent> _sink;
  final void Function() _onReady;
  final void Function() _onTimeout;
  StreamSubscription<List<String>>? _updates;
  bool _ready = false;
  bool _detached = false;

  /// Starts listening to the client's readiness and update signals.
  void attach() {
    _client.whenReady().then((_) {
      if (_detached) return;
      _ready = true;
      _emit(ProviderLifecycleEventType.PROVIDER_READY, 'Split SDK is ready');
      _onReady();
    });
    _client.whenTimeout().then((_) {
      if (_detached || _ready) return;
      _emit(
        ProviderLifecycleEventType.PROVIDER_ERROR,
        readyTimedOutMessage,
        errorCode: ErrorCode.GENERAL,
      );
      _onTimeout();
    });
    _updates = _client.whenUpdated().listen((names) {
      _emit(
        ProviderLifecycleEventType.PROVIDER_CONFIGURATION_CHANGED,
        'Split flags updated',
        data: {'flagsChanged': names},
        flagsChanged: names,
      );
    });
  }

  /// Stops forwarding signals; pending readiness signals are ignored.
  Future<void> detach() async {
    _detached = true;
    await _updates?.cancel();
    _updates = null;
  }

  void _emit(
    ProviderLifecycleEventType type,
    String message, {
    Object? data,
    List<String>? flagsChanged,
    ErrorCode? errorCode,
  }) {
    if (_detached || _sink.isClosed) return;
    _sink.add(
      ProviderLifecycleEvent(
        type,
        message,
        data: data,
        flagsChanged: flagsChanged,
        errorCode: errorCode,
      ),
    );
  }
}
