import 'package:openfeature_dart_server_sdk/feature_provider.dart';
import 'package:openfeature_dart_server_sdk/provider_lifecycle.dart';
import 'package:split_openfeature_provider_dart_server/split_openfeature_provider_dart_server.dart';
import 'package:split_openfeature_provider_dart_server/src/version.dart';
import 'package:splitio_server_side/splitio_server_side.dart'
    show EvaluationResult;
import 'package:test/test.dart';

import 'support/fake_split_factory.dart';

Matcher _providerError(ErrorCode code, [Object? message]) =>
    isA<ProviderException>()
        .having((e) => e.code, 'code', code)
        .having((e) => e.message, 'message', message ?? anything);

void main() {
  late FakeSplitFactory factory;
  late OpenFeatureSplitProvider provider;
  late List<ProviderLifecycleEvent> events;
  const ctx = {'targetingKey': 'k', 'trafficType': 'user'};

  setUp(() {
    factory = FakeSplitFactory();
    provider = OpenFeatureSplitProvider(factory);
    events = [];
    provider.providerEvents.listen(events.add);
  });

  Future<void> ready() async {
    factory.splitClient.ready.complete();
    await provider.initialize();
  }

  test('metadata', () {
    expect(provider.name, 'split');
    expect(provider.metadata.name, 'split');
    expect(provider.metadata.version, packageVersion);
    expect(provider.state, ProviderState.NOT_READY);
  });

  test('initialize when SDK already ready', () async {
    factory.splitClient.ready.complete();
    await Future<void>.delayed(Duration.zero);
    await provider.initialize();
    await Future<void>.delayed(Duration.zero);
    expect(provider.state, ProviderState.READY);
    expect(events.map((e) => e.type), [
      ProviderLifecycleEventType.PROVIDER_READY,
    ]);
  });

  test('initialize is memoized', () async {
    final first = provider.initialize();
    expect(identical(first, provider.initialize()), isTrue);
    expect(identical(first, provider.connect()), isTrue);
    factory.splitClient.ready.complete();
    await first;
    await Future<void>.delayed(Duration.zero);
    expect(events.length, 1);
  });

  test('initialize timeout', () async {
    final init = provider.initialize();
    factory.splitClient.timeout.complete();
    await expectLater(
      init,
      throwsA(_providerError(ErrorCode.GENERAL, 'Split SDK ready timed out')),
    );
    expect(provider.state, ProviderState.ERROR);
  });

  test('late ready after timeout recovers', () async {
    final init = provider.initialize();
    factory.splitClient.timeout.complete();
    await expectLater(init, throwsA(isA<ProviderException>()));
    factory.splitClient.results['f'] = const EvaluationResult(treatment: 'on');
    factory.splitClient.ready.complete();
    await Future<void>.delayed(Duration.zero);
    expect(provider.state, ProviderState.READY);
    final r = await provider.getBooleanFlag('f', false, context: ctx);
    expect(r.value, isTrue);
  });

  test('not ready evaluation', () async {
    factory.splitClient.results['f'] = const EvaluationResult(treatment: 'on');
    final r = await provider.getBooleanFlag('f', false, context: ctx);
    expect(r.value, isFalse);
    expect(r.reason, 'ERROR');
    expect(r.errorCode, ErrorCode.PROVIDER_NOT_READY);
    expect(r.errorMessage, 'Split SDK is not ready');
    expect(factory.splitClient.evaluationCalls, 0);
  });

  group('typed evaluation', () {
    setUp(() async {
      factory.splitClient.results
        ..['b'] = const EvaluationResult(treatment: 'on')
        ..['s'] = const EvaluationResult(treatment: 'v1')
        ..['i'] = const EvaluationResult(treatment: '42')
        ..['d'] = const EvaluationResult(treatment: '1.5')
        ..['o'] = const EvaluationResult(treatment: '{"a":1}');
      await ready();
    });

    test('boolean', () async {
      expect(
        (await provider.getBooleanFlag('b', false, context: ctx)).value,
        isTrue,
      );
    });
    test('string', () async {
      expect(
        (await provider.getStringFlag('s', 'x', context: ctx)).value,
        'v1',
      );
    });
    test('integer', () async {
      expect((await provider.getIntegerFlag('i', 0, context: ctx)).value, 42);
    });
    test('double', () async {
      expect((await provider.getDoubleFlag('d', 0, context: ctx)).value, 1.5);
    });
    test('object', () async {
      expect((await provider.getObjectFlag('o', {}, context: ctx)).value, {
        'a': 1,
      });
    });
    test('control returns default with FLAG_NOT_FOUND', () async {
      final r = await provider.getStringFlag('nope', 'fallback', context: ctx);
      expect(r.value, 'fallback');
      expect(r.errorCode, ErrorCode.FLAG_NOT_FOUND);
    });
  });

  group('trafficType on evaluation', () {
    for (final tt in <Object?>['', ' ', 42, null]) {
      test('evaluates with trafficType ${tt.runtimeType} "$tt"', () async {
        await ready();
        factory.splitClient.results['s'] = const EvaluationResult(
          treatment: 'v',
        );
        final r = await provider.getStringFlag(
          's',
          'dflt',
          context: {'targetingKey': 'k', 'trafficType': tt, 'plan': 'pro'},
        );
        expect(r.value, 'v');
        expect(r.errorCode, isNull);
        expect(factory.splitClient.lastAttributes, {'plan': 'pro'});
      });
    }
  });

  group('track trafficType validation', () {
    for (final tt in <Object>['', ' ', 42]) {
      test('refuses trafficType ${tt.runtimeType} "$tt"', () async {
        await expectLater(
          provider.track(
            'purchase',
            evaluationContext: {'targetingKey': 'k', 'trafficType': tt},
          ),
          throwsA(
            _providerError(
              ErrorCode.INVALID_CONTEXT,
              "EvaluationContext requires a non-empty String 'trafficType' attribute.",
            ),
          ),
        );
        expect(factory.splitClient.lastTrack, isNull);
      });
    }
  });

  group('track', () {
    test('forwards', () async {
      await provider.track(
        'purchase',
        evaluationContext: ctx,
        trackingDetails: const TrackingEventDetails(
          value: 9.5,
          attributes: {'sku': 'x'},
        ),
      );
      final t = factory.splitClient.lastTrack!;
      expect(t.key, 'k');
      expect(t.trafficType, 'user');
      expect(t.eventType, 'purchase');
      expect(t.value, 9.5);
      expect(t.properties, {'sku': 'x'});
    });

    test('bucketingKey is never sent (targeting key only)', () async {
      await provider.track(
        'purchase',
        evaluationContext: {...ctx, 'bucketingKey': 'b1'},
        trackingDetails: const TrackingEventDetails(attributes: {'sku': 'x'}),
      );
      final t = factory.splitClient.lastTrack!;
      expect(t.key, isA<String>());
      expect(t.key, 'k');
      expect(t.properties, {'sku': 'x'});
    });

    test('without trafficType', () async {
      await expectLater(
        provider.track('purchase', evaluationContext: {'targetingKey': 'k'}),
        throwsA(
          _providerError(
            ErrorCode.INVALID_CONTEXT,
            "track() requires a 'trafficType' attribute on the EvaluationContext.",
          ),
        ),
      );
      expect(factory.splitClient.lastTrack, isNull);
    });

    test('empty event name', () async {
      await expectLater(
        provider.track('', evaluationContext: ctx),
        throwsA(
          _providerError(
            ErrorCode.PARSE_ERROR,
            'Missing eventName, required to track',
          ),
        ),
      );
    });

    test('without targetingKey', () async {
      await expectLater(
        provider.track('purchase', evaluationContext: {'trafficType': 'user'}),
        throwsA(_providerError(ErrorCode.TARGETING_KEY_MISSING)),
      );
    });
  });

  test('shutdown is idempotent', () async {
    await ready();
    var done = false;
    provider.providerEvents.listen(null, onDone: () => done = true);
    await provider.shutdown();
    await provider.shutdown();
    expect(factory.destroyCalls, 1);
    expect(provider.state, ProviderState.SHUTDOWN);
    await Future<void>.delayed(Duration.zero);
    expect(done, isTrue);
  });

  test('shutdown while initialize pending rejects initialize', () async {
    final rejected = expectLater(
      provider.initialize().timeout(const Duration(seconds: 1)),
      throwsA(_providerError(ErrorCode.GENERAL, 'Provider has been shut down')),
    );
    await provider.shutdown();
    await rejected;
    expect(events.map((e) => e.type), [
      ProviderLifecycleEventType.PROVIDER_ERROR,
    ]);
  });

  test('initialize after shutdown', () async {
    await provider.shutdown();
    await expectLater(
      provider.initialize(),
      throwsA(_providerError(ErrorCode.GENERAL, 'Provider has been shut down')),
    );
  });
}
