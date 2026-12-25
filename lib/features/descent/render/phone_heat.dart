import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// How warm Android says the phone is, from 0 for cool to 6 for shutting down.
/// Stays 0 on iPhones and before Android 10, where only the measured frames
/// count. One signal for the whole app, because two race screens can overlap
/// for a moment.
class PhoneHeat {
  static const _channel = MethodChannel('hadal/heat');
  static final ValueNotifier<int> status = ValueNotifier(0);
  static bool _watching = false;

  static Future<void> watch() async {
    if (_watching) return;
    _watching = true;
    _channel.setMethodCallHandler((call) async {
      final value = call.arguments;
      if (call.method == 'status' && value is int) status.value = value;
    });
    try {
      await _channel.invokeMethod<void>('watch');
    } on MissingPluginException {
      // Not Android.
    } on PlatformException {
      // No signal on this device.
    }
  }
}
