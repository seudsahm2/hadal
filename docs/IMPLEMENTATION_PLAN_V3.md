# HADAL v3 — Master Phased Migration Plan & Phase V3-1 Spec

> **Status:** Active Execution Plan. Replaces `IMPLEMENTATION_PLAN_V1.md`.
> **Execution Rule for Antigravity / Claude:** Implement strictly **one phase at a time**. Do not start Phase `N+1` until every Automated Test and Manual Verification Gate in Phase `N` passes with zero errors.

---

## Phase Overview

| Phase | Title | Status | Core Deliverable |
|---|---|---|---|
| **V3-1** | Asset Pipeline, 6-Bus `flutter_soloud` Audio & Story Manifests | `[x] DONE` (see §9) | Clean v3 docs, 93 `.wav → .ogg` pipeline, `SoLoudAudioManager`, `StoryRepository` loader, upgraded `build_ocean_course.py` socket/anim exporter, automated manifest tests |
| **V3-2** | 8 Tiered `.glb` Submersibles & Ship Special Abilities | `[x] DONE` (pending on-device review, see §10) | `ROV-7` → `Ω-X1` 3D hulls, Hangar upgrade/reforge, dynamic RPM engines (`eng_01`–`03`), all 8 ship active specials + Cat 4 audio |
| **V3-3** | 8 `.glb` Track Power-Ups & Combat Overhaul | `[~] IN PROGRESS` — parts 1–3 (hull HP, power-ups, power-up models) done, see §11 | `Apex Trident` → `Pulse-Net Hook`, placement drop odds, counterplays, Cat 5 audio, `650 Hz` disruptor LPF |
| **V3-4** | 20 Modular Ocean Structures & 8 Biome Worlds | `[~] IN PROGRESS` — part 1 (8 oceans from the 13 straight structures) done, see §12 | Modular track assembler (`Socket_Track_Entry` → `Exit`), boost-gate chains, proximity skims, Cat 2 spatial ambience & synced hazard audio |
| **V3-5** | 8 Hazard Creatures & Playable `StoryDirector` Engine | `[ ] Pending` | Creatures `#1–#8` mounted on perch sockets + weak points + Cat 6 audio; `StoryDirector` executing all 24 missions in `season_01_the_lantern.json` across 5 narrative formats |
| **V3-6** | Category 7 UI Juice, Online Echoes, World Raid & Release | `[ ] Pending` | All 17 Cat 7 UI/Economy/MP SFX, Supabase Echo sync, World Raid boss events, AdMob UMP + RevenueCat v3 keys, release `.aab` |

---

## Phase V3-1: Asset Pipeline, 6-Bus `flutter_soloud` Audio & Story Manifests (ZERO-ASSUMPTION SPEC)

### 1. Goal & Scope
Establish the rock-solid v3 asset, audio, and story data foundation **without breaking the currently runnable v2 race loop** yet. By the end of Phase V3-1:
1. All legacy v1 docs are removed from `docs/` and replaced by the v3 set: `HADAL_V3_BALANCE_AND_DATA_CONTRACTS.md`, `HADAL_V3_VISUAL_DESIGN_BIBLE.md`, `HADAL_ENGINEERING_RULES.md`, `TECH_STACK.md`, `RELEASE_CHECKLIST.md`, `ASSET_PIPELINE.md`, plus this file. *(A narrative design doc for the playable story — `HADAL_V3_DESIGN.md` — is still to be written alongside the story manifests.)*
2. All **93 `.wav` studio masters** are converted into gapless **`.ogg` Vorbis** files organized cleanly under `assets/audio/ogg/`, with all **8 `.json` audio manifests** under `assets/audio/manifests/` and **2 story manifests** (`story_index.json`, `season_01_the_lantern.json`) under `assets/story/`.
3. A production **`SoLoudAudioManager`** (`flutter_soloud`) replaces `flame_audio` with all 6 buses, dynamic pitch/LPF/ducking controls, and manifest-driven ID lookup.
4. Pure-Dart **`StoryModels` & `StoryRepository`** parse and validate `story_index.json` and `season_01_the_lantern.json` (including cross-checking every referenced audio ID against the audio manifests).
5. `tools/build_ocean_course.py` is upgraded (v3) to parse `.glb` node sockets (`Socket_*`) and animation clip metadata (`ActiveLoop`, `Overdrive`, `CollapseSurge`, etc.) into structured JSON/Dart metadata ready for Phases V3-2 through V3-5.

### 2. Required Asset Directory Layout (`pubspec.yaml` Declarations)
Register these asset paths in `pubspec.yaml`:
```yaml
flutter:
  assets:
    - assets/audio/manifests/
    - assets/audio/ogg/01_music/
    - assets/audio/ogg/02_ambience/
    - assets/audio/ogg/03_engines/
    - assets/audio/ogg/04_abilities/
    - assets/audio/ogg/05_powerups/
    - assets/audio/ogg/06_creatures/
    - assets/audio/ogg/07_ui_mp/
    - assets/story/            # register once the story manifests exist
    - assets/models/           # glb_registry.g.json
    - assets/models/ships/
    - assets/models/powerups/
    - assets/models/creatures/
```
> Structures are **not** bundled: they are build-time inputs (masters in `art_source/v3_masters/models/structures/`) compiled into `assets/ocean/` by `tools/build_ocean_course.py`. Bundling the raw structure GLBs would add ~64 MB for nothing.

### 3. Audio Compression & Folder Sort Pipeline (`tools/prepare_audio.py`)
Antigravity must create `tools/prepare_audio.py` (using `ffmpeg -c:a libvorbis -q:a 4`):
* **Input:** The 7 category ZIPs in `art_source/v3_masters/zips/audio/` (93 `.wav` + 8 `.json`); the tool unpacks masters to `art_source/v3_masters/audio_wav/` itself.
* **Behavior:**
  1. Copies all 8 `.json` manifests into `assets/audio/manifests/` and rewrites `.wav` extensions in the copied runtime manifests to `.ogg` (keeping original `.wav` masters untouched outside the APK).
  2. Converts every `.wav` to gapless `.ogg` (`44.1 kHz`, `-q:a 4`) into its exact category folder (`01_music` through `07_ui_mp`).
  3. Verifies exact count = **93 `.ogg` files** and prints total compressed MB (fails if `> 22.0 MB` or any file is 0 bytes).

### 4. `SoLoudAudioManager` Contract (`lib/core/audio/soloud_audio_manager.dart`)
Implement a singleton/Riverpod-provided audio service backed by `flutter_soloud`:
* **Initialization:**
  * Loads `assets/audio/manifests/master_audio_index_all_7_categories.json` and all 7 category manifests into a typed `Map<String, AudioAssetEntry>` keyed by `id` (e.g., `'bgm_reef_rapids'`, `'pwr_01_apex_trident_fire'`, `'creature_08a_titan_maw_leviathan_horn_roar'`).
  * Preloads Categories 3, 4, 5, 6, and 7 into RAM; streams Categories 1 (BGM) and 2 (Ambience).
  * Enforces `maxActiveVoices = 16` on `bus_combat`.
* **Required Public API:**
  * `Future<void> init()` / `Future<void> dispose()`
  * `Future<void> playBgm(String id, {int crossfadeMs = 900})` (gapless loop; no-op if same ID already playing)
  * `Future<void> playStinger(String id)` (ducks `bus_bgm` to `0.22`, restores smoothly on completion)
  * `Future<void> playAmbienceBase(String id)` + `Future<int> playSpatialLoop(String id, {required double x, required double y, required double z})`
  * `Future<void> startEngineLoop(String engineAudioId)` + `void updateEngineSpeed(double speedRatio01)` (maps pitch `0.75 → 1.65`)
  * `Future<void> playSfx(String id, {double? pitchMultiplier, double jitterPercent = 0.0})`
  * `Future<void> playSpatialSfx(String id, {required double x, required double y, required double z, bool duckBgm = false})`
  * `Future<void> playComboChime(String id, int comboCount)` (applies `pow(2.0, min(comboCount, 8) / 12.0)`)
  * `void setUnderwaterLowPass({required bool enabled, double cutoffHz = 650.0, int rampMs = 200})`
  * `void updateListenerPosition(double x, double y, double z)`
  * `void setMuted({bool? musicMuted, bool? sfxMuted})` (persisted to Hive)
* **Testability Rule:** Abstract the low-level `SoLoud` backend behind a thin `AudioBackend` interface so unit tests run cleanly on headless CI/Windows without native audio hardware!

### 5. `StoryRepository` & Typed Models (`lib/features/descent/story/`)
Create pure-Dart immutable models (`story_models.dart`) and loader (`story_repository.dart`):
* Models: `StoryIndex`, `SeasonSummary`, `SeasonBlueprint`, `SectorSpec`, `MissionSpec`, `MissionFormat` enum (`combatDescent`, `echoChase`, `guardianGauntlet`, `shiftEscape`, `returnExtraction`), `StoryBeat`, `RewardSpec`.
* `StoryRepository.loadSeason(String seasonId)` loads and validates JSON from `rootBundle` (or injected asset loader for pure Dart unit tests).
* **Zero-Assumption Validation:** Reject unknown `format` strings, empty `course_structures`, or missing `recommended_ship` fields at parse time.

### 6. GLB Socket & Animation Inspector Upgrade (`tools/inspect_glb_sockets.py` / `tools/build_ocean_course.py`)
Add a pure-Python GLB metadata extractor (`tools/inspect_glb_sockets.py`) that scans all 44 GLB masters (`art_source/v3_masters/models/`), using `tools/v3_asset_catalog.py` for canonical IDs:
* Reads the glTF JSON chunk directly (zero heavy 3D dependencies required).
* Extracts every node whose name starts with `Socket_`, `CannonPod_`, `Thruster_`, `Sonar_`, `Bow_`, `Nose_`, `EMP_`, `WingTip_`, `HelixNova_`, `ForceAegis_`, `Disruptor_`, or `MaelstromWake_` along with its local `[x, y, z]` translation and quaternion rotation.
* Extracts every animation clip name (`animations[].name`) and duration.
* Writes `assets/models/glb_registry.g.json` so Dart code and automated tests can verify every socket referenced by `season_01_the_lantern.json` and the audio manifests actually exists inside the `.glb` binaries!

### 7. Mandatory Automated Tests for Phase V3-1
Antigravity MUST write and pass all 4 test suites before completing Phase V3-1:
1. **`test/audio_manifest_test.dart`:** Loads `master_audio_index_all_7_categories.json` and all 7 category manifests; verifies exactly **93 audio entries**, zero duplicate IDs, and confirms every referenced `.ogg` file exists on disk.
2. **`test/soloud_audio_manager_test.dart`:** Uses a mock `AudioBackend` to test `playBgm` crossfade, `playStinger` BGM ducking (`0.22`), `updateEngineSpeed` pitch clamping (`0.75–1.65`), `playComboChime` semitone math (`combo 0 → 1.0`, `combo 8 → 2^(8/12)`), `setUnderwaterLowPass(650.0)`, and `16`-voice cap enforcement.
3. **`test/story_manifest_test.dart`:** Parses `story_index.json` and `season_01_the_lantern.json`; verifies 8 sectors, 24 missions, all valid `MissionFormat` values, and cross-validates **every single audio ID** in `season_01_the_lantern.json` against the 7 audio manifests (catches any typo before runtime!).
4. **`test/glb_registry_test.dart`:** Loads `assets/models/glb_registry.g.json` and verifies all 44 `.glb` models are indexed with non-empty mesh/socket/animation entries.

### 8. Phase V3-1 Manual Verification Checklist
1. Run `python tools/prepare_audio.py` → confirm 93 `.ogg` files generated and total size `< 20 MB`.
2. Run `python tools/inspect_glb_sockets.py` → confirm `assets/models/glb_registry.g.json` generated for all 44 `.glb` files.
3. Run `flutter pub get && flutter analyze && flutter test` → confirm **0 errors, 0 warnings, 100% tests passing**.
4. Run `flutter run` on Android device → confirm Main Menu plays `bgm_01_menu_hangar.ogg` gaplessly via `flutter_soloud`, UI buttons trigger `ui_01_button_click_sonar_tap_oneshot.ogg`, and exiting/backgrounding pauses audio cleanly.

---

### 9. Phase V3-1 Progress Log (2026-12-11)
**Done**
- [x] 51 designer ZIPs archived in `art_source/v3_masters/zips/`; canonical IDs in `tools/v3_asset_catalog.py`.
- [x] `tools/import_v3_models.py`: 44 masters extracted; 24 runtime GLBs optimised (runtime set 97 MB → 44.9 MB: textures ≤ 512 px, 16-bit indices, 8-bit vertex colour; sockets/animations untouched).
- [x] `tools/inspect_glb_sockets.py` → `assets/models/glb_registry.g.json` (549 sockets, every one with a semantic role; resolved track entry/exit for all 20 structures).
- [x] `tools/prepare_audio.py`: 93 WAV → OGG (7.26 MB), 8 normalised schema-v3 manifests with every socket/animation reference resolved and verified.
- [x] `test/audio_manifest_test.dart` and `test/glb_registry_test.dart` passing.

- [x] Story pack delivered and corrected (`assets/story/`): schema v3, canonical structure IDs, 4 broken socket/clip references repaired, one 13-word radio line trimmed; originals archived in `art_source/v3_masters/story_original/`.
- [x] `StoryModels` / `StoryRepository` + `test/story_manifest_test.dart` (8 sectors, 24 missions, all 5 formats; every audio id, socket, clip, model and unlock cross-checked against the soundbank and GLB registry).
- [x] `AudioBackend` (+ `FakeAudioBackend`), `SoLoudBackend`, `SoLoudAudioManager` (6 buses, crossfade, 0.22 stinger duck, 0.75–1.65 engine pitch, combo semitones, 650 Hz LPF, 16-voice combat cap, persisted mute) + `test/soloud_audio_manager_test.dart` (11 tests).
- [x] `flame_audio` retired: the legacy `HadalAudioEngine` API now runs on SoLoud; menu/race music, UI tap, countdown, boost, pickup, impact, nova and win/lose stingers use the v3 soundbank.
- [x] Decisions: HUD fonts Exo 2 + JetBrains Mono (Rajdhani, Lilita One, Nunito unbundled, −1.5 MB); `hadal_no_ads_license` = $4.99; all new v3 runtime assets ship in the bundle.

**Remaining**
- [ ] On-device check (gapless menu BGM, UI click, background/resume pause) — step 4 of §8.

### 10. Phase V3-2 Progress Log
**Part 1 — ships visible & flyable (2026-12-11)**
- [x] `tools/bake_ship_lods.py`: race/show LODs for all 8 hulls (7.6 MB; replaces 15 MB of unused full hulls in the bundle).
- [x] Renderer: per-vertex paint, per-hull cruise clip (`Swim_*`), engine glows from thruster sockets, team colour on cyan emissive strips, metal reflections tinted by albedo.
- [x] Race + garage draw each ship's own hull (v2 ship → closest v3 hull by role until the 8-tier roster lands in part 3).
- Deviation from the plan: designer VFX meshes are not drawn as geometry; abilities (part 2) use the game's FX system from sockets — cheaper and consistent with the existing glow look.

**Part 1b — performance:** `far` LOD (~2.3k verts) drawn when a hull is under 150 px on screen (most rivals, most of the race) for low-end phones.

**Part 2 — roster + abilities (2026-12-11)**
- [x] Roster swapped to the 8 v3 hulls (`ShipId.rov7 … leviathan`), v2 saves migrate (ownership/class/levels kept; `test/ship_roster_test.dart`). Every boss now awards a hull; the Leviathan is earned from the final boss (never sold).
- [x] 8 ship specials in the deterministic sim, reusing proven weapon code (harpoon tow, flak, homing torpedoes, cloak, cone/area stuns, ram); bots fire each at its sensible moment.
- [x] Pilot specials → passive perks (doc §1.2).
- [x] Ability sounds from the Cat 4 soundbank, socket-anchored ability auras.
- [x] Balance verified in mirror races (`test/ability_balance_test.dart`); deviations recorded in the Balance doc §2 notes.
- Deferred to V3-3 (decision for the user): hull HP / knockouts — specials and current combat use the tested stun model.

**Fix — boost-speed flicker (user report):** the chase camera followed the raw 60 Hz sim position while hulls draw interpolated, so on 90/120 Hz screens the hull shook against the camera (worst at boost: one step ≈ 25 units). Camera now follows the interpolated focus; the rock-avoidance pull-in is smoothed (no jump cuts); far-LOD switching has hysteresis. Measured hull shake at 120 Hz: 1.20 → 0.08; 90 Hz worst spike 110 → 24 (`test/camera_smoothness_test.dart`).

**Part 3 — garage (2026-12-11)**
- [x] Signature Special panel (name, effect, recharge) and a tier 1–8 roster strip (owned / locked, tap to jump). Upgrades (5 levels) + Reforge were already in place from v2 and match the doc's model.

**V3-2 status:** done pending on-device review. **Next phase:** V3-3 power-ups & combat (includes the hull-HP decision).

### 11. Phase V3-3 Progress Log
**Decision (user, 2026-12-11): hull HP = "breach & reboot".** The docs give damage numbers but never define 0 HP. Hits still stun *and* chip hull; at 0 HP the hull breaches (2.5 s limp at 30 % speed, damage-immune), then reboots with 40 % hull and 1 s grace. Nobody is knocked out of a race; story missions may treat a breach as a fail where the story needs it.

**Part 1 — hull HP (2026-12-11)**
- [x] `maxHull` = 90 + 140 × Strength rating (doc range ≈100 → 165; the Hull Armor upgrade now matters). Damage values in `HullTuning` (doc where given: head-on 22 + 0.6 s grace, creatures 22).
- [x] Scrape damage scales with impact (6 × (0.15 + severity)): the doc's flat −6 made ~55 HP/race of wall brushes and breached 88 % of races; squared was too lenient (20 %). Now: breach in ~45 % of races, 0.14 per racer, 41 % go critical (`test/hull_balance_test.dart`).
- [x] Vortex Charge 4.0 → 3.5 s and ram 18 → 12 (invulnerability is worth more with HP; balance band kept).
- [x] HUD hull bar (pulses when critical, REBOOTING), hull-critical alarm, 650 Hz music muffle below 25 % / while breached (doc), breach FX + smoke trail on damaged hulls.

**Part 2 — the 8 power-ups (2026-12-11)**
- [x] `PowerUp` (Apex Trident … Pulse-Net Hook) replaces the 8 legacy weapons; `WeaponType` is now only the sim's internal projectile kinds. Rail-Lance, Cryo Cutter and Fusion Shell code removed.
- [x] Doc placement odds (`PowerUpTuning.odds`, each place sums to 100: leaders draw Aegis/Anchor, back-markers Nova/Slipwarp; the leader never gets Slipwarp).
- [x] New effects: Force Aegis (blocks one attack — the dome shatters over 0.3 s so a whole trident volley / swarm is absorbed — then a 1.15x deflect surge; EMP strips it), Anchor Vortex world snare (boost/warp escape), Slipwarp blink (lands on the racing line if the far side is rock), Sonar Disruptor (bots wobble; Varga resists 40 %).
- [x] Bots use each power-up at its moment (shield held for a threat, snare for a tailgater).
- [x] Arsenal shop removed (v3 power-ups are pickup-only): v2 purchases refunded once at the price paid (600/900/1400 Lumen, 40 Pearls); Arsenal screen → Power-Up guide (effect, counter, most-common place).
- [x] Cat 5 launch/impact sounds wired; aegis dome and anchor whirlpool drawn.
- [x] `test/powerups_sim_test.dart` (doc gate: every power-up does what its card says) and `test/powerup_balance_test.dart` (places gained per use vs same-place baseline). Slipwarp 1.65x / 2.5 s → 1.5x / 2.0 s (+0.72 → +0.53 places/use); the rest −0.08 … +0.21.

**Part 3 — power-up models in the race (2026-12-11)**
- [x] `tools/bake_powerups.py`: the 8 staged designer scenes split into 23 posed parts (capsule, bolt, missile, claw, tether, dish, blast, shield, ripple, anchor device, whirlpool, warp bubble, scramble rings, net), ~1.6 MB bundled.
- [x] Renderer: an unlit additive pass for `VFX_*` shells with a fresnel falloff (shells glow at the rim and stay see-through face-on instead of stacking to white). Ships are unchanged.
- [x] Track pickups are the glass capsules; they cycle through all 8, because the item is rolled on collection by placement odds. Shots are real torpedoes, missiles and claws; also the Nova blast, Aegis dome and impact ripple, Anchor device and whirlpool, Slipwarp bubble, Disruptor dish and scramble rings, Pulse-Net net and braided tether.
- [x] Flat 2D rings replaced by model effects: pickup burst, hits, and the area specials (Sonar Concussion → acoustic dishes, EMP → shock dome, Vortex Charge → whirlpool, Zero-Drag Warp → warp bubble). Ship-specific special VFX from the hull GLBs are still to come.
- [x] The HUD slot, Power-Up guide and a new pickup card show the live 3D capsule of the exact power-up, in its colour.
- [x] `test/powerup_models_test.dart` (parts exist and load, budget under 4.5k verts, preview sheet in `build/powerup_previews/`); combat snapshots now also cover pickup, swarm, warp, scramble and hook.

**Playtest fixes (2026-12-11, user video + feedback)**
- [x] **Auto-lock** (user request): Trident, Swarm, Hook and Disruptor lock the nearest rival ahead within range (1600 / 1300 / 1100 / 1000). Trident bolts home onto the lock, and a reticle marks the locked rival while you hold the item. A volley hits each hull once (otherwise 3 converging bolts dealt 78 HP and breaches jumped from 0.20 to 0.47 per racer); with that, the doc's 26 HP holds (breaches 0.25). Homing turn rate is 1.6 rad/s (3.2 made immunity specials dominate). Re-balance with reliable hits:
  - Slipwarp 1.5x → 1.4x (+0.52 places per use).
  - Zero-Drag Warp 2.0 → 1.6 s.
  - Salvo stun 1.35x → 1.5x.
  - Specials in mirror races 2.30–2.69.
  - Acoustic Ghost's lock-break also sheds auto-locked shots.
- [x] Pickup popup removed (it covered the course). The HUD slot pops the large spinning 3D capsule of the exact power-up, in its colour. Track capsules are bigger, with a colour beacon and a halo with a minimum size so they read from far away.
- [x] **Heat / performance:**
  - The game locks the display to 60 Hz. The test phone ran at 120 Hz, which is twice the render work for a 60 Hz simulation.
  - Ship drawing is about 60–70 % of frame time. Objects at least 1000 units from the camera use a linearised projection (about −13 % frame time; under 1 px error, `test/cam_affine_test.dart`).
  - Power-up models skip the glow pass when small on screen.
  - Benchmarks are in `benchmark/`.
- [x] Unbundled about 30 MB: the full power-up scenes and creature GLBs (pipeline inputs), plus dead Rail-Lance, Cryo and Fusion sounds and sprites. The unused designer impact sounds (Trident hit, Swarm hit, Hook stun) are now played.

**Playtest fixes, round 2 (2026-12-11)**
- [x] Pods: the glass capsule hid its contents, so track pods and HUD icons now draw the `core` part (the device alone: trident cluster, missile pod, nova core, aegis gyro, anchor, thruster, sonar array, claw), large, in a spinning ring of its colour.
- [x] Attack clarity:
  - Firing bursts the device out of your hull, with a kick.
  - Projectiles are bigger and have glowing tracers.
  - Hits put a crosshair and damage number on the rival, instead of centre-screen toasts; snare, scramble and block markers likewise.
  - Stinger Swarm now deals the doc's 8 HP (it used an old 6 HP constant); dead hull constants removed.
- [x] Difficulty curve (`test/difficulty_curve_test.dart`):
  - Bot pace by tier (0.88 / 0.95 / 1.0).
  - Rival hulls by tier: easy Echoes fly starter hulls; Mako and Dart only on hard.
  - Series 1–2 tiers start easier.
  - Mean place in a stock ROV-7: beginner 1.25 → 2.08 → 2.92 → 3.42 → 3.83 across series 1–5 (was 2.92 → 3.83); average player 1.25 → 3.33.
- [x] Gentle opening: the start gate used to sit inside the canyon-arch piece. It is now on 3.3 km of open water (same lap length). The first roads hold only friendly content; the knife-edge slit and arch slaloms begin on the second road.

**Playtest fixes, round 3 (2026-12-12): power-ups must reach**
- [x] Measured "used it and nothing happened" (`test/powerup_effect_rate_test.dart`, fire as soon as a rival is in view). Before: Trident 55 %, Swarm 58 %, Nova 54 %, Hook 40 %, Disruptor 13 %.
- [x] Causes found by tracing every shot:
  - 54 % of shots died on scenery.
  - Bolts were too slow to turn onto close or offset rivals and to match their altitude.
  - The swarm's wide fan overshot.
  - Lock and disruptor ranges were shorter than the view.
  - Nova's 18 m radius only reached a rival alongside.
- [x] Fixes:
  - Longer lock ranges.
  - Guided locked shots (predictive aim, 10 rad/s, altitude match above the seabed, pass scenery, keep the lock and loop back, release it on hit).
  - Swarm launched in a tight cluster at the lock.
  - Hook homes.
  - Nova 51 m (own blast drawn see-through).
- [x] Now 81–100 % for every attack. Balance holds: breaches 0.35 per racer, power-ups −0.03 … +0.22 places per use, specials 2.40–2.67 in mirror races.

**Round 4 (2026-12-12): cinematic hits + v3 ocean water**
- [x] Cinematic impact on your hits:
  - About 0.4 s of slow motion easing back, a camera punch-in and a colour flash.
  - A blast dome with shock rings, sparks and hull debris.
  - The victim spins and trails smoke.
  - An explosion sound and a heavy haptic.
  - A hull breach caused by your attack (credited through `Racer.lastHitBy`) is a bigger KNOCKOUT version. Swarm missiles trigger it at most every 1.2 s.
- [x] v3 master ocean water replaces the procedural surface and point snow: water layers along the course, the designer lens shader, and biome presets (ASSET_PIPELINE §12).

### 12. Phase V3-4 Progress Log
**Part 1 — 8 ocean worlds from the 13 straight structures (2026-12-12)**
- [x] **`tools/build_ocean_course.py` builds v3 structures:**
  - Scale is 8 units per metre, the designers' ship:structure proportion with about 25 % extra room. The lateral stretch is 1.45x (1.8–1.9x for the tight Glacial Maze, Fossil Ribs and Void Slalom) and the vertical 1.15x (1.5–1.6x for the two low ones).
  - Designer FX, particles and fish are dropped. So are parts hidden at rest (an invisible speck would still collide) and the animated hazards (crushers, jaws, shifting ceilings, creaking ribs: frozen in the rest pose they wall off the corridor; V3-5 animates them with timed collision).
  - Gates, guides and pods are drawn but not solid. Real boost rings become fly-through `GateRing`s that boost like rock arches (3–14 per ocean).
  - Lane walls are the corridor's outer envelope over ±96 units of flight height; pillars and arches stay voxel collision.
  - Only `Emissive_*` materials glow. Rock carries a masked emissive, and treating it as fully glowing painted whole walls orange or cyan.
  - The 5 classic pieces are byte-identical.
- [x] **`OceanId` (8 oceans) and `OceanCourse.of(id)`:**
  - Ocean 1 is the classic Sunlit circuit.
  - Oceans 2–8 chain their structures with 4.2 km of open water after each, and are raced over 2–4 laps (about 40 km, as the classic).
  - Each has its own biome, palette, water preset (ocean_water tier), depth profile, and the gentle opening.
  - Mesh geometry is shared and placed per ocean.
- [x] **Assignment** (doc sectors, straight structures only):

  | Ocean | Structures |
  | --- | --- |
  | Volcanic | Tectonic Crush (until the helixes arrive) |
  | Spire | Spire Slalom, Subduction Gorge, Needle Colonnade |
  | Frost | Glacial Maze, Frost-Shelf |
  | Graveyard | Fossil Ribs, Leviathan Vault |
  | Midnight | Void Loop, Void Slalom |
  | Tanglewood | Bramble Maze, Tanglewood |
  | Magma | Magma Rift |

- [x] **Play:**
  - Career series alternate two oceans, bright to deep, so all 8 appear.
  - Quick Race picks from the oceans unlocked by Depth Rank.
  - The daily race uses one ocean for everyone.
  - The countdown shows the ocean name and laps.
- [x] **Tests:**
  - `test/ocean_worlds_test.dart`: bots of all tiers finish every ocean, in 41–60 s.
  - `test/ocean_worlds_render_test.dart`: snapshots of each ocean.
  - Career, difficulty and balance tests still pass.

**Next:** part 2 — Magma Helix, Hydrothermal Spiral, both Vent Escalators, Cascade Trench, Vortex Caldera, Charybdis Eye (sloped track, paths that wind through bowls), structure ambience and hazard audio.

**Part 2, round 1: one ocean at a time, Volcanic Helix rebuilt from the originals (2026-12-12)**

Playtest verdict on part 1: the structures were "super hard … bumped again and again", every ocean "feels the same", and the volcanic GLBs (which have real circular roads) were "almost destroyed". All three were true:
- Part 1 stretched the originals 1.45–1.9x.
- It decimated them to 15k triangles and averaged their textures into vertex colours.
- It zeroed their emissive maps and tinted them, which killed the lava seams.
- It forced a straight voxel lane through structures designed around their own roads.

From here, each ocean is rebuilt and signed off before the next.

- [x] **Road structures, drawn rigidly as authored (`tools/build_road_piece.py`):**
  - Uniform scale only: 24 units per metre, 36 for the Magma Helix, whose chute wall leans over its inner lane.
  - The original geometry is kept, as are the 1K textures (512 px, base plus emissive map baked into one), the untextured emissive colours and the translucent VFX (lava falls, heat columns, ribbons, inferno, steam, waterfalls), which are additive and UV-scrolled.
  - The glTF x axis is mirrored once (the game camera is left-handed).
  - The only edit to a structure is a road-sized "mouth" cut through closed shells along the entry and exit lines. The Hydrothermal cavern is a sealed dome.
  - Particles (embers, splashes, bubbles) are dropped; the game draws its own.
  - Output: `assets/ocean/structures/<name>.bin.gz` and `_m<k>.png`, loaded only for the ocean being raced.
- [x] **The course rides the designer road:**
  - The road centreline, heading and bank are sampled every 20 units into `CoursePiece.path`.
  - `CourseCurve` is now an open path. Water roads use gentle S-bends and run straight within 1.3 km of a mouth. Inside a road structure it is the designer road itself. Later laps continue through the lap's rigid end transform; the loop no longer has to close.
  - The bank is carried everywhere: `project`, the banked `localAffine` (ships roll with the road for free), the camera roll (×0.8), and a 700-unit bank ramp on the roads either side.
  - Elevation climbs with the road; the next road starts where it ends.
- [x] **Collision and lane in the road frame:**
  - Voxels are sampled from a world occupancy grid at each (u, v, w) of the road frame, so a corkscrew's upper loop is correctly the ceiling.
  - The lane is the deck plus 40 units.
  - The racing line goes through the most open water (distance transform), biased to the centre and a 60–90 unit ride height.
- [x] **Rendering:**
  - Rigid chunks (one material and one 240-unit stretch of road each) are placed by the anchor pose of their lap, culled against the camera, and sorted by camera depth.
  - Inside a structure's span, every other drawable sorts by camera depth too, because the corkscrew folds the course back on itself.
  - There are no seabed slabs under a road structure.
  - Current ribbons beyond the structure are skipped so they can't show through rock.
  - Frame cost matches the classic pieces (Dart scene build: 18.5 ms vs 19.6 ms in the JIT harness).
- [x] **Volcanic identity:**
  - Volcanic Helix = Magma Helix, then 4.2 km of water, then Hydrothermal Helix, then 4.2 km; 2 laps.
  - The manifest's teal-grey water tint turned the molten seams olive under the absorption pass, so it is replaced by a warm, smoky preset (`WaterPreset.volcanic`).
  - Hot oceans draw the pack's cyan snow, godrays and caustics as ash and ember light.
  - The palette has a warm basalt fog, ash-flat seabed and basalt banks (`ZonePalette.seabed` and `.bank`), and boost currents in the ocean's accent colour.
  - Emissive colour is the base lifted by the glow; adding then clipping had turned molten orange into yellow.
- [x] **Difficulty: structures are scenery to thread:**
  - Voxel and lane-wall contacts below 0.55 severity are grazes: the hull slides with sparks and sound, loses 1.5 % speed, and takes no hull damage.
  - The human pilot assist pulls toward the open line when the stick is idle, and pushes off rock 0.22 s ahead.
  - `test/road_structures_test.dart`: a hands-off pilot averages 0.75 glancing contacts per helix pass (gate < 2). Before, bots took about 5 hard clips per pass in the Magma Helix.
  - Balance gates: the ability gate now races 6 seeds per combo (was 3). At 105 races per special the noise on mean place was about ±0.11, so any sim change (like soft grazes) flipped specials across the 2.25-2.75 band. With 210 races, Vortex Charge sits at 2.59 with its original 25 s cooldown.
- [x] **Tools:**
  - `tools/render_glb_preview.py` renders any original GLB (textured, emissive, VFX) as an honest reference for sign-off.

**Next (one ocean at a time):** playtest sign-off of Volcanic Helix, including whether to add the Geothermal Vent Escalator (stepped road with geyser lifts) as its third structure. Then Magma-Rift with its animated jaw gates, and the remaining oceans, each from its own originals in the same way.

---

## Summary of Upcoming Phases (Brief Specs — Detailed Specs Written 1 Phase Ahead)
* **Phase V3-2 (8 Ships & Abilities):** Wire `tier1_rov7`–`tier8_ox1` `.glb` hulls into Hangar & chase camera, 4-stat Lumen upgrades + Reforge, dynamic RPM engine loops, and all 8 ship active specials.
* **Phase V3-3 (8 Power-Ups & Combat):** Implement `Apex Trident` through `Pulse-Net Hook` in deterministic `sim/`, placement drop odds, counterplays, and Cat 5 audio + `650 Hz` disruptor LPF.
* **Phase V3-4 (20 Modular Structures):** Assemble all 8 Ocean Biomes from Structures `#1–#20` via `Socket_Track_Entry`/`Exit`, boost-gate combo chains, proximity skims, and Cat 2 spatial ambience + synced hazard audio.
* **Phase V3-5 (8 Creatures & `StoryDirector`):** Spawn Creatures `#1–#8` on perch sockets with weak points + Cat 6 audio; wire `StoryDirector` to execute all 24 missions and 30 live socket story beats from `season_01_the_lantern.json` with zero blocking text screens.
* **Phase V3-6 (UI Juice, Online & Release):** Wire all 17 Cat 7 UI/Economy/MP SFX, Supabase Echoes & World Raid sync, AdMob UMP + RevenueCat v3 products, and run `docs/RELEASE_CHECKLIST.md` to build the signed release `.aab`.

## Structure Allocation (decided Dec 2026, built 2 oceans per round)

Each ocean has 3 unique structures plus 1 shared one. Spires has 4 unique and no shared one. No shared structure appears in more than 2 oceans. Structures are used as authored (uniform scale, original textures and VFX), and the course rides each one's own road (`tools/build_road_piece.py`).

| Ocean | Unique | Shared | Status |
|---|---|---|---|
| 1 Sunlit | Vortex Caldera #1, Charybdis Eye #11, Canyon Arch | Atlantean Ruins | built |
| 2 Volcanic | Magma Helix #2, Hydro Helix #12, Geothermal Escalator #8 | Tectonic Crush #4 | built |
| 3 Spires | #6, #7, #16, #17 | – | next |
| 4 Frost | #3, #13, Sea Chasm | Subduction Gorge #7 | next |
| 5 Graveyard | #9, #19, Atlantean Ruins | Sea Chasm | |
| 6 Midnight | #10, #20, Mining Rig | Charybdis #11 | |
| 7 Tanglewood | #5, #15, Mossy Pillars | Fossil Ribs #9 | |
| 8 Magma | #4, #14, #18 | Magma Helix #2 | |

- **Ride camera:** inside a structure the camera rises by 70 and pulls back by 110. It rolls with the full road bank (0.3 outside) and looks at the racing line 650 ahead.
- **Cutaway:** the camera hides close geometry that isn't road.
- **Racing line:** Viterbi plus an elastic band, so lines avoid piers and don't swing suddenly.
- **Hull:** `HullTuning.base` changed from 90 to 108. Ride-throughs of the new structures showed hull breaches of 0.38 per racer in Sunlit and 0.26 in Volcanic.

### Playtest 3 fixes (Dec 12)

- **Incomplete structures:** the bake's triangle reduction ran on unwelded meshes and removed about 85% of the Ruins' surface. The bake now welds vertices first and rejects any reduction that loses more than 5% of the area. The Ruins are brick-built, so they ship at full detail (45k triangles, streamed in chunks).
- **Entrance cuts removed:** Charybdis and both helixes no longer have geometry trimmed at their entrances. Every structure is drawn whole.
- **Seabed under the Ruins:** the original sat inside a dome that also formed its ground. The game now draws its seabed under the Ruins (`_groundUnder`).
- **Renderer:** triangles that cross the camera's near plane are now clipped instead of dropped (dropping them left jagged holes). The overhead cutaway is gone, and inside structures the camera stays under the roof.
- **Pods:** they show only the power-up's icon model, with no rings, halos or light columns.
- **Hull:** a breach reboots to full hull, and an undamaged hull repairs 5% of its max per second after 3 s without damage (`HullTuning.repairDelay`, `HullTuning.repairRate`).

### "Ships pass through walls" (Dec 13)

The simulation was never the problem: across 6 full races, no ship centre came within 45 units of solid mesh. The causes were in the bake and the renderer:

- **Fly-through matching:** parts were matched as fly-through by substring, which made solid parts fly-through. Charybdis' `RimRingTrack` road and Hydro Helix's `Cavern_And_CentralColumn` were both caught. Matching is now on whole name tokens (`is_ghost`).
- **Cave shells:** the Caldera cliff basin, the Charybdis sea cave, the Magma lava tube and the Hydro cavern are closed shells around the road.
  - The bake turns every shell triangle to face the road. The renderer draws them one-sided (flag 8), so from outside you see into the cave and never see a wall that the road passes through.
  - Far walls away from the road and its core column are a backdrop drawn first (flag 16).
  - Shell rock near the road is split into triangles of 110 or less and grouped in 170-unit 3D cells for the painter's sort.
- **Draw order:** ships are sorted by their own camera depth. A structure chunk that straddles a ship is split at the ship's depth (`_shipDepth`), so the wall ahead no longer draws over the ship on curves.

### Oceans 3–4: Spire Colonnade and Cryogenic Frost Shelf (Dec 13)

The pieces are listed in race order.

- **Spires:** Spire Slalom #6, Needle Colonnade #16, Subduction Gorge #7 (shared) and Cascade Trench #17.
- **Frost:** Glacial Maze #3, Sea Chasm, Frost Labyrinth #13 and Subduction Gorge #7.

Each fix below was found in measurements or ride snapshots before shipping. Each one is now a bake or sim rule, so later oceans inherit it.

- **`drape`:** socket splines are laid onto the real deck between sockets. Without it, the gorge spline ran inside its tiers, leaving a lane 12 wide with 6 units of headroom. Gaps and jumps keep the spline's own height.
- **Gorge route:** the gorge now races its upper tier through the designer's three launch rings. Its lower-tier tunnels are sealed volumes and can't be flown.
- **Racing line:**
  - The line keeps 48 units of 3D clearance (`clear`, 72 on the dense Needle). The per-row band let the smoothed line clip spire faces ahead and behind.
  - The line also keeps 44 units of headroom vertically. Before, the chasm line ran 29 under a rock arch.
- **`follow_line` (two-pass bake):** pass 2 routes the road along pass 1's open racing line. The Needle's gate-to-gate route had made the ship slalom ±250 sideways in the road frame. The Needle is scaled to k=40 so the line still meets the 600 minimum turn radius.
- **Fly-through parts:**
  - Only hoops are fly-through. The Needle's stone slalom-gate mounts are solid (`solid=('Mount',)`). They had been fly-through because their names end in "Gate".
  - Holographic `*Arrows` signage is fly-through.
- **`fill_below`:** for terrain sheets such as the Sea Chasm, water under the lowest rock of a column counts as ground. Before, the race threaded beneath the canyon bed, which rendered as floating shards over blue water.
- **Decimated parts:** UVs are planar-projected from position. Nearest-vertex UVs smeared into zigzag stripes.
- **Pilot assist and bots:** both now feed-forward the racing line's own sideways and vertical motion. A pull alone trails a moving line by about line speed × drag / pull, roughly 200 units at full speed. Contacts dropped in every ocean, for example Ruins from 1.67 to 0 and Needle from 8 to 1.7. A human ship takes it from the assist only.
- **Camera:**
  - Sideways follow is faster inside structures (rate 10 instead of 3.2).
  - The ride camera's look target keeps 70% of the ship's offset from the line, so the view no longer centres on the spire between them.
  - The `vortexCharge` special is a glow, not a hard gold oval.
- **Gates (`test/road_structures_test.dart`):** contacts per pass stay under 2, curvature radius stays over 600, and lane and headroom are checked at every row.
