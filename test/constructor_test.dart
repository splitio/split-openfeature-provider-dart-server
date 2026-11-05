import 'package:openfeature_dart_server_sdk/feature_provider.dart';
import 'package:openfeature_dart_server_sdk/provider_lifecycle.dart';
import 'package:split_openfeature_provider_dart_server/split_openfeature_provider_dart_server.dart';
import 'package:splitio_server_side/splitio_server_side.dart'
    show EvaluationResult, SplitClientConfig, SyncConfig;
import 'package:test/test.dart';

import 'support/fake_split_client.dart';
import 'support/fake_split_factory.dart';

void main() {
  const ctx = {'targetingKey': 'k', 'trafficType': 'user'};

  group('SDK key source', () {
    test('invalid key: initialize fails after the ready timeout', () async {
      final provider = OpenFeatureSplitProvider(
        '',
        config: const SplitClientConfig(sync: SyncConfig(readyTimeout: 1)),
      );
      final events = <ProviderLifecycleEvent>[];
      provider.providerEvents.listen(events.add);
      expect(provider.name, 'split');

      await expectLater(
        provider.initialize().timeout(const Duration(seconds: 5)),
        throwsA(
          isA<ProviderException>()
              .having((e) => e.code, 'code', ErrorCode.GENERAL)
              .having((e) => e.message, 'message', 'Split SDK ready timed out'),
        ),
      );
      expect(provider.state, ProviderState.ERROR);
      expect(events.map((e) => e.type), [
        ProviderLifecycleEventType.PROVIDER_ERROR,
      ]);

      await provider.shutdown();
      await provider.shutdown();
      expect(provider.state, ProviderState.SHUTDOWN);
    });
  });

  group('client source', () {
    late FakeSplitFactory factory;
    late FakeSplitClient client;
    late OpenFeatureSplitProvider provider;

    setUp(() {
      factory = FakeSplitFactory();
      client = factory.splitClient;
      provider = OpenFeatureSplitProvider(client);
    });

    test('evaluates through the given client', () async {
      client.results['b'] = const EvaluationResult(treatment: 'on');
      client.ready.complete();
      await provider.initialize();
      expect(provider.state, ProviderState.READY);
      final result = await provider.getBooleanFlag('b', false, context: ctx);
      expect(result.value, isTrue);
      expect(client.lastKey, 'k');
    });

    test('shutdown destroys the client once, never the factory', () async {
      client.ready.complete();
      await provider.initialize();
      await provider.shutdown();
      await provider.shutdown();
      expect(client.destroyCalls, 1);
      expect(factory.destroyCalls, 0);
      expect(provider.state, ProviderState.SHUTDOWN);
    });
  });

  group('invalid arguments', () {
    test('unsupported source type throws ArgumentError', () {
      expect(
        () => OpenFeatureSplitProvider(42),
        throwsA(
          isA<ArgumentError>()
              .having((e) => e.name, 'name', 'source')
              .having((e) => e.message, 'message', contains('got int')),
        ),
      );
    });

    test('config with a factory throws ArgumentError', () {
      expect(
        () => OpenFeatureSplitProvider(
          FakeSplitFactory(),
          config: const SplitClientConfig(),
        ),
        throwsA(isA<ArgumentError>().having((e) => e.name, 'name', 'config')),
      );
    });

    test('config with a client throws ArgumentError', () {
      expect(
        () => OpenFeatureSplitProvider(
          FakeSplitClient(),
          config: const SplitClientConfig(),
        ),
        throwsA(isA<ArgumentError>().having((e) => e.name, 'name', 'config')),
      );
    });
  });
}
