import 'package:test/test.dart';
import 'package:split_openfeature_provider_dart_server/src/parsers.dart';
import 'package:openfeature_dart_server_sdk/feature_provider.dart';

void main() {
  group('parseBooleanTreatment', () {
    test("'on' returns true", () {
      expect(parseBooleanTreatment('on'), isTrue);
    });

    test("'true' returns true", () {
      expect(parseBooleanTreatment('true'), isTrue);
    });

    test("'off' returns false", () {
      expect(parseBooleanTreatment('off'), isFalse);
    });

    test("'false' returns false", () {
      expect(parseBooleanTreatment('false'), isFalse);
    });

    test('case-insensitive parsing', () {
      final cases = [
        ('ON', true),
        ('True', true),
        ('OFF', false),
        ('FALSE', false),
      ];
      for (final (input, expected) in cases) {
        expect(parseBooleanTreatment(input), expected);
      }
    });

    test("'yes' throws with message 'Invalid boolean value for yes'", () {
      _expectParseError(
        () => parseBooleanTreatment('yes'),
        'Invalid boolean value for yes',
      );
    });

    test("empty string throws with message 'Invalid boolean value for '", () {
      _expectParseError(
        () => parseBooleanTreatment(''),
        'Invalid boolean value for ',
      );
    });
  });

  group('parseValidInt', () {
    test("'42' returns 42", () {
      expect(parseValidInt('42'), equals(42));
    });

    test("'-7' returns -7", () {
      expect(parseValidInt('-7'), equals(-7));
    });

    test("'1.5' throws with message 'Invalid numeric value 1.5'", () {
      _expectParseError(
        () => parseValidInt('1.5'),
        'Invalid numeric value 1.5',
      );
    });

    test("'abc' throws with message 'Invalid numeric value abc'", () {
      _expectParseError(
        () => parseValidInt('abc'),
        'Invalid numeric value abc',
      );
    });

    test("empty string throws with message 'Invalid numeric value '", () {
      _expectParseError(() => parseValidInt(''), 'Invalid numeric value ');
    });
  });

  group('parseValidDouble', () {
    test("'1.5' returns 1.5", () {
      expect(parseValidDouble('1.5'), equals(1.5));
    });

    test("'42' returns 42.0", () {
      expect(parseValidDouble('42'), equals(42.0));
    });

    test("'-3.14' returns -3.14", () {
      expect(parseValidDouble('-3.14'), equals(-3.14));
    });

    test("'Infinity' returns double.infinity", () {
      expect(parseValidDouble('Infinity'), equals(double.infinity));
    });

    test("'-Infinity' returns double.negativeInfinity", () {
      expect(parseValidDouble('-Infinity'), equals(double.negativeInfinity));
    });

    test("'NaN' throws with message 'Invalid numeric value NaN'", () {
      _expectParseError(
        () => parseValidDouble('NaN'),
        'Invalid numeric value NaN',
      );
    });

    test("'abc' throws with message 'Invalid numeric value abc'", () {
      _expectParseError(
        () => parseValidDouble('abc'),
        'Invalid numeric value abc',
      );
    });

    test("empty string throws with message 'Invalid numeric value '", () {
      _expectParseError(() => parseValidDouble(''), 'Invalid numeric value ');
    });
  });

  group('parseValidJsonObject', () {
    test(r'"{\"a\":1}" returns {\"a\": 1}', () {
      expect(parseValidJsonObject('{"a":1}'), equals({'a': 1}));
    });

    test(r'"{\"nested\":{\"x\":true}}" preserves deep JSON', () {
      expect(
        parseValidJsonObject('{"nested":{"x":true}}'),
        equals({
          'nested': {'x': true},
        }),
      );
    });

    test('"{}" returns empty map', () {
      expect(parseValidJsonObject('{}'), isEmpty);
    });

    test('return type is Map<String, dynamic>', () {
      final result = parseValidJsonObject('{"a":1}');
      expect(result, isA<Map<String, dynamic>>());
    });

    test("'[1,2,3]' throws with message containing 'expected \"object\"'", () {
      _expectParseErrorContains(
        () => parseValidJsonObject('[1,2,3]'),
        'expected "object"',
      );
    });

    test("'null' throws with message containing 'expected \"object\"'", () {
      _expectParseErrorContains(
        () => parseValidJsonObject('null'),
        'expected "object"',
      );
    });

    test("'\"hi\"' throws with message containing 'expected \"object\"'", () {
      _expectParseErrorContains(
        () => parseValidJsonObject('"hi"'),
        'expected "object"',
      );
    });

    test("'42' throws with message containing 'expected \"object\"'", () {
      _expectParseErrorContains(
        () => parseValidJsonObject('42'),
        'expected "object"',
      );
    });

    test("'{invalid}' throws with message containing 'Error parsing'", () {
      _expectParseErrorContains(
        () => parseValidJsonObject('{invalid}'),
        'Error parsing',
      );
    });

    test("empty string throws with message containing 'Error parsing'", () {
      _expectParseErrorContains(
        () => parseValidJsonObject(''),
        'Error parsing',
      );
    });
  });
}

void _expectParseError(void Function() body, String expectedMessage) {
  expect(
    body,
    throwsA(
      isA<ProviderException>()
          .having((e) => e.code, 'code', ErrorCode.PARSE_ERROR)
          .having((e) => e.message, 'message', expectedMessage),
    ),
  );
}

void _expectParseErrorContains(void Function() body, String messageSubstring) {
  expect(
    body,
    throwsA(
      isA<ProviderException>()
          .having((e) => e.code, 'code', ErrorCode.PARSE_ERROR)
          .having((e) => e.message, 'message', contains(messageSubstring)),
    ),
  );
}
