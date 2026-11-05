import 'package:openfeature_dart_server_sdk/feature_provider.dart';
import 'package:split_openfeature_provider_dart_server/src/context.dart';
import 'package:split_openfeature_provider_dart_server/src/types.dart';
import 'package:test/test.dart';

Matcher _providerError(ErrorCode code, String message) =>
    isA<ProviderException>()
        .having((e) => e.code, 'code', code)
        .having((e) => e.message, 'message', message);

void main() {
  group('transformContext targetingKey', () {
    final missingKey = _providerError(
      ErrorCode.TARGETING_KEY_MISSING,
      targetingKeyMissingMessage,
    );

    test('null context', () {
      expect(() => transformContext(null), throwsA(missingKey));
    });

    test('missing targetingKey', () {
      expect(() => transformContext({'plan': 'pro'}), throwsA(missingKey));
    });

    test('empty targetingKey', () {
      expect(() => transformContext({'targetingKey': ''}), throwsA(missingKey));
    });

    test('non-string targetingKey', () {
      expect(() => transformContext({'targetingKey': 42}), throwsA(missingKey));
    });

    test('valid targetingKey is used', () {
      expect(transformContext({'targetingKey': 'k'}).targetingKey, 'k');
    });
  });

  group('transformContext trafficType', () {
    test('trafficType absent', () {
      expect(transformContext({'targetingKey': 'k'}).trafficType, isNull);
    });

    test('explicit null trafficType', () {
      expect(
        transformContext({
          'targetingKey': 'k',
          'trafficType': null,
        }).trafficType,
        isNull,
      );
    });

    for (final bad in <Object>['', '  ', 7]) {
      test('blank/non-string trafficType ${bad.runtimeType} "$bad" '
          'is dropped, not rejected', () {
        final c = transformContext({
          'targetingKey': 'k',
          'trafficType': bad,
          'plan': 'pro',
        });
        expect(c.trafficType, isNull);
        expect(c.attributes, {'plan': 'pro'});
      });
    }

    test('does not trim', () {
      expect(
        transformContext({
          'targetingKey': 'k',
          'trafficType': ' user ',
        }).trafficType,
        ' user ',
      );
    });
  });

  group('transformContext attributes', () {
    test('strips targetingKey and trafficType', () {
      final input = <String, dynamic>{
        'targetingKey': 'k',
        'trafficType': 'user',
        'plan': 'pro',
      };
      final consumer = transformContext(input);
      expect(consumer.attributes, {'plan': 'pro'});
      expect(identical(consumer.attributes, input), isFalse);
      expect(input.containsKey('targetingKey'), isTrue);
    });
  });

  group('Consumer', () {
    test('value equality', () {
      const a = Consumer(
        targetingKey: 'k',
        trafficType: 'u',
        attributes: {'x': 1},
      );
      const b = Consumer(
        targetingKey: 'k',
        trafficType: 'u',
        attributes: {'x': 1},
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });
  });

  group('transformTrackContext', () {
    test('returns key and trafficType', () {
      final t = transformTrackContext('e', {
        'targetingKey': 'k',
        'trafficType': 'user',
      });
      expect(t.key, 'k');
      expect(t.trafficType, 'user');
    });

    test('empty event name throws PARSE_ERROR', () {
      expect(
        () => transformTrackContext('', {'targetingKey': 'k'}),
        throwsA(_providerError(ErrorCode.PARSE_ERROR, missingEventNameMessage)),
      );
    });

    test('missing trafficType throws INVALID_CONTEXT', () {
      expect(
        () => transformTrackContext('e', {'targetingKey': 'k'}),
        throwsA(
          _providerError(ErrorCode.INVALID_CONTEXT, missingTrafficTypeMessage),
        ),
      );
    });

    final invalid = _providerError(
      ErrorCode.INVALID_CONTEXT,
      invalidTrafficTypeMessage,
    );
    for (final bad in <Object>['', '  ', 7]) {
      test('invalid trafficType ${bad.runtimeType} "$bad" throws '
          'invalidTrafficTypeMessage', () {
        expect(
          () => transformTrackContext('e', {
            'targetingKey': 'k',
            'trafficType': bad,
          }),
          throwsA(invalid),
        );
      });
    }

    test('explicit null trafficType is missing', () {
      expect(
        () => transformTrackContext('e', {
          'targetingKey': 'k',
          'trafficType': null,
        }),
        throwsA(
          _providerError(ErrorCode.INVALID_CONTEXT, missingTrafficTypeMessage),
        ),
      );
    });
  });
}
