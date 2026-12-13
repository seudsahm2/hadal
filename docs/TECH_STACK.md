# HADAL v3 — Production Tech Stack

> **Status:** Authoritative v3 tech stack. Replaces v1 `TECH_STACK.md` (2D split-screen / `flame_audio` / Rive portrait setup).

---

## 1. Core Engine, 3D Pipeline & Rendering (Client)
* **Framework:** Flutter SDK (Latest Stable, **Impeller** rendering engine enabled, locked to landscape via `DeviceOrientation.landscapeLeft` / `landscapeRight`).
* **Game Loop & Camera:** `flame` (`FlameGame` fixed-step `1/60s` accumulator) paired with HADAL's custom 3D chase projection and depth-sorted mesh renderer (`Cam3D` in `lib/features/descent/render/trench_3d.dart`, `course_mesh.dart`, `ship_model.dart`).
* **3D Asset Pipeline (`.glb` → Binary Course & Runtime Meshes):**
  * **44 Authoritative `.glb` Assets** (`8` ships, `8` track power-ups, `8` hazard creatures, `20` Season 1 ocean structures; extensible to `#21–#30` in Season 2). Lossless masters live in `art_source/v3_masters/models/`; the 24 runtime models (ships, power-ups, creatures) are bundled as optimised copies under `assets/models/`, while the 20 structures are build-time inputs compiled into `assets/ocean/`. See `docs/ASSET_PIPELINE.md`.
  * **Build-Time Compiler (`tools/build_ocean_course.py` v3):** Compiles modular `.glb` structures into compact gzipped mesh chunks, collision voxels/channel bounds, racing splines, **named node sockets** (`Socket_Track_Entry`, `Socket_SlalomGate_*`, `Socket_Creature_*`, etc.), and **animation clip track tables** (`ActiveLoop`, `Overdrive`, `CollapseSurge`).
* **State & HUD Overlays:** `flutter_riverpod` + throttled `ValueNotifier`s (`<= 10 Hz` HUD updates) so the 60–120 FPS simulation loop never triggers root widget rebuilds.

## 2. Audio & Haptics (`flutter_soloud` 6-Bus Engine)
* **Audio Engine:** `flutter_soloud` (C++ native low-latency mixing, gapless `.ogg` Vorbis looping, real-time pitch shifting for engine RPM & combo chains, 3D inverse-distance spatial attenuation, and live low-pass filtering). *Replaces `flame_audio`.*
* **Source & Production Formats:**
  * Studio masters archived as 16-bit 44.1 kHz `.wav` (**93 files** across 7 categories).
  * Production app bundle uses gapless **OGG Vorbis (`-q:a 4`, ~15–18 MB total)** under `assets/audio/ogg/`.
  * All track routing, ducking, socket attachments, and trigger events are data-driven from `assets/audio/manifests/master_audio_index_all_7_categories.json` + the 7 category manifests.
* **Haptics:** Flutter `HapticFeedback` + `vibration` for micro-pulses on proximity skims, boost-gate chains, power-up hits, and boss strikes.

## 3. Data-Driven Playable Story & Local Persistence
* **Story Engine (`StoryDirector`):** Pure Dart event-driven director reading `assets/story/story_index.json` and `assets/story/season_01_the_lantern.json` (zero hardcoded story chapters; drop-in Season 2+ support).
* **Local Persistence:** `hive_ce` (`hive_ce_flutter`) + `flutter_secure_storage` for offline progression (unlocked sectors, mission stars, 8-tier ship upgrades/reforges, Lumen, Pearls, pilot unlocks, audio/caption settings, and cached Daily Shift bests).

## 4. Async Echoes, Live Multiplayer & Backend (Supabase)
* **Auth & Database:** `supabase_flutter` (Anonymous instant guest auth + optional Google/Apple linking, PostgreSQL with strict Row-Level Security via `supabase/migrations/001_hadal_schema.sql`).
* **Asynchronous Echo Racing (Primary Online Mode):** Finished runs serialize deterministic input streams + seed (~6 KB Echo files) for instant zero-queue matchmaking by Depth Rank and global Daily Shift leaderboards.
* **Server Verification & Matchmaking:** Supabase Edge Functions (Deno/TypeScript — `matchmake-elo` and Echo verification) prevent client-side cheat scores and reward tampering.
* **Real-Time Rooms & World Raids:** Supabase Realtime Broadcast + Presence (`15–20 Hz`) for 1v1 Wager Duels, Friend Rooms, and Global World Raid boss HP sync.

## 5. Monetization, LiveOps & Observability
* **Ads:** `google_mobile_ads` + Google UMP (`ConsentInformation`) for opt-in Rewarded Ads (`2x` payout, Mystery Crate, +1 Daily Shift, Emergency Hull Patch) and capped non-punishing Interstitials.
* **IAP:** `purchases_flutter` (RevenueCat) for `hadal_no_ads_license`, `hadal_season_pass`, and Lumen/Pearl packs.
* **Observability & Live Tuning:** `firebase_core`, `firebase_crashlytics`, `firebase_remote_config` (live combat/economy balancing without store releases).
* **CI/CD:** Codemagic / GitHub Actions building obfuscated Android `.aab` with split debug symbols.

## 6. Core `pubspec.yaml` Dependencies (v3 Baseline)
```yaml
dependencies:
  flutter:
    sdk: flutter
  flame: ^1.36.0
  flutter_soloud: ^5.5.2
  flutter_riverpod: ^2.6.1
  hive_ce_flutter: ^2.2.0
  flutter_secure_storage: ^9.2.4
  vibration: ^3.1.3
  supabase_flutter: ^2.8.4
  purchases_flutter: ^8.6.0
  google_mobile_ads: ^5.3.1
  firebase_core: ^3.12.1
  firebase_crashlytics: ^4.3.4
  firebase_remote_config: ^5.4.2
```
