import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

/// Offline fallback defaults for Firebase Remote Config (`Phase 16`).
abstract final class RemoteConfigDefaults {
  static const String keySiltCloudDuration = 'silt_cloud_duration';
  static const String keyEmpDisableDuration = 'emp_disable_duration';
  static const String keyWardenAiReactionMs = 'warden_ai_reaction_ms';
  static const String keyInterstitialDuelCadence = 'interstitial_duel_cadence';

  static const double siltCloudDuration = 4.0;
  static const double empDisableDuration = 1.5;
  static const int wardenAiReactionMs = 85;
  static const int interstitialDuelCadence = 3;

  static const Map<String, Object> asMap = <String, Object>{
    keySiltCloudDuration: siltCloudDuration,
    keyEmpDisableDuration: empDisableDuration,
    keyWardenAiReactionMs: wardenAiReactionMs,
    keyInterstitialDuelCadence: interstitialDuelCadence,
  };
}

/// Live-tunable Remote Config service with clean offline/test fallback.
class HadalRemoteConfigService {
  HadalRemoteConfigService._();

  static final HadalRemoteConfigService instance = HadalRemoteConfigService._();

  double _siltCloudDuration = RemoteConfigDefaults.siltCloudDuration;
  double _empDisableDuration = RemoteConfigDefaults.empDisableDuration;
  int _wardenAiReactionMs = RemoteConfigDefaults.wardenAiReactionMs;
  int _interstitialDuelCadence = RemoteConfigDefaults.interstitialDuelCadence;

  double get siltCloudDuration => _siltCloudDuration;
  double get empDisableDuration => _empDisableDuration;
  int get wardenAiReactionMs => _wardenAiReactionMs;
  int get interstitialDuelCadence => _interstitialDuelCadence;

  Future<void> initialize({required bool firebaseAvailable}) async {
    if (!firebaseAvailable || kIsWeb) return;
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 8),
          minimumFetchInterval: kDebugMode
              ? const Duration(minutes: 5)
              : const Duration(hours: 6),
        ),
      );
      await rc.setDefaults(RemoteConfigDefaults.asMap);
      await rc.fetchAndActivate();

      _siltCloudDuration = rc.getDouble(
        RemoteConfigDefaults.keySiltCloudDuration,
      );
      _empDisableDuration = rc.getDouble(
        RemoteConfigDefaults.keyEmpDisableDuration,
      );
      _wardenAiReactionMs = rc.getInt(
        RemoteConfigDefaults.keyWardenAiReactionMs,
      );
      _interstitialDuelCadence = rc.getInt(
        RemoteConfigDefaults.keyInterstitialDuelCadence,
      );
    } catch (e) {
      debugPrint('RemoteConfig offline fallback: $e');
    }
  }
}
