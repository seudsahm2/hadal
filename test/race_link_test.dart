import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/data/race_link.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('hadal/race_link');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('each change is sent once', () async {
    final sent = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent.add(call.arguments);
      return true;
    });
    final link = RaceLink();
    for (final on in [false, true, true, false, false]) {
      await link.hold(on);
    }
    expect(sent, [true, false]);
  });

  test('a missing or refusing platform is ignored', () async {
    await RaceLink().hold(true);
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'denied'),
    );
    await RaceLink().hold(true);
  });
}
