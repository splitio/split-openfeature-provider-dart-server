import 'package:openfeature_dart_server_sdk/feature_provider.dart';
import 'package:split_openfeature_provider_dart_server/src/evaluation.dart';
import 'package:split_openfeature_provider_dart_server/src/parsers.dart';
import 'package:split_openfeature_provider_dart_server/src/types.dart';
import 'package:splitio_server_side/splitio_server_side.dart';
import 'package:test/test.dart';

import 'support/capture_prints.dart';
import 'support/fake_split_client.dart';

String _identity(String s) => s;

void main() {
  late FakeSplitClient client;
  const ctx = {'targetingKey': 'k', 'trafficType': 'user', 'plan': 'pro'};

  setUp(() => client = FakeSplitClient());

  test('success', () {
    client.results['f'] = const EvaluationResult(
      treatment: 'on',
      config: '{"a":1}',
    );
    final r = evaluateTreatment(client, 'f', 'dflt', ctx, _identity);
    expect(r.flagKey, 'f');
    expect(r.value, 'on');
    expect(r.variant, 'on');
    expect(r.reason, 'TARGETING_MATCH');
    expect(r.flagMetadata, {'config': '{"a":1}'});
    expect(r.errorCode, isNull);
    expect(r.evaluatorId, 'split');
  });

  test('null config', () {
    client.results['f'] = const EvaluationResult(treatment: 'on');
    final r = evaluateTreatment(client, 'f', 'dflt', ctx, _identity);
    expect(r.flagMetadata, {'config': ''});
  });

  test('passes key and stripped attributes', () {
    client.results['f'] = const EvaluationResult(treatment: 'on');
    evaluateTreatment(client, 'f', 'dflt', ctx, _identity);
    expect(client.lastKey, 'k');
    expect(client.lastFlag, 'f');
    expect(client.lastAttributes, {'plan': 'pro'});
  });

  test('control', () {
    final r = evaluateTreatment(client, 'missing', 'dflt', ctx, _identity);
    expect(r.value, 'dflt');
    expect(r.reason, 'ERROR');
    expect(r.errorCode, ErrorCode.FLAG_NOT_FOUND);
    expect(r.errorMessage, controlValueErrorMessage);
    expect(r.errorMessage, 'Received the "control" value from Split.');
    expect(r.evaluatorId, 'split');
  });

  test('empty flagKey', () {
    final r = evaluateTreatment(client, '', 'dflt', ctx, _identity);
    expect(r.errorCode, ErrorCode.FLAG_NOT_FOUND);
    expect(r.errorMessage, 'flagKey must be a non-empty string');
    expect(client.evaluationCalls, 0);
  });

  test('missing targetingKey', () {
    final r = evaluateTreatment(client, 'f', 'dflt', {
      'plan': 'pro',
    }, _identity);
    expect(r.value, 'dflt');
    expect(r.errorCode, ErrorCode.TARGETING_KEY_MISSING);
    expect(client.evaluationCalls, 0);
  });

  test('parse failure', () {
    client.results['f'] = const EvaluationResult(treatment: 'v1');
    final r = evaluateTreatment(client, 'f', true, ctx, parseBooleanTreatment);
    expect(r.value, isTrue);
    expect(r.reason, 'ERROR');
    expect(r.errorCode, ErrorCode.PARSE_ERROR);
    expect(r.variant, isNull);
  });

  group('bucketingKey', () {
    Map<String, dynamic> withBk(Object? value) => {
      'targetingKey': 'k',
      'trafficType': 'user',
      'plan': 'pro',
      'bucketingKey': value,
    };

    setUp(() {
      client.results['f'] = const EvaluationResult(treatment: 'on');
    });

    test('valid → Key(matchingKey, bucketingKey), attribute removed', () {
      final logs = <String>[];
      final r = capturePrints(
        logs,
        () => evaluateTreatment(client, 'f', 'dflt', withBk('b1'), _identity),
      );
      expect(r.value, 'on');
      expect(client.lastKey, const Key(matchingKey: 'k', bucketingKey: 'b1'));
      expect(client.lastAttributes, {'plan': 'pro'});
      expect(logs, isEmpty);
    });

    test('padded → SDK receives the trimmed value', () {
      evaluateTreatment(client, 'f', 'dflt', withBk('  b1 '), _identity);
      expect(client.lastKey, const Key(matchingKey: 'k', bucketingKey: 'b1'));
    });

    test('absent → plain targeting key String', () {
      final logs = <String>[];
      capturePrints(
        logs,
        () => evaluateTreatment(client, 'f', 'dflt', ctx, _identity),
      );
      expect(client.lastKey, isA<String>());
      expect(client.lastKey, 'k');
      expect(logs, isEmpty);
    });

    test('null → plain targeting key String, attribute removed', () {
      final logs = <String>[];
      capturePrints(
        logs,
        () => evaluateTreatment(client, 'f', 'dflt', withBk(null), _identity),
      );
      expect(client.lastKey, 'k');
      expect(client.lastAttributes, {'plan': 'pro'});
      expect(logs, isEmpty);
    });

    for (final bad in <Object>[
      '',
      '   ',
      1,
      true,
      <String, Object>{'x': 1},
    ]) {
      test('invalid ${bad.runtimeType} "$bad" → evaluated as absent, '
          'warning, no error', () {
        final logs = <String>[];
        final r = capturePrints(
          logs,
          () => evaluateTreatment(client, 'f', 'dflt', withBk(bad), _identity),
        );
        expect(r.value, 'on');
        expect(r.errorCode, isNull);
        expect(client.lastKey, 'k');
        expect(client.lastAttributes, {'plan': 'pro'});
        expect(logs, hasLength(1));
        expect(logs.single, startsWith('[split_openfeature_provider] '));
        expect(logs.single, contains('bucketingKey'));
      });
    }

    test('other spellings are forwarded as attributes', () {
      evaluateTreatment(client, 'f', 'dflt', {
        'targetingKey': 'k',
        'BucketingKey': 'x',
        'bucketing_key': 'y',
      }, _identity);
      expect(client.lastKey, 'k');
      expect(client.lastAttributes, {
        'BucketingKey': 'x',
        'bucketing_key': 'y',
      });
    });

    test('over-length (251) is passed through; SDK control → default + '
        'FLAG_NOT_FOUND', () {
      final long = 'b' * 251;
      // Mimics splitio_commons validateKey: bucketingKey > 250 → 'control'.
      client.onEvaluate = (key, flag) =>
          key is Key && (key.bucketingKey?.length ?? 0) > 250
          ? const EvaluationResult(treatment: controlTreatment)
          : const EvaluationResult(treatment: 'on');
      final r = evaluateTreatment(client, 'f', 'dflt', withBk(long), _identity);
      expect(client.evaluationCalls, 1);
      expect(client.lastKey, Key(matchingKey: 'k', bucketingKey: long));
      expect(r.value, 'dflt');
      expect(r.reason, 'ERROR');
      expect(r.errorCode, ErrorCode.FLAG_NOT_FOUND);
    });

    for (final key in <Object?>[null, '']) {
      test('targetingKey "$key" + bucketingKey → TARGETING_KEY_MISSING, '
          'SDK not called, no warning', () {
        final logs = <String>[];
        final r = capturePrints(
          logs,
          () => evaluateTreatment(client, 'f', 'dflt', {
            'targetingKey': key,
            'bucketingKey': 'b1',
          }, _identity),
        );
        expect(r.value, 'dflt');
        expect(r.errorCode, ErrorCode.TARGETING_KEY_MISSING);
        expect(client.evaluationCalls, 0);
        expect(logs, isEmpty);
      });
    }
  });
}
