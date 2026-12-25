import 'package:flutter/foundation.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';

/// What a pilot agrees to before getting a name that others see.
abstract final class OnlineRules {
  static const _key = 'online_rules';

  /// Raised when the rules change in a way pilots must agree to again.
  static const version = 1;

  static const lines = [
    'You are 13 or older, or as old as your country asks for an online '
        'account.',
    'Your pilot name insults or threatens nobody, pretends to be nobody else '
        'and holds nothing private.',
    'You fly fair: no cheating, no changed game, no agreed results.',
    'Other pilots see your name, ship, races and rank. Tap a pilot to mute, '
        'block or report them.',
    'A name that breaks these rules is taken away.',
  ];

  /// Also kept here, so a phone that cannot save does not ask every time.
  static bool _agreed = false;

  static bool get accepted =>
      _agreed ||
      (HadalStorageService.instance.readMap(_key)?['version'] as num? ?? 0) >=
          version;

  static Future<void> accept() {
    _agreed = true;
    return HadalStorageService.instance.writeMap(_key, {'version': version});
  }

  /// As after a new start of the app.
  @visibleForTesting
  static void restart() => _agreed = false;
}
