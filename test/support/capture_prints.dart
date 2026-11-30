import 'dart:async';

/// Runs [body] with `print` redirected into [lines] (provider warnings are
/// printed with the `[split_openfeature_provider]` prefix).
T capturePrints<T>(List<String> lines, T Function() body) => runZoned(
  body,
  zoneSpecification: ZoneSpecification(
    print: (self, parent, zone, line) => lines.add(line),
  ),
);
