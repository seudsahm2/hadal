import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Firebase Core + Crashlytics bootstrap with offline/unconfigured fallback (`Phase 16`).
class HadalTelemetryService {
  HadalTelemetryService._();

  static final HadalTelemetryService instance = HadalTelemetryService._();

  bool _firebaseReady = false;
  bool get isFirebaseReady => _firebaseReady;

  Future<bool> initialize() async {
    final isTest =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (isTest || kIsWeb) {
      _firebaseReady = false;
      return false;
    }

    try {
      await Firebase.initializeApp();
      _firebaseReady = true;

      await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
        !kDebugMode,
      );

      FlutterError.onError = (details) {
        FlutterError.presentError(details);
        FirebaseCrashlytics.instance.recordFlutterFatalError(details);
      };

      PlatformDispatcher.instance.onError = (error, stack) {
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        return true;
      };
      return true;
    } catch (e) {
      // Safe fallback when google-services.json / GoogleService-Info.plist isn't added yet.
      debugPrint('HadalTelemetryService offline/unconfigured fallback: $e');
      _firebaseReady = false;
      return false;
    }
  }

  Future<void> recordNonFatal(Object error, StackTrace stack) async {
    if (!_firebaseReady) return;
    await FirebaseCrashlytics.instance.recordError(error, stack, fatal: false);
  }
}
