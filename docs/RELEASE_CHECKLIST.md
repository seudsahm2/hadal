# HADAL v3 — Store Release Checklist

## 1. Environment & Secrets (`dart_defines.json`, gitignored)
- [x] `SUPABASE_URL` & `SUPABASE_ANON_KEY` configured
- [ ] `REVENUECAT_ANDROID_KEY` (`goog_...`) & `REVENUECAT_IOS_KEY` (`appl_...`) added to `dart_defines.json`
- [x] `supabase/migrations/001_hadal_schema.sql` executed in Supabase SQL Editor
- [ ] Echo storage bucket & `verify-echo` / `matchmake-elo` Edge Functions deployed in Supabase

- [ ] **Store builds compile out the developer tools:** add `--dart-define=HADAL_DEV_MENU=false` to the store build command, or set `"HADAL_DEV_MENU": false` in the store's `dart_defines.json`. Without it, 7 taps on the HADAL title open unlock-all and grant-everything (`lib/core/dev/dev_mode.dart`).

## 2. Audio & 3D Asset Production Verification
- [ ] All **93 `.wav` studio masters** converted to gapless `.ogg` Vorbis (`-q:a 4`) under `assets/audio/ogg/` (total audio size `<= 20 MB`)
- [ ] All **8 audio JSON manifests** present in `assets/audio/manifests/` and passing `test/audio_manifest_test.dart`
- [ ] All **44 `.glb` assets** (8 ships, 8 power-ups, 8 creatures, 20 Season 1 structures) compiled/verified with zero missing sockets
- [ ] `assets/story/story_index.json` & `assets/story/season_01_the_lantern.json` passing `test/story_manifest_test.dart`
- [ ] Legacy v1 unused PNGs/split-screen shaders/old audio files removed from `pubspec.yaml` to keep `.aab` lean

## 3. Firebase (Crashlytics & Remote Config)
- [ ] Register Android (`com.sudotechlabs.hadal`) + iOS bundle IDs in Firebase Console
- [ ] Place `google-services.json` in `android/app/` and `GoogleService-Info.plist` in `ios/Runner/`
- [ ] Configure v3 Remote Config keys matching `RemoteConfigDefaults`:
  - `trident_damage` (`26`)
  - `aegis_duration_sec` (`5.0`)
  - `disruptor_lpf_duration_sec` (`2.5`)
  - `boss_raid_hp_multiplier` (`1.0`)
  - `daily_rewarded_ad_cap` (`5`)
  - `interstitial_race_cadence` (`3`)

## 4. Google AdMob & UMP Consent
- [ ] Replace sample `com.google.android.gms.ads.APPLICATION_ID` in `android/app/src/main/AndroidManifest.xml` with production AdMob App ID
- [ ] Replace Test Ad Unit IDs in `lib/features/monetization/ads/ad_service.dart` with production Rewarded & Interstitial IDs
- [ ] Create the consent messages for Europe and the US states in AdMob, then try them on a phone as listed in [STORE_RULES.md](STORE_RULES.md). The app asks for no ad before `canRequestAds` (`test/ad_consent_test.dart`).
- [ ] Publish the [privacy policy](PRIVACY_POLICY.md) and a page for account deletion, and enter the answers of [STORE_RULES.md](STORE_RULES.md) in Play Console

## 5. Google Play Console & RevenueCat (v3 Products)
- [ ] Upload signed `.aab` to **Internal Testing** track
- [ ] Verify v3 RevenueCat IAP products:
  - `hadal_no_ads_license` ($4.99 non-consumable — removes interstitials + unlocks exclusive Obsidian Gold livery)
  - `hadal_season_pass` ($4.99 — Season 1 "The Lantern" cosmetic & reward track)
  - `hadal_pearls_small` ($1.99 consumable)
  - `hadal_pearls_large` ($4.99 consumable)
  - `hadal_lumen_pack` ($0.99 consumable)
- [ ] Confirm Android manifest locks landscape (`android:screenOrientation="sensorLandscape"`) and Privacy Policy / Data Safety forms are complete

## 6. Final Release Build Commands
```powershell
flutter analyze
flutter test
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols/android --dart-define-from-file=dart_defines.json --dart-define=HADAL_DEV_MENU=false
```
