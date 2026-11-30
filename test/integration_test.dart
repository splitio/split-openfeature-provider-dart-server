import 'dart:async';

import 'package:openfeature_dart_server_sdk/evaluation_context.dart';
import 'package:openfeature_dart_server_sdk/feature_provider.dart';
import 'package:openfeature_dart_server_sdk/open_feature_api.dart';
import 'package:openfeature_dart_server_sdk/open_feature_event.dart';
import 'package:split_openfeature_provider_dart_server/split_openfeature_provider_dart_server.dart';
import 'package:splitio_server_side/splitio_server_side.dart'
    show EvaluationResult, Key;
import 'package:test/test.dart';

import 'support/fake_split_factory.dart';

void main() {
  late FakeSplitFactory factory;
  late OpenFeatureSplitProvider provider;
  late OpenFeatureAPI api;
  const ctx = EvaluationContext(
    targetingKey: 'k',
    attributes: {'trafficType': 'user'},
  );

  setUp(() {
    factory = FakeSplitFactory();
    provider = OpenFeatureSplitProvider(factory);
    api = OpenFeatureAPI();
  });

  tearDown(OpenFeatureAPI.resetInstance);

  Future<void> ready() {
    factory.splitClient.ready.complete();
    return api.setProviderAndWait(provider);
  }

  test('setProviderAndWait reaches READY', () async {
    factory.splitClient.results['f'] = const EvaluationResult(treatment: 'on');
    await ready();
    expect(provider.state, ProviderState.READY);
    final value = await api
        .getClient('it')
        .getBooleanFlag('f', defaultValue: false, context: ctx);
    expect(value, isTrue);
  });

  test('bucketingKey reaches the SDK as Key through the OF client', () async {
    factory.splitClient.results['f'] = const EvaluationResult(treatment: 'on');
    await ready();
    final value = await api
        .getClient('it')
        .getBooleanFlag(
          'f',
          defaultValue: false,
          context: const EvaluationContext(
            targetingKey: 'k',
            attributes: {'bucketingKey': 'b1', 'plan': 'pro'},
          ),
        );
    expect(value, isTrue);
    expect(
      factory.splitClient.lastKey,
      const Key(matchingKey: 'k', bucketingKey: 'b1'),
    );
    expect(factory.splitClient.lastAttributes, {'plan': 'pro'});
  });

  test('control returns default', () async {
    await ready();
    final value = await api
        .getClient('it')
        .getStringFlag('missing', defaultValue: 'fallback', context: ctx);
    expect(value, 'fallback');
  });

  test('ready timeout rejects setProviderAndWait', () async {
    final pending = api.setProviderAndWait(provider);
    factory.splitClient.timeout.complete();
    await expectLater(pending, throwsA(isA<ProviderException>()));
    expect(provider.state, ProviderState.ERROR);
  });

  test('configuration change reaches client.events', () async {
    await ready();
    final client = api.getClient('it');
    final received = client.events.firstWhere(
      (e) => e.type == OpenFeatureEventType.PROVIDER_CONFIGURATION_CHANGED,
    );
    factory.splitClient.updates.add(['f1']);
    final event = await received.timeout(const Duration(seconds: 1));
    expect(event.data, {
      'flagsChanged': ['f1'],
    });
  });

  test('client.track reaches the fake', () async {
    await ready();
    await api
        .getClient('it')
        .track(
          'purchase',
          context: ctx,
          trackingDetails: const TrackingEventDetails(value: 3),
        );
    final t = factory.splitClient.lastTrack!;
    expect(t.key, 'k');
    expect(t.trafficType, 'user');
    expect(t.eventType, 'purchase');
    expect(t.value, 3.0);
  });

  test('api shutdown destroys factory once', () async {
    await ready();
    await api.shutdownProvider();
    await OpenFeatureAPI.resetInstance();
    expect(factory.destroyCalls, 1);
    expect(provider.state, ProviderState.SHUTDOWN);
  });

  test('shutdown while setProviderAndWait pending settles', () async {
    final rejected = expectLater(
      api
          .setProviderAndWait(provider)
          .timeout(const Duration(milliseconds: 500)),
      throwsA(isA<ProviderException>()),
    );
    await Future<void>.delayed(Duration.zero);
    await provider.shutdown();
    await rejected;
  });
}
