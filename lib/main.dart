import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/app/app.dart';
import 'package:hadal/core/constants/remote_config_defaults.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/core/telemetry/crashlytics_service.dart';
import 'package:hadal/features/monetization/ads/consent_manager.dart';
import 'package:hadal/features/monetization/iap/revenuecat_service.dart';
import 'package:hadal/features/multiplayer/data/hadal_auth_service.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Fonts are bundled in assets/google_fonts: work offline, no network fetch.
  GoogleFonts.config.allowRuntimeFetching = false;
  await HadalStorageService.instance.init();
  final firebaseReady = await HadalTelemetryService.instance.initialize();
  HadalRemoteConfigService.instance.initialize(
    firebaseAvailable: firebaseReady,
  );
  await HadalSupabaseClient.instance.initialize();
  SupabaseHadalAuthService.instance.ensureSignedInAnonymously();
  ConsentManager.instance.gatherConsentAndInitAds();
  RevenueCatService.instance.initialize();

  // Landscape racer (chase camera), like the console-style kart games.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  await SystemChrome.setEnabledSystemUIMode(
    SystemUiMode.immersiveSticky,
  );

  runApp(
    const ProviderScope(
      child: HadalApp(),
    ),
  );
}
