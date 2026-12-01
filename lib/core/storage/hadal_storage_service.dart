import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:hadal/features/profile/domain/player_profile.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

/// Offline-first `hive_ce` local persistence for HADAL (`Phase 12`).
///
/// Uses an isolated temporary directory in `flutter test` mode so automated
/// unit tests exercise real Hive reads/writes without touching device storage.
class HadalStorageService {
  HadalStorageService._();

  static final HadalStorageService instance = HadalStorageService._();

  static const String _boxName = 'hadal_profile_v1';
  static const String _profileKey = 'profile';

  Box<dynamic>? _box;
  bool _initialized = false;

  Future<void> init({String? customTestPath}) async {
    if (_initialized && _box != null && _box!.isOpen) return;

    final isTest =
        customTestPath != null ||
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (isTest) {
      final path =
          customTestPath ??
          Directory.systemTemp.createTempSync('hadal_hive_test_').path;
      Hive.init(path);
    } else {
      await Hive.initFlutter();
    }

    _box = await Hive.openBox<dynamic>(_boxName);
    _initialized = true;
  }

  PlayerProfile loadProfile() {
    final box = _box;
    if (box == null || !box.isOpen) return const PlayerProfile();
    final raw = box.get(_profileKey);
    if (raw is Map) {
      return PlayerProfile.fromMap(raw);
    }
    return const PlayerProfile();
  }

  Future<void> saveProfile(PlayerProfile profile) async {
    final box = _box;
    if (box == null || !box.isOpen) return;
    await box.put(_profileKey, profile.toMap());
  }

  /// Raw map storage for feature modules (e.g. v2 Descent progress).
  Map<dynamic, dynamic>? readMap(String key) {
    final box = _box;
    if (box == null || !box.isOpen) return null;
    final raw = box.get(key);
    return raw is Map ? raw : null;
  }

  Future<void> writeMap(String key, Map<String, dynamic> value) async {
    final box = _box;
    if (box == null || !box.isOpen) return;
    await box.put(key, value);
  }

  Future<void> clearForTest() async {
    final box = _box;
    if (box != null && box.isOpen) {
      await box.clear();
    }
  }
}
