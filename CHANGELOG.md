0.2.0 (November 30, 2026)
 - Added support for Split bucketing keys: set the reserved `bucketingKey` attribute (non-blank String) on the EvaluationContext and the provider evaluates with `Key(matchingKey: targetingKey, bucketingKey: bucketingKey)`, trimming surrounding whitespace. Blank or non-String values are ignored with a warning. `track` is unchanged (targeting key only).
 - BEHAVIOR CHANGE: `bucketingKey` is now a reserved context attribute and is no longer forwarded to Split as a targeting attribute. Targeting rules on an attribute literally named `bucketingKey` stop matching.
 - BEHAVIOR CHANGE: a `bucketingKey` longer than 250 characters is passed to the Split SDK, which rejects it; the evaluation returns the default value (`control`, FLAG_NOT_FOUND).

0.1.0 (November 5, 2026)
 - First release.
 - Added support for creating the provider from an SDK key, a Split factory or a Split client: `OpenFeatureSplitProvider(source)`.
 - Up to date with `openfeature_dart_server_sdk` 0.1.0 and `splitio_server_side` 1.0.0.
 - Requires `openfeature_dart_server_sdk` >=0.0.26 and `splitio_server_side` >=1.0.0.
