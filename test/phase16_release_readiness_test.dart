import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/constants/remote_config_defaults.dart';
import 'package:hadal/core/telemetry/crashlytics_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 16 — Firebase Crashlytics, Remote Config & Release Readiness', () {
    test('RemoteConfigDefaults and HadalRemoteConfigService fall back cleanly offline', () async {
      await HadalRemoteConfigService.instance.initialize(
        firebaseAvailable: false,
      );

      expect(
        HadalRemoteConfigService.instance.siltCloudDuration,
        RemoteConfigDefaults.siltCloudDuration,
      );
      expect(
        HadalRemoteConfigService.instance.empDisableDuration,
        RemoteConfigDefaults.empDisableDuration,
      );
      expect(
        HadalRemoteConfigService.instance.wardenAiReactionMs,
        RemoteConfigDefaults.wardenAiReactionMs,
      );
      expect(
        HadalRemoteConfigService.instance.interstitialDuelCadence,
        RemoteConfigDefaults.interstitialDuelCadence,
      );
    });

    test('HadalTelemetryService initializes safely in headless test mode without throwing', () async {
      final ready = await HadalTelemetryService.instance.initialize();
      expect(ready, isFalse);
      await HadalTelemetryService.instance.recordNonFatal(
        StateError('test'),
        StackTrace.empty,
      );
    });
  });
}
