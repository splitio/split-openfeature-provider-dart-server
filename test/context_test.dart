import 'package:openfeature_dart_server_sdk/feature_provider.dart';
import 'package:split_openfeature_provider_dart_server/src/context.dart';
import 'package:split_openfeature_provider_dart_server/src/types.dart';
import 'package:splitio_server_side/splitio_server_side.dart' show Key;
import 'package:test/test.dart';

import 'support/capture_prints.dart';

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

  group('transformContext bucketingKey', () {
    Consumer transform(Map<String, dynamic>? context, List<String> logs) =>
        capturePrints(logs, () => transformContext(context));

    test('valid value is kept and removed from attributes', () {
      final logs = <String>[];
      final c = transform({
        'targetingKey': 'k',
        'bucketingKey': 'b1',
        'plan': 'pro',
      }, logs);
      expect(c.targetingKey, 'k');
      expect(c.bucketingKey, 'b1');
      expect(c.attributes, {'plan': 'pro'});
      expect(logs, isEmpty);
    });

    test('padded value is trimmed', () {
      final logs = <String>[];
      final c = transform({'targetingKey': 'k', 'bucketingKey': ' b1 '}, logs);
      expect(c.bucketingKey, 'b1');
      expect(logs, isEmpty);
    });

    test('absent → null, no warning', () {
      final logs = <String>[];
      expect(transform({'targetingKey': 'k'}, logs).bucketingKey, isNull);
      expect(logs, isEmpty);
    });

    test('explicit null → null, removed, no warning', () {
      final logs = <String>[];
      final c = transform({'targetingKey': 'k', 'bucketingKey': null}, logs);
      expect(c.bucketingKey, isNull);
      expect(c.attributes, isEmpty);
      expect(logs, isEmpty);
    });

    test('over-length value is kept (length is left to the SDK)', () {
      final long = 'b' * 251;
      final c = transform({'targetingKey': 'k', 'bucketingKey': long}, []);
      expect(c.bucketingKey, long);
    });

    for (final (bad, message) in <(Object, String)>[
      ('', bucketingKeyBlankMessage),
      ('   ', bucketingKeyBlankMessage),
      ('\t\n', bucketingKeyBlankMessage),
      (42, bucketingKeyNotStringMessage),
      (1.5, bucketingKeyNotStringMessage),
      (true, bucketingKeyNotStringMessage),
      (<String, Object>{'x': 'secret'}, bucketingKeyNotStringMessage),
      (<Object>['secret'], bucketingKeyNotStringMessage),
    ]) {
      test('invalid ${bad.runtimeType} "$bad" → ignored, removed, one '
          'warning without the value', () {
        final logs = <String>[];
        final c = transform({
          'targetingKey': 'k',
          'bucketingKey': bad,
          'plan': 'pro',
        }, logs);
        expect(c.bucketingKey, isNull);
        expect(c.attributes, {'plan': 'pro'});
        expect(logs, ['[split_openfeature_provider] $message']);
        expect(logs.single, contains('bucketingKey'));
        expect(logs.single, isNot(contains('secret')));
      });
    }

    test('warning messages name bucketingKey and the reason', () {
      expect(bucketingKeyBlankMessage, contains('bucketingKey'));
      expect(bucketingKeyBlankMessage, contains('blank'));
      expect(bucketingKeyNotStringMessage, contains('bucketingKey'));
      expect(bucketingKeyNotStringMessage, contains('not a String'));
    });

    test('other spellings stay ordinary attributes', () {
      final c = transform({
        'targetingKey': 'k',
        'BucketingKey': 'x',
        'bucketing_key': 'y',
        'bucketingkey': 'z',
      }, []);
      expect(c.bucketingKey, isNull);
      expect(c.attributes, {
        'BucketingKey': 'x',
        'bucketing_key': 'y',
        'bucketingkey': 'z',
      });
    });

    test('strips targetingKey, trafficType and bucketingKey together', () {
      final c = transform({
        'targetingKey': 'k',
        'trafficType': 'user',
        'bucketingKey': 'b1',
        'plan': 'pro',
      }, []);
      expect(c.trafficType, 'user');
      expect(c.bucketingKey, 'b1');
      expect(c.attributes, {'plan': 'pro'});
    });

    for (final key in <Object?>[null, '']) {
      test('targetingKey "$key" + bucketingKey → TARGETING_KEY_MISSING, '
          'no warning', () {
        final logs = <String>[];
        expect(
          () => transform({'targetingKey': key, 'bucketingKey': 42}, logs),
          throwsA(
            _providerError(
              ErrorCode.TARGETING_KEY_MISSING,
              targetingKeyMissingMessage,
            ),
          ),
        );
        expect(logs, isEmpty);
      });
    }
  });

  group('splitKey', () {
    test('plain targeting key String without bucketingKey', () {
      final key = splitKey(
        const Consumer(targetingKey: 'k', trafficType: null, attributes: {}),
      );
      expect(key, isA<String>());
      expect(key, 'k');
    });

    test('Key(matchingKey, bucketingKey) with bucketingKey', () {
      expect(
        splitKey(
          const Consumer(
            targetingKey: 'k',
            trafficType: null,
            bucketingKey: 'b1',
            attributes: {},
          ),
        ),
        const Key(matchingKey: 'k', bucketingKey: 'b1'),
      );
    });
  });

  group('Consumer', () {
    test('bucketingKey takes part in equality', () {
      const a = Consumer(
        targetingKey: 'k',
        trafficType: null,
        bucketingKey: 'b1',
        attributes: {},
      );
      const b = Consumer(
        targetingKey: 'k',
        trafficType: null,
        bucketingKey: 'b2',
        attributes: {},
      );
      expect(a, isNot(b));
      expect(a.bucketingKey, 'b1');
      expect(a.toString(), contains('bucketingKey: b1'));
    });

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

    test('ignores bucketingKey and never warns (track unchanged)', () {
      final logs = <String>[];
      final t = capturePrints(
        logs,
        () => transformTrackContext('e', {
          'targetingKey': 'k',
          'trafficType': 'user',
          'bucketingKey': 42,
        }),
      );
      expect(t.key, 'k');
      expect(logs, isEmpty);
    });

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
