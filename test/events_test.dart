import 'dart:async';

import 'package:openfeature_dart_server_sdk/feature_provider.dart';
import 'package:openfeature_dart_server_sdk/provider_lifecycle.dart';
import 'package:split_openfeature_provider_dart_server/src/events.dart';
import 'package:test/test.dart';

import 'support/fake_split_client.dart';

void main() {
  late FakeSplitClient client;
  late StreamController<ProviderLifecycleEvent> sink;
  late List<ProviderLifecycleEvent> events;
  late List<String> calls;
  late SplitEventBridge bridge;

  setUp(() {
    client = FakeSplitClient();
    sink = StreamController<ProviderLifecycleEvent>(sync: true);
    events = [];
    calls = [];
    sink.stream.listen((e) {
      events.add(e);
      calls.add('event:${e.type.name}');
    });
    bridge = SplitEventBridge(
      client,
      sink,
      onReady: () => calls.add('onReady'),
      onTimeout: () => calls.add('onTimeout'),
    )..attach();
  });

  tearDown(() => bridge.detach());

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  test('ready emits PROVIDER_READY then onReady', () async {
    client.ready.complete();
    await flush();
    expect(calls, ['event:PROVIDER_READY', 'onReady']);
  });

  test('timeout emits PROVIDER_ERROR', () async {
    client.timeout.complete();
    await flush();
    expect(calls, ['event:PROVIDER_ERROR', 'onTimeout']);
    expect(events.single.errorCode, ErrorCode.GENERAL);
    expect(events.single.message, 'Split SDK ready timed out');
  });

  test('first wins', () async {
    client.ready.complete();
    client.timeout.complete();
    await flush();
    expect(calls, ['event:PROVIDER_READY', 'onReady']);
  });

  test('late ready after timeout recovers', () async {
    client.timeout.complete();
    await flush();
    client.ready.complete();
    await flush();
    expect(calls, [
      'event:PROVIDER_ERROR',
      'onTimeout',
      'event:PROVIDER_READY',
      'onReady',
    ]);
  });

  test('update emits PROVIDER_CONFIGURATION_CHANGED', () async {
    client.updates.add(['f1', 'f2']);
    await flush();
    final e = events.single;
    expect(e.type, ProviderLifecycleEventType.PROVIDER_CONFIGURATION_CHANGED);
    expect(e.message, 'Split flags updated');
    expect(e.data, {
      'flagsChanged': ['f1', 'f2'],
    });
  });

  test('update delivers changed names in flagsChanged', () async {
    client.updates.add(['f1', 'f2']);
    await flush();
    expect(events.single.flagsChanged, ['f1', 'f2']);
  });

  test('segment-only update has empty flagsChanged', () async {
    client.updates.add(<String>[]);
    await flush();
    expect(events.single.flagsChanged, isEmpty);
  });

  test('detach stops updates', () async {
    await bridge.detach();
    client.updates.add(['f1']);
    client.ready.complete();
    await flush();
    expect(events, isEmpty);
  });
}
