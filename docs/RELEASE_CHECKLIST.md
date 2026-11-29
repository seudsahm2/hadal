# HADAL: The Trench Protocol — Store Release Checklist

## 1. Environment & Secrets (`dart_defines.json`, gitignored)
- [x] `SUPABASE_URL` & `SUPABASE_ANON_KEY` configured
- [ ] `REVENUECAT_ANDROID_KEY` (`goog_...`) & `REVENUECAT_IOS_KEY` (`appl_...`) added to `dart_defines.json`
- [x] `supabase/migrations/001_hadal_schema.sql` executed in Supabase SQL Editor
- [x] `supabase/functions/matchmake-elo/index.ts` deployed in Supabase Edge Functions

## 2. Firebase (Crashlytics & Remote Config)
- [ ] Create Firebase project and register Android (`com.sudotechlabs.hadal`) + iOS bundle IDs
- [ ] Place `google-services.json` in `android/app/` and `GoogleService-Info.plist` in `ios/Runner/`
- [ ] Configure Remote Config keys matching `RemoteConfigDefaults`:
  - `silt_cloud_duration` (`4.0`)
  - `emp_disable_duration` (`1.5`)
  - `warden_ai_reaction_ms` (`85`)
  - `interstitial_duel_cadence` (`3`)

## 3. Google AdMob & UMP Consent
- [ ] Replace sample `com.google.android.gms.ads.APPLICATION_ID` in `android/app/src/main/AndroidManifest.xml` with production AdMob App ID
- [ ] Replace Google Test Ad Unit IDs in `lib/features/monetization/ads/ad_service.dart` with production Rewarded & Interstitial IDs
- [ ] Configure GDPR / EEA UMP consent message in AdMob Console

## 4. Google Play Console & App Store Connect (RevenueCat)
- [ ] Create app listing & upload first `.aab` to **Internal Testing** track
- [ ] Create the 5 IAP products:
  - `hadal_no_ads_license` ($3.99 non-consumable)
  - `hadal_tactical_pack` ($2.99 non-consumable)
  - `hadal_season_pass` ($4.99)
  - `hadal_shards_small` ($0.99 consumable)
  - `hadal_shards_large` ($3.49 consumable)
- [ ] Link Play Console / App Store Connect to RevenueCat
- [ ] Verify launcher icon (`flutter_launcher_icons`) & privacy policy / data safety forms

## 5. Final Release Build Commands
```powershell
flutter analyze
flutter test
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols/android --dart-define-from-file=dart_defines.json
```
