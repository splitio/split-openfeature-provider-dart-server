import 'dart:io';

import 'package:openfeature_dart_server_sdk/evaluation_context.dart';
import 'package:openfeature_dart_server_sdk/open_feature_api.dart';
import 'package:split_openfeature_provider_dart_server/split_openfeature_provider_dart_server.dart';
import 'package:splitio_server_side/splitio_server_side.dart'
    show SplitFactory, SplitClientConfig;

/// Run with: `SPLIT_SDK_KEY=your-server-side-key dart run example/main.dart`
Future<void> main() async {
  final sdkKey = Platform.environment['SPLIT_SDK_KEY'];
  if (sdkKey == null || sdkKey.isEmpty) {
    stderr.writeln('Set SPLIT_SDK_KEY to a Split server-side SDK key.');
    exitCode = 64;
    return;
  }

  final factory = SplitFactory.create(sdkKey, const SplitClientConfig());
  final provider = OpenFeatureSplitProvider(factory);
  final api = OpenFeatureAPI();
  await api.setProviderAndWait(provider);

  final client = api.getClient('example');
  final showBanner = await client.getBooleanFlag(
    'show_banner',
    defaultValue: false,
    context: const EvaluationContext(
      targetingKey: 'user-123',
      attributes: {'plan': 'premium'},
    ),
  );
  stdout.writeln('show_banner: $showBanner');

  await api.shutdownProvider();
}
