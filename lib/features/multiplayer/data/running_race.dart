import 'package:hadal/core/storage/hadal_storage_service.dart';

/// Remembers that an online race is running, for the case that Android closes
/// the app. The host holds the seat for a few seconds only, so the next start
/// goes straight back instead of through the menu.
abstract final class RunningRace {
  static const _key = 'online_race_v1';

  /// Longer than any race, with its loading time.
  static const longest = Duration(minutes: 6);

  static bool get pending {
    final at = HadalStorageService.instance.readMap(_key)?['at'];
    if (at is! int) return false;
    final age = DateTime.now().millisecondsSinceEpoch - at;
    return age >= 0 && age < longest.inMilliseconds;
  }

  static void started() =>
      _write({'at': DateTime.now().millisecondsSinceEpoch});

  /// Finished, failed or left. Nothing to go back to.
  static void over() {
    if (HadalStorageService.instance.readMap(_key)?['at'] != null) _write({});
  }

  static void _write(Map<String, dynamic> value) =>
      HadalStorageService.instance.writeMap(_key, value);
}
