import 'package:openfeature_dart_server_sdk/feature_provider.dart';
import 'package:split_openfeature_provider_dart_server/src/evaluation.dart';
import 'package:split_openfeature_provider_dart_server/src/parsers.dart';
import 'package:split_openfeature_provider_dart_server/src/types.dart';
import 'package:splitio_server_side/splitio_server_side.dart';
import 'package:test/test.dart';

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
}
