# HADAL v3 — Engineering Rules & Verification Constitution

> **Purpose:** Non-negotiable engineering rules for all Antigravity / Claude implementation phases (`V3-1` → `V3-6`). Replaces v1 `HADAL Engineering Rules & Checklist.md`.

---

## 1. 60–120 FPS Mobile Performance Contract (Mid-Range Android Baseline: Samsung Galaxy A15)
1. **Zero Hot-Loop Allocations:** Never allocate `Paint`, `Path`, `Rect`, `Offset`, `Vector3`, `Float32List`, or closures inside `update(dt)` or `render(canvas)`. Reuse pre-allocated scratch buffers and object pools.
2. **Widget Tree Isolation:** Never drive per-frame simulation coordinates through `setState` or root `ref.watch`. Flame owns the fixed-step loop; HUD overlays consume throttled `ValueNotifier`s (`<= 10 Hz`) or Riverpod `.select(...)` on discrete state transitions (hull %, boost charges, held power-up, combo count).
3. **3D Asset & Memory Budgets:**
   * Decode/upload textures at mobile draw sizes; keep total compressed `.ogg` audio under **20 MB** and active simultaneous voices capped at **16 channels** inside `flutter_soloud`.
   * Stream BGM (`bus_bgm`) and long ambience (`bus_ambience`) from disk; preload short combat, engine, creature, and UI SFX into RAM.
   * Keep active visible scene geometry within smooth mobile frame budgets (~12–18k rendered triangles per active course segment + active ships/bosses via frustum/distance culling).

## 2. Pure Deterministic Simulation Boundary
1. **Strict `sim/` Isolation:** Every file under `lib/features/descent/sim/` MUST remain pure Dart with **zero** `package:flutter/*` or `package:flame/*` imports.
2. **Deterministic RNG Only:** All track assembly, power-up placement rolls, hazard timings, and AI decisions MUST use `DescentRng(seed)`. Never call unseeded `Random()` or `DateTime.now()` inside simulation logic.
3. **Fixed-Step Physics:** Step simulation strictly at `dt = 1 / 60` with clamped accumulator (`maxDt = 0.05`) so app pauses or lag spikes never tunnel ships through walls or skip socket triggers.
4. **Schema Versioning:** Every saved progress record (Hive), Echo replay payload, and JSON manifest (`story_index.json`, `season_*.json`) MUST carry a `schema_version` field.

## 3. Asset, Socket & Audio Data-Driven Contracts
1. **Zero Hardcoded Asset Paths in Gameplay Code:** Ships, power-ups, creatures, structures, audio IDs, and missions MUST resolve through their typed specs/manifests (`assets/audio/manifests/*.json`, `assets/story/*.json`).
2. **Socket Naming Integrity:** Never invent or rename `.glb` sockets in Dart code. Always bind triggers, boost rings, perch mounts, and story beats to the exact node names exported from the `.glb` files (e.g., `Socket_Track_Entry`, `Socket_SlalomGate_01..06`, `Socket_TitanSkull_MouthPerch`, `Socket_ZeroVis_DarknessVolume`).
3. **Audio Polish Rules:**
   * Apply `±5–6%` pitch randomization on rapid/repeated SFX (flak shots, coins, impacts, crit hits).
   * Apply semitone combo pitch escalation `pow(2.0, min(combo, 8) / 12.0)` on `race_03_boost_gate_combo_chime` and `move_04_proximity_skim_near_miss`.
   * Apply dynamic `650 Hz` underwater low-pass filter on `bus_bgm` when hit by `Sonar Disruptor`, entering `Socket_ZeroVis_DarknessVolume`, or when hull HP `< 25%`.

## 4. Playable Story Rules (Zero Text-Wall Policy)
1. **No Blocking Lore Screens:** Never interrupt gameplay flow with mandatory multi-paragraph story dialogs between levels.
2. **Playable Beats First:** Every story progression moment MUST execute via `StoryDirector` listening to simulation/socket events (spawning Ghost Echoes, switching `.glb` animation clips, firing boss attacks, ducking BGM).
3. **Optional Diegetic Radio Strip:** Cockpit radio blips are strictly 1 line (`<= 12 words`), auto-dismiss in `<= 2.8s`, never block input, and respect a user `showRadioCaptions` toggle.
4. **Multi-Season Extensibility:** `StoryDirector` MUST load seasons dynamically from `assets/story/story_index.json` so dropping in `season_02_the_rising.json` (Structures `#21–#30`) requires zero Dart changes.

## 5. Security, Privacy & Monetization Integrity
1. **No Client Secrets:** Never commit API secrets or service-role keys. Pass public keys via gitignored `dart_defines.json`.
2. **UMP Consent Before Ads:** Resolve Google UMP consent before initializing `google_mobile_ads`.
3. **Respectful Ad Rules:** Never show interstitials during the first 5 lifetime races, never immediately after a 1st-place win, and permanently suppress all interstitials if `hadal_no_ads_license` is owned.

## 6. Mandatory Per-Phase Verification Gate
Before marking any phase in `docs/IMPLEMENTATION_PLAN_V3.md` complete, ALL 5 checks must pass:
- [ ] `flutter analyze` exits with **0 errors and 0 warnings**.
- [ ] `flutter test` passes **100%** of unit, manifest-validation, determinism, and widget tests.
- [ ] All referenced `.glb`, `.ogg`, and `.json` asset paths exist and parse without runtime missing-asset exceptions.
- [ ] Verified on a real Android device or emulator (`flutter run`) in landscape orientation at stable frame pacing.
- [ ] Zero v1 split-screen or v2 legacy weapon/ship references leaked into new v3 modules.
