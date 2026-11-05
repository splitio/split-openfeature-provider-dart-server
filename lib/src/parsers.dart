/// Treatment string parsers for type-safe flag resolution.
///
/// Port of the dart-client provider's parsers (same semantics and messages).
/// This file is NOT exported from the public API barrel.
library;

import 'dart:convert';

import 'package:openfeature_dart_server_sdk/feature_provider.dart';

/// Maps a Split string treatment to a bool.
///
/// Case-insensitive: 'on' / 'true' → true; 'off' / 'false' → false.
/// Any other value throws [ProviderException] with [ErrorCode.PARSE_ERROR].
bool parseBooleanTreatment(String treatment) {
  final lower = treatment.toLowerCase();
  if (lower == 'on' || lower == 'true') return true;
  if (lower == 'off' || lower == 'false') return false;
  throw _parseError('Invalid boolean value for $treatment');
}

/// Parses a Split string treatment as an int. Non-ints (including '1.5')
/// throw [ProviderException] with [ErrorCode.PARSE_ERROR].
int parseValidInt(String treatment) =>
    int.tryParse(treatment) ??
    (throw _parseError('Invalid numeric value $treatment'));

/// Parses a Split string treatment as a double. Non-numeric values and
/// 'NaN' throw [ProviderException] with [ErrorCode.PARSE_ERROR];
/// 'Infinity' / '-Infinity' are accepted (matches JS).
double parseValidDouble(String treatment) {
  final result = double.tryParse(treatment);
  if (result == null || result.isNaN) {
    throw _parseError('Invalid numeric value $treatment');
  }
  return result;
}

/// Parses a Split string treatment as a JSON object.
///
/// Bad JSON → message starting "Error parsing"; JSON that isn't an object
/// (arrays, scalars, null) → message containing 'expected "object"'.
Map<String, dynamic> parseValidJsonObject(String treatment) {
  final Object? decoded;
  try {
    decoded = jsonDecode(treatment);
  } catch (err) {
    throw _parseError('Error parsing $treatment as JSON, $err');
  }
  if (decoded is! Map) {
    throw _parseError(
      'Flag value $treatment had unexpected type ${decoded.runtimeType}, '
      'expected "object"',
    );
  }
  return Map<String, dynamic>.from(decoded);
}

ProviderException _parseError(String message) =>
    ProviderException(message, code: ErrorCode.PARSE_ERROR);
