import 'package:flutter/services.dart';

/// Asks Android for low-latency Wi-Fi while an online race is live.
/// Other platforms ignore it. A refusal never affects the race.
class RaceLink {
  static const _channel = MethodChannel('hadal/race_link');
  bool _held = false;

  Future<void> hold(bool on) async {
    if (_held == on) return;
    _held = on;
    try {
      await _channel.invokeMethod<bool>('hold', on);
    } on MissingPluginException {
      // Not Android.
    } on PlatformException {
      // The race continues with the normal Wi-Fi mode.
    }
  }
}
