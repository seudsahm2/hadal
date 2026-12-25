import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/phone_heat.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('hadal/heat');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test('the phone is asked once and every change arrives', () async {
    var asked = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked++;
      return null;
    });
    Future<void> android(Object? status) => messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall('status', status)),
      (_) {},
    );
    expect(PhoneHeat.status.value, 0);
    await PhoneHeat.watch();
    await PhoneHeat.watch();
    expect(asked, 1);
    await android(3);
    expect(PhoneHeat.status.value, 3);
    await android('warm');
    expect(PhoneHeat.status.value, 3);
    await android(0);
    expect(PhoneHeat.status.value, 0);
  });

  test('nothing that is drawn can reach the race itself', () {
    for (final file in Directory('lib/features/descent/sim').listSync()) {
      final text = File(file.path).readAsStringSync();
      expect(
        text,
        isNot(matches(RegExp(r"import '[^']*(render|/ui/|dart:ui|flutter)"))),
        reason: file.path,
      );
    }
  });
}
