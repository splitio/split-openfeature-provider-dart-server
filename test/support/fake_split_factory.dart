import 'package:splitio_server_side/splitio_server_side.dart';

import 'fake_split_client.dart';

/// Fake SplitFactory wrapping a [FakeSplitClient]; counts destroy() calls.
final class FakeSplitFactory implements SplitFactory {
  FakeSplitFactory([FakeSplitClient? client])
    : splitClient = client ?? FakeSplitClient();

  final FakeSplitClient splitClient;
  int destroyCalls = 0;

  @override
  ServerSplitClient client() => splitClient;

  @override
  SplitManager manager() => throw UnimplementedError();

  @override
  Future<void> destroy() async {
    destroyCalls++;
    await splitClient.destroy();
  }
}
