import 'package:flutter/foundation.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';

/// Developer tools (hidden): unlock-all, ocean picker, perf overlay.
///
/// Opened by tapping the HADAL title on the home screen 7 times. Persisted
/// on the device. Store builds compile it out with
/// `--dart-define=HADAL_DEV_MENU=false` (see docs/RELEASE_CHECKLIST.md).
class DevMode extends ChangeNotifier {
  DevMode._();

  static final DevMode instance = DevMode._().._load();

  /// Compile-time gate: false in store builds.
  static const bool allowed = bool.fromEnvironment('HADAL_DEV_MENU', defaultValue: true);

  static const String _key = 'dev_mode_v1';

  bool _enabled = false;
  bool _unlockAll = false;
  bool _perfOverlay = false;
  int _ocean = -1;

  /// The DEV button / panel is available.
  bool get enabled => allowed && _enabled;

  /// Every career series + event and every ocean open (stars stay real).
  bool get unlockAll => enabled && _unlockAll;

  /// Flutter's frame-timing overlay in races.
  bool get perfOverlay => enabled && _perfOverlay;

  /// Quick Race ocean (index into OceanId.values), or -1 = normal pick.
  int get ocean => enabled ? _ocean : -1;

  set enabled(bool v) => _update(() => _enabled = v);
  set unlockAll(bool v) => _update(() => _unlockAll = v);
  set perfOverlay(bool v) => _update(() => _perfOverlay = v);
  set ocean(int v) => _update(() => _ocean = v);

  void _update(VoidCallback f) {
    f();
    notifyListeners();
    HadalStorageService.instance.writeMap(_key, {
      'enabled': _enabled,
      'unlockAll': _unlockAll,
      'perf': _perfOverlay,
      'ocean': _ocean,
    });
  }

  void _load() {
    try {
      final m = HadalStorageService.instance.readMap(_key);
      if (m == null) return;
      _enabled = m['enabled'] == true;
      _unlockAll = m['unlockAll'] == true;
      _perfOverlay = m['perf'] == true;
      _ocean = (m['ocean'] as num?)?.toInt() ?? -1;
    } catch (_) {
      // Storage not ready (tests): defaults.
    }
  }
}
