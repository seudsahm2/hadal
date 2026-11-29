# ABYSSAL SIGNAL: The Trench Protocol — Master Implementation Plan (v1.0)

> **Architecture Principle:** Offline-first, 120 FPS Impeller-ready Flutter + Flame game. Core descent physics, GLSL atmospheric shaders, dual-viewport split-screen, all 5 sabotage modules, match edge cases, and adaptive WARDEN-AI are built and battle-tested **before** any online multiplayer, IAP, or ad SDKs are wired in.
>
> **Every phase is runnable and verifiable on an emulator or physical device via `flutter run`.**

---

## Feature-First Folder Architecture (`lib/`)

```text
lib/
├── main.dart
├── app/
│   ├── app.dart
│   ├── router.dart
│   └── theme/
│       ├── abyss_colors.dart
│       ├── abyss_typography.dart
│       └── abyss_theme.dart
├── core/
│   ├── constants/
│   │   ├── game_constants.dart
│   │   └── remote_config_defaults.dart
│   ├── audio/
│   │   └── audio_manager.dart
│   ├── haptics/
│   │   └── haptic_manager.dart
│   ├── storage/
│   │   ├── hive_service.dart
│   │   └── secure_storage_service.dart
│   └── utils/
│       └── deterministic_rng.dart
├── features/
│   ├── game/
│   │   ├── domain/
│   │   │   ├── match_config.dart
│   │   │   ├── match_state.dart
│   │   │   ├── pod_hull.dart
│   │   │   └── sabotage_module.dart
│   │   ├── presentation/
│   │   │   ├── game_screen.dart
│   │   │   ├── hud/
│   │   │   │   ├── player_hud_overlay.dart
│   │   │   │   ├── opponent_hud_overlay.dart
│   │   │   │   ├── sabotage_deck_bar.dart
│   │   │   │   └── match_result_overlay.dart
│   │   │   └── controllers/
│   │   │       └── match_controller.dart
│   │   └── flame/
│   │       ├── abyss_game.dart
│   │       ├── trench_world.dart
│   │       ├── components/
│   │       │   ├── bathysphere_pod.dart
│   │       │   ├── basalt_spire.dart
│   │       │   ├── thermal_vent.dart
│   │       │   ├── jelly_swarm.dart
│   │       │   ├── aether_ore_node.dart
│   │       │   ├── emp_depth_charge.dart
│   │       │   ├── fake_echo_hazard.dart
│   │       │   ├── sonar_ping_wave.dart
│   │       │   └── tectonic_fault_line.dart
│   │       ├── pooling/
│   │       │   └── trench_component_pool.dart
│   │       ├── generators/
│   │       │   └── seeded_trench_generator.dart
│   │       └── shaders/
│   │           ├── spotlight_layer.dart
│   │           ├── silt_cloud_overlay.dart
│   │           └── fault_line_renderer.dart
│   ├── ai/
│   │   ├── warden_ai_controller.dart
│   │   └── ai_tier_profile.dart
│   ├── campaign/
│   │   ├── data/
│   │   │   ├── campaign_levels_data.dart
│   │   │   └── blackbox_lore_data.dart
│   │   ├── domain/
│   │   │   ├── campaign_level.dart
│   │   │   └── blackbox_log.dart
│   │   └── presentation/
│   │       ├── campaign_map_screen.dart
│   │       └── blackbox_archive_screen.dart
│   ├── hangar/
│   │   ├── domain/
│   │   │   └── player_loadout.dart
│   │   └── presentation/
│   │       ├── hangar_screen.dart
│   │       └── deck_builder_sheet.dart
│   ├── multiplayer/
│   │   ├── data/
│   │   │   ├── supabase_client_provider.dart
│   │   │   ├── matchmaking_repository.dart
│   │   │   └── realtime_duel_channel.dart
│   │   ├── domain/
│   │   │   ├── duel_packet.dart
│   │   │   └── matchmaking_state.dart
│   │   └── presentation/
│   │       └── ranked_lobby_screen.dart
│   └── monetization/
│       ├── ads/
│       │   ├── consent_manager.dart
│       │   └── ad_service.dart
│       ├── iap/
│       │   └── revenuecat_service.dart
│       └── presentation/
│           ├── store_screen.dart
│           └── transmission_relay_modal.dart
└── shaders/                  # Root-level GLSL shaders declared in pubspec.yaml
    ├── spotlight_cone.frag
    ├── sonar_ripple.frag
    └── silt_cloud.frag
```

---

## Phase Overview

| Phase | Title | Core Deliverable |
|---|---|---|
| 1 | Project Scaffolding & Obsidian/Gold Theme System | Clean architecture, core `pubspec.yaml`, Riverpod root, dark obsidian/gold UI shell |
| 2 | Single-Viewport Vertical Descent & Pod Physics | Continuous descent loop, horizontal thrust (drag + dual-thumb), Dive Brake/Boost |
| 3 | Deterministic Seeded Trench Generation & Object Pooling | `Random(seed)` basalt spires/overhangs + `ComponentPool` at 60–120 FPS |
| 4 | Hull PSI, Aether-Ore Graze Bonus & Hazard Interactions | Hull PSI damage, Graze Bonus (2x Capacitor), Thermal Vents, Bioluminescent Jelly-Swarms |
| 5 | Sonar Ping Mechanic & Risk-Reward Reveal Loop | 3s golden concentric wave revealing hidden ore/rocks + Jelly-Swarm clearing |
| 6 | Custom GLSL Shaders (`.frag`) & Impeller Atmosphere | `spotlight_cone.frag` volumetric cone, `sonar_ripple.frag` distortion, underwater caustics |
| 7 | Dual-Viewport Split-Screen & Living Tectonic Fault Line | Top rival + bottom player `CameraComponent`s, bending seismic divider with shockwaves |
| 8 | Tactical Countermeasures (All 5 Sabotage Modules + Counterplays) | Silt Cloud, Gyro Scramble, Pressure Shear, Phantom Echo, EMP Depth Charge + exact counterplays |
| 9 | Match Resolution Edge Cases & Sudden Death Tie-Breaker | Hull Breach KO, 200ms Simultaneous Breach shared chasm (15s survival), Extraction Beacon |
| 10 | 3-Tier Adaptive WARDEN-AI Opponent | Scout Drone, Enforcer Sub, WARDEN-AI (habitual dodge-lane tracking) |
| 11 | Audio Engine, Haptics & Particle/Rive Polish | `flame_audio` preloaded `AudioPool`s, adaptive synth bass, haptics, Rive pod thrusters/cracks |
| 12 | Local Persistence (`hive_ce`), 30-Level Campaign & Hangar | Blackbox Archive (3 chapters, 30 levels, 15 lore logs), 3 Pod Hulls, 3-Module Deck Builder |
| 13 | Supabase Auth, PostgreSQL Schema, RLS & ELO Matchmaking | Anonymous + Google/Apple Auth, match/profile tables + RLS, Deno Edge Function ±150 ELO + seed |
| 14 | Supabase Realtime Broadcast (15–20 Hz) & Disconnect Handling | Live 1v1 state sync, >4s `SIGNAL INTERFERENCE...` dead-reckoning, 12s+ Technical Extraction Win |
| 15 | Google AdMob (UMP Consent, Rewarded & Interstitial) & RevenueCat IAP | GDPR/ATT UMP, Emergency Hull Patch / 2x Salvage / Decrypt Fast, Ad-Free License / Blueprints / Season Pass |
| 16 | Firebase Crashlytics, Remote Config & Store Release Readiness | Live tuning, crash/frame telemetry, Codemagic CI/CD, signed `.aab`/`.ipa` store checklist |

---

## Detailed Phase Breakdown

### Phase 1: Project Scaffolding, Clean Architecture & Obsidian/Gold Theme System
**Status:** `[x] Completed`

- **Goal & Scope:**
  Establish the clean feature-first directory structure, configure core client dependencies in `pubspec.yaml`, initialize `flutter_riverpod` at the root, and build the dark obsidian/bioluminescent gold diegetic theme and bootable Main Menu shell.
  - **Files to create/modify:**
    - `pubspec.yaml` (add `flame`, `flutter_riverpod`, `hive_ce_flutter`, `vibration`; declare `assets/shaders/`, `assets/audio/`, `assets/rive/`, `assets/images/` folders)
    - `lib/main.dart`
    - `lib/app/app.dart`
    - `lib/app/router.dart`
    - `lib/app/theme/abyss_colors.dart`
    - `lib/app/theme/abyss_typography.dart`
    - `lib/app/theme/abyss_theme.dart`
    - `lib/core/constants/game_constants.dart`
    - `lib/features/game/presentation/game_screen.dart` (placeholder launch target)

- **Technical Details:**
  - `AbyssColors`: Obsidian Trench (`#05080E`), Deep Basalt (`#0D131F`), Bioluminescent Gold (`#F5B841`), Emerald Sonar (`#10B981`), Crimson Breach (`#EF4444`), Plasma White (`#F8FAFC`).
  - `ProviderScope` wraps `AbyssalSignalApp` in `lib/main.dart`.
  - Keep backend/monetization SDKs (`supabase_flutter`, `purchases_flutter`, `google_mobile_ads`, `firebase_*`) out of `main.dart` initialization until Phases 13–15 so the offline build runs cleanly without native config files yet.
  - Lock portrait orientation (`SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp])`) and immersive sticky mode for full-screen trench immersion.

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter pub get && flutter analyze`. Expect zero errors/warnings.
  2. Run `flutter run` on Android emulator / iOS simulator.
  3. Verify app boots in portrait mode with `#05080E` obsidian background, gold-accented "ABYSSAL SIGNAL: The Trench Protocol" title, and a functional "DEPLOY POD (PROTOTYPE)" button that navigates to `GameScreen` and back.

---

### Phase 2: Single-Viewport Vertical Descent & Bathysphere Pod Physics
**Status:** `[x] Completed`

- **Goal & Scope:**
  Build the single-screen vertical descent prototype inside Flame: continuous downward trench scrolling, responsive horizontal thrust controls (both drag-to-steer and dual-thumb thruster buttons), Dive Brake (slow descent for tight maneuvering/counterplay), and Dive Boost (burn speed).
  - **Files to create/modify:**
    - `lib/features/game/flame/abyss_game.dart`
    - `lib/features/game/flame/trench_world.dart`
    - `lib/features/game/flame/components/bathysphere_pod.dart`
    - `lib/features/game/domain/pod_hull.dart`
    - `lib/features/game/presentation/game_screen.dart`
    - `lib/features/game/presentation/hud/player_hud_overlay.dart`

- **Technical Details:**
  - `AbyssGame extends FlameGame with HasCollisionDetection`: uses a single `CameraComponent` following the player's `BathyspherePod` on the Y-axis (`camera.follow(pod, verticalOnly: true)`).
  - `BathyspherePod extends PositionComponent`:
    - Continuous vertical velocity (`baseDescentSpeed = 260 px/s`), modified by **Dive Brake** (`0.55x` speed) and **Dive Boost** (`1.55x` speed).
    - Smooth horizontal inertia (`vx` acceleration, water drag damping, max lateral speed, and visual banking/tilt angle `angle = clamp(vx * 0.0012, -0.35, 0.35)`).
    - Clamped within trench shaft walls (`leftWallX` to `rightWallX`) with subtle wall-scrape bounce.
  - Support two input modes simultaneously: horizontal drag anywhere on the playfield + optional left/right thumb pads & Dive Brake/Boost buttons in `PlayerHudOverlay`.

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter run` and tap "DEPLOY POD (PROTOTYPE)".
  2. Verify depth meter increments continuously as depth wall markers scroll upward at smooth 60–120 FPS.
  3. Swipe left/right across the screen -> pod accelerates laterally with fluid water drag and tilts/banks into the turn.
  4. Hold **Dive Brake** -> descent slows noticeably and pod nose levels; release -> resumes normal fall speed.
  5. Hold **Dive Boost** -> descent accelerates with subtle camera lead offset.

---

### Phase 3: Deterministic Seeded Trench Generation & Object Pooling
**Status:** `[x] Completed`

- **Goal & Scope:**
  Implement deterministic obstacle spawning using `Random(seed)` so any two clients (or AI + player) given the same `mapSeed` experience the exact same trench layout, backed by Flame `ComponentPool` to prevent GC frame spikes.
  - **Files to create/modify:**
    - `lib/core/utils/deterministic_rng.dart`
    - `lib/features/game/flame/generators/seeded_trench_generator.dart`
    - `lib/features/game/flame/pooling/trench_component_pool.dart`
    - `lib/features/game/flame/components/basalt_spire.dart`
    - `lib/features/game/flame/trench_world.dart`

- **Technical Details:**
  - `DeterministicRng` wraps `dart:math` `Random(seed)` and generates chunked trench segments (e.g., every `400px` of depth) ahead of the camera's bottom edge.
  - `BasaltSpire`: jagged rock formations and wall overhangs with `PolygonHitbox` matching their visible silhouette.
  - **Path-guarantee invariant:** Every generated chunk reserves a minimum navigable channel width (`>= 2.2 * podWidth`) so no impossible wall-to-wall blockades ever spawn.
  - `TrenchComponentPool`: pre-allocates `BasaltSpire` instances and recycles any obstacle that scrolls `> 200px` above the camera's top edge.

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter run` with a fixed debug seed (e.g. `seed = 208901`).
  2. Note the exact sequence of left/right basalt spires and overhangs in the first 30 seconds; restart the run with the same seed and verify the **exact same** layout appears.
  3. Change seed -> verify a different layout generates.
  4. Enable Flutter DevTools Performance Overlay in debug mode -> descend for 60 seconds and confirm no GC frame-drop spikes occur as rocks recycle off-screen.

---

### Phase 4: Hull PSI, Aether-Ore Graze Bonus, Thermal Vents & Jelly-Swarms
**Status:** `[x] Completed`

- **Goal & Scope:**
  Implement the complete core survival & resource economy loop: Hull Integrity (PSI), Reactor Capacitor energy (0–3 bars), Aether-Ore Nodes with the **Graze Bonus**, Thermal Vents, and Bioluminescent Jelly-Swarms.
  - **Files to create/modify:**
    - `lib/features/game/domain/match_state.dart`
    - `lib/features/game/presentation/controllers/match_controller.dart`
    - `lib/features/game/flame/components/aether_ore_node.dart`
    - `lib/features/game/flame/components/thermal_vent.dart`
    - `lib/features/game/flame/components/jelly_swarm.dart`
    - `lib/features/game/flame/generators/seeded_trench_generator.dart`
    - `lib/features/game/presentation/hud/player_hud_overlay.dart`

- **Technical Details:**
  - **Hull PSI (0–100%):**
    - Hitting a `BasaltSpire` deals collision damage (e.g., `-22 PSI`) with brief invulnerability frames (`0.4s`) and knockback away from the rock.
  - **Aether-Ore Nodes & Graze Bonus:**
    - Each `AetherOreNode` has an inner core hitbox (`+12%` Capacitor) and an outer `15px` **Graze Ring** (`CircleHitbox` sensor). Skimming through the outer ring without hitting the core awards **2x Capacitor fill (`+24%`)** and triggers a golden spark burst + `"GRAZE x2"` floating indicator.
  - **Thermal Vents:**
    - Wall-mounted vents cycle between `dormant -> telegraph (1.2s amber glow) -> active geyser (1.5s)`. Touching the sideways steam jet spikes hull temperature and drains PSI (`-15 PSI/sec` while inside).
  - **Bioluminescent Jelly-Swarms:**
    - Floating clusters that apply a `45%` lateral & vertical thruster slow for `2.0s` on contact.

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter run`.
  2. Collide with a `BasaltSpire` -> Hull PSI bar drops by ~22%, pod flashes briefly, and bounces clear.
  3. Skim within `15px` of an `AetherOreNode` -> golden particle burst + `"GRAZE x2"` feedback triggers and Reactor Capacitor fills twice as fast as a direct hit.
  4. Touch an active `ThermalVent` jet -> Hull PSI drains continuously while in the stream; wait for telegraph cycle and pass safely when dormant.
  5. Touch a `JellySwarm` -> pod movement noticeably slows for 2s.

---

### Phase 5: Sonar Ping Mechanic & Risk-Reward Reveal Loop
**Status:** `[x] Completed`

- **Goal & Scope:**
  Implement pitch-black trench darkness outside the pod's forward spotlight, plus the active **Sonar Ping** button that emits a golden concentric wave revealing hidden ore veins and upcoming rock formations for 3 seconds—and clearing Jelly-Swarms in its radius.
  - **Files to create/modify:**
    - `lib/features/game/flame/components/sonar_ping_wave.dart`
    - `lib/features/game/flame/components/jelly_swarm.dart` (add `clearBySonar()` reaction)
    - `lib/features/game/flame/components/aether_ore_node.dart` (sonar-revealed shimmer)
    - `lib/features/game/presentation/hud/player_hud_overlay.dart` (Sonar Ping trigger + cooldown ring)
    - `lib/features/game/presentation/controllers/match_controller.dart`

- **Technical Details:**
  - `SonarPingWave` expands radially from the pod's position (`radius` `0 -> 520px` over `0.8s`), tagging obstacles and ore nodes with a `3.0s` revealed outline/alpha boost.
  - Any `JellySwarm` intersected by `SonarPingWave` disperses into harmless bioluminescent motes.
  - Cooldown (`4.5s`) tracked in `MatchController` and displayed as a radial fill on the diegetic PING button.
  - Emit a `SonarPingEvent` flag into match state (used in Phase 7/8/14 to cross the center fault line and reveal your Reactor charge & X-position to the opponent).

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter run`.
  2. Observe that rocks/ore outside the forward cone are shrouded in deep darkness.
  3. Tap **PING** -> golden concentric ring expands outward; hidden ore veins and upcoming spires illuminate for 3 seconds, then fade back into darkness.
  4. Fire **PING** near a `JellySwarm` -> swarm immediately disperses without slowing the pod.
  5. Verify PING enters cooldown and cannot be spammed until the radial timer completes.

---

### Phase 6: Custom GLSL Shaders (`.frag`) & Impeller Atmosphere
**Status:** `[x] Completed`

- **Goal & Scope:**
  Replace placeholder Canvas darkness/overlays with precompiled GLSL fragment shaders running under Flutter Impeller: volumetric forward spotlight cone with caustic shimmer, sonar ripple distortion, and silt sediment shader prep.
  - **Files to create/modify:**
    - `shaders/spotlight_cone.frag`
    - `shaders/sonar_ripple.frag`
    - `shaders/silt_cloud.frag`
    - `pubspec.yaml` (register `shaders:` entries)
    - `lib/features/game/flame/shaders/spotlight_layer.dart`
    - `lib/features/game/flame/abyss_game.dart`

- **Technical Details:**
  - Load `FragmentProgram.fromAsset('shaders/spotlight_cone.frag')` once during `AbyssGame.onLoad()`.
  - Pass uniforms: `uResolution` (vec2), `uPodPos` (vec2), `uPodAngle` (float), `uConeWidth` (float, varies by Pod Hull e.g. Specter Mk-IV), `uTime` (float), `uSonarOrigin` (vec2), `uSonarRadius` (float), `uSonarAlpha` (float).
  - `spotlight_cone.frag` renders pitch-black obsidian water (`alpha ~0.94`) outside the cone, soft volumetric falloff inside the cone, subtle animated underwater caustics, and temporary visibility windows where `uSonarRadius` has swept.
  - `sonar_ripple.frag` adds subtle refractive ring distortion on the expanding wave front.

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter run` on a physical device or Impeller-enabled emulator.
  2. Verify the forward spotlight cone tracks the pod's position and bank angle smoothly at 60–120 FPS with zero shader compilation stutter on first Ping.
  3. Trigger Sonar Ping -> verify the refractive ripple and golden illumination cut cleanly through the dark water shader.

---

### Phase 7: Dual-Viewport Split-Screen & Living Tectonic Fault Line
**Status:** `[x] Completed`

- **Goal & Scope:**
  Transition from single-viewport to horizontal split-screen: Top Half (`Opponent / AI` viewport) and Bottom Half (`Your Pod` viewport), separated by the living **Tectonic Fault Line** that physically bends toward the target's half when sabotage or cross-trench Sonar Pings occur.
  - **Files to create/modify:**
    - `lib/features/game/flame/hadal_game.dart` (dual `World`s or dual shaft offsets + dual `CameraComponent`s)
    - `lib/features/game/flame/components/tectonic_fault_line.dart`
    - `lib/features/game/flame/shaders/fault_line_renderer.dart`
    - `lib/features/game/presentation/hud/opponent_hud_overlay.dart`
    - `lib/features/game/presentation/game_screen.dart`

- **Technical Details:**
  - Top `CameraComponent` viewport: `44%` height (`Rect.fromLTWH(0, 0, size.x, size.y * 0.44)`) following Opponent Pod with `#38BDF8` 8% cyan-slate scanline filter.
  - Middle `4%` divider: `TectonicFaultLine` (`fault_line.frag` molten-gold `#F5B041` seam).
  - Bottom `CameraComponent` viewport: `52%` height (`Rect.fromLTWH(0, size.y * 0.48, size.x, size.y * 0.52)`) following Player Pod.
  - Both shafts share the exact same `mapSeed` so obstacle layouts match symmetrically.
  - `TectonicFaultLine`: rendered across the middle seam (`y = size.y * 0.5`). Maintains a spring-damped displacement curve (`List<double>` control points). Triggering a shockwave bends the seam toward the target's half (`+amplitude` up into top half or `-amplitude` down into bottom half) and oscillates back to rest.
  - **Sonar Ping Cross-Fault Reveal:** Firing Sonar Ping on either side sends a visible pulse across the fault line, displaying a `3.0s` diegetic readout of the pinger's Reactor Capacitor bars and X-lane on the rival's HUD.

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter run`.
  2. Verify the screen is cleanly split horizontally: Top half shows a rival pod descending an identical seeded shaft; Bottom half shows your pod with full controls.
  3. Trigger a test shockwave -> the center Tectonic Fault Line visibly flexes and ripples toward the targeted half before snapping back.
  4. Fire **PING** in the bottom half -> confirm the golden wave crosses the center divider and temporarily reveals your Reactor charge & position indicator on the top HUD.

---

### Phase 8: Tactical Countermeasures (All 5 Sabotage Modules + Exact Counterplays)
**Status:** `[x] Completed`

- **Goal & Scope:**
  Implement the 3-slot Sabotage Deck HUD and all **5 Tactical Countermeasure** modules with their exact Reactor costs, opponent-screen effects, and counterplay mechanics.
  - **Files to create/modify:**
    - `lib/features/game/domain/sabotage_module.dart`
    - `lib/features/game/presentation/hud/sabotage_deck_bar.dart`
    - `lib/features/game/flame/shaders/silt_cloud_overlay.dart`
    - `lib/features/game/flame/components/emp_depth_charge.dart`
    - `lib/features/game/flame/components/fake_echo_hazard.dart`
    - `lib/features/game/flame/components/bathysphere_pod.dart` (Gyro Scramble & Dive Brake counterplay)
    - `lib/features/game/flame/trench_world.dart` (Pressure Shear shaft shrink)

- **Technical Details:**
  - Swipe-up gesture (or tap when charged) on a module card in `SabotageDeckBar` deducts `1`, `2`, or `3` Reactor Capacitor bars and bends the Tectonic Fault Line toward the target:
    1. **Silt Cloud (1 Bar):** Renders `silt_cloud.frag` swirling mudslide covering 65% of target's viewport for `4.0s`. *Counterplay:* Firing a Sonar Ping clears/cuts through the silt for `2.0s`.
    2. **Gyro Scramble (1 Bar):** Reverses target's left/right thruster polarity and adds rotational drift for `3.5s`. *Counterplay:* Releasing thrusters triggers rapid auto-stabilization (`2.5x` faster decay of scramble timer/drift).
    3. **Pressure Shear (2 Bars):** Crushes the fault line/walls inward, shrinking target's shaft width by `30%` for `5.0s`. *Counterplay:* Diving straight down the center channel avoids wall scrapes.
    4. **Phantom Echo (2 Bars):** Spawns 3 `FakeEchoHazard` rock spires + fake thermal warnings on target's sonar display. *Counterplay:* Real `BasaltSpire`s cast faint directional shadows from the spotlight cone; `FakeEchoHazard`s do not cast shadows.
    5. **EMP Depth Charge (3 Bars):** Drops a delayed magnetic mine `240px` ahead of target (`1.8s` fuse) that detonates (`85px` blast radius), dealing `-22 PSI` and disabling thrusters for `1.5s`. *Counterplay:* Holding **Dive Brake** (`0.62x` speed) right before detonation lets the blast pass harmlessly below the pod.

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter run` with a debug "Self-Test / Mirror Sabotage" toggle or targetable AI dummy.
  2. Charge 1 bar -> fire **Silt Cloud**: verify 65% sediment obscures view for 4s; fire **Sonar Ping** -> silt clears for 2s.
  3. Charge 1 bar -> fire **Gyro Scramble**: verify left/right inputs invert for 3.5s; release inputs -> pod stabilizes rapidly.
  4. Charge 2 bars -> fire **Pressure Shear**: verify shaft walls crush inward 30% for 5s while center channel remains safe.
  5. Charge 2 bars -> fire **Phantom Echo**: verify 3 fake spires appear on sonar without spotlight shadows, while real rocks cast faint shadows.
  6. Charge 3 bars -> fire **EMP Depth Charge**: verify thruster lockout (1.5s) on hit, and verify holding **Dive Brake** before detonation lets the blast pass harmlessly below.

---

### Phase 9: Match Resolution Edge Cases & Sudden Death Tie-Breaker
**Status:** `[x] Completed`

- **Goal & Scope:**
  Implement all deterministic match-ending rules and edge cases: Standard Hull Breach KO, **Simultaneous Breach 200ms Sudden Death** (shared narrow chasm), and Timed **Extraction Beacon** finish.
  - **Files to create/modify:**
    - `lib/features/game/presentation/controllers/match_controller.dart`
    - `lib/features/game/domain/match_state.dart`
    - `lib/features/game/flame/hadal_game.dart` (shared-chasm camera collapse mode)
    - `lib/features/game/presentation/hud/match_result_overlay.dart`

- **Technical Details:**
  - **Case A — Hull Breach (Standard KO):** When one pod hits `0%` PSI, enter a `200ms` pending-resolution buffer before declaring victory/defeat. On KO, trigger emergency ballast blowout particles, screen crack overlay, and `MatchResultOverlay`.
  - **Case B — Simultaneous Breach (Sudden Death Tie-Breaker):** If the second pod also hits `0%` PSI within that `200ms` window:
    - Cancel KO; both pods enter **Emergency Reserve (`1 HP`)**.
    - Tectonic Fault Line collapses; both viewports merge into a **single shared narrow chasm** (`Single CameraComponent`) where both pods are visible together.
    - Start a `15.0s` Sudden Death survival timer—first pod to survive 15s (or last pod standing) wins.
  - **Case C — Extraction Beacon Finish:** In timed depths (e.g., `90s` sprint), if both pods reach the depth floor alive, winner is determined by `(remainingHullPsi + extractedOreScore)`.

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter run`.
  2. Crash player pod into rocks to `0%` PSI -> verify ballast blowout, crack visual, and Defeat screen.
  3. Trigger debug "Force Simultaneous Breach (within 200ms)" -> verify both pods drop to 1 HP, fault line collapses into a single shared narrow chasm, and a 15-second survival countdown begins.
  4. Run a timed 90s sprint (or fast-forward debug timer) -> verify Extraction Beacon finish compares Hull PSI + Extracted Ore to declare the winner.

---

### Phase 10: 3-Tier Adaptive WARDEN-AI Opponent
**Status:** `[x] Completed`

- **Goal & Scope:**
  Build the autonomous AI pilot controlling the top-half rival pod across 3 distinct difficulty tiers, complete with obstacle avoidance, ore grazing, and tactical sabotage usage.
  - **Files to create/modify:**
    - `lib/features/ai/ai_tier_profile.dart`
    - `lib/features/ai/warden_ai_controller.dart`
    - `lib/features/game/flame/hadal_game.dart` (wire `WardenAiController` to opponent pod)

- **Technical Details:**
  - AI reads upcoming hazards within a lookahead window (`180px / 290px / 410px` depending on tier) and computes safe steering targets.
  - **Tier 1 — Scout Drone (`420ms` reaction, `10%` graze):** Fires 1-Bar modules immediately when charged; never combos.
  - **Tier 2 — Enforcer Sub (`210ms` reaction, `45%` graze):** Saves **3 Bars** to combo `Silt Cloud + Pressure Shear`.
  - **Tier 3 — WARDEN-AI (`85ms` reaction, `80%` graze):** Tracks a rolling histogram of the player's horizontal X-position (`left / center / right`) and drops **EMP Depth Charges** into the player's habitual dodge lane when Sonar is on cooldown.

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter run` and select Tier 1 (Scout Drone) -> verify AI avoids basic rocks, telegraphs attacks 1.5s early, and is beatable.
  2. Select Tier 2 (Enforcer Sub) -> verify AI saves energy and fires Silt Cloud + Pressure Shear in a 2-step combo.
  3. Select Tier 3 (WARDEN-AI) -> hug the right lane repeatedly; verify WARDEN-AI drops EMP Depth Charges directly into the right lane and uses counterplays when sabotaged.

---

### Phase 11: Audio Engine, Haptics & Particle/Rive Polish
**Status:** `[x] Completed`

- **Goal & Scope:**
  Bring the game feel ("juice") to console-grade quality: preloaded low-latency `AudioPool` SFX, adaptive abyssal synth bass that intensifies with depth/pressure, distinct tactile haptics, and Rive/Flame particle polish.
  - **Files to create/modify:**
    - `pubspec.yaml` (ensure `flame_audio`, `rive`, `vibration` are active)
    - `lib/core/audio/audio_manager.dart`
    - `lib/core/haptics/haptic_manager.dart`
    - `lib/features/game/flame/components/bathysphere_pod.dart` (thruster trails, hull sparks, Rive state machine hook)
    - `assets/audio/` (sonar ping, metallic groan, EMP blast, ore graze chime, ambient bass loop)
    - `assets/rive/` (pod thruster/hull crack `.riv` or fallback procedural vector state machine)

- **Technical Details:**
  - `AudioManager`: preloads `AudioPool`s in RAM (`sonar_ping.wav`, `ore_graze.wav`, `hull_scrape.wav`, `fault_groan.wav`, `emp_blast.wav`) for zero-latency playback; loops ambient sub-bass track with volume/filter modulation as depth increases or Sudden Death triggers.
  - `HapticManager`: `HapticFeedback.lightImpact()` on Aether-Ore graze, `mediumImpact()` on Sonar Ping, `heavyImpact()` / custom `Vibration.vibrate` pattern on Pressure Shear or Hull Breach.
  - Add mute/volume toggles in settings persisted locally.

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter run` on a physical device (or emulator with audio enabled).
  2. Verify ambient abyssal synth bass loops seamlessly without gap/click.
  3. Graze Aether-Ore, fire Sonar Ping, hit a rock, and trigger a Fault Line bend -> confirm zero-delay SFX and distinct haptic pulses on each event.
  4. Verify thruster plume particles and metallic collision sparks emit smoothly without frame drops.

---

### Phase 12: Local Persistence (`hive_ce`), 30-Level Campaign & Hangar Deck Builder
**Status:** `[x] Completed`

- **Goal & Scope:**
  Implement offline progression with `hive_ce_flutter`: the **30-level Campaign ("Blackbox Archive")** across 3 chapters, **15 decryptable Blackbox Lore Logs**, and the **Hangar** with 3 Pod Hulls, 4 Sonar/Thruster Aesthetics, and the 3-Module Loadout Deck Builder.
  - **Files to create/modify:**
    - `lib/core/storage/hive_service.dart`
    - `lib/features/campaign/domain/campaign_level.dart`
    - `lib/features/campaign/domain/blackbox_log.dart`
    - `lib/features/campaign/data/campaign_levels_data.dart` (30 handcrafted/seeded levels across *The Twilight Shelf*, *The Basalt Maze*, *Signal Zero Perimeter*)
    - `lib/features/campaign/data/blackbox_lore_data.dart` (15 lore logs)
    - `lib/features/campaign/presentation/campaign_map_screen.dart`
    - `lib/features/campaign/presentation/blackbox_archive_screen.dart`
    - `lib/features/hangar/domain/player_loadout.dart`
    - `lib/features/hangar/presentation/hangar_screen.dart`
    - `lib/features/hangar/presentation/deck_builder_sheet.dart`

- **Technical Details:**
  - Persist in `hive_ce`: unlocked campaign level index, per-level star/extraction rating, Aether-Shards balance, unlocked Blackbox logs, equipped Pod Hull (`Vespera Dart`, `Aegis Bastion`, `Specter Mk-IV`), equipped Sonar/Thruster Aesthetic (`Gold/Obsidian`, `Emerald Biolume`, `Crimson Abyssal`, `Plasma White`), and active 3-Module Sabotage Deck.
  - Pod Hull stat modifiers wired directly into `BathyspherePod` & `spotlight_cone.frag`:
    - `Vespera Dart`: `+18%` lateral thrust agility.
    - `Aegis Bastion`: `+25` max Hull PSI, slightly heavier turn inertia.
    - `Specter Mk-IV`: `+28%` wider spotlight cone angle.

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter run`.
  2. Open **Hangar**: equip `Specter Mk-IV`, select `Emerald Biolume` aesthetic, and equip a 3-module deck (`Silt Cloud`, `Pressure Shear`, `EMP Depth Charge`).
  3. Launch Campaign Level 1 (*The Twilight Shelf*) -> verify wider spotlight cone, emerald sonar rings, and chosen 3-module deck are active in-game.
  4. Complete Level 1 -> verify Level 2 unlocks, Aether-Shards increment, and Blackbox Log #1 decrypts in the **Blackbox Archive** screen.
  5. Force-close and relaunch the app -> verify all progress, shards, logs, and loadout persist from `hive_ce`.

---

### Phase 13: Supabase Auth, PostgreSQL Schema, RLS & ELO Matchmaking
**Status:** `[x] Completed`

- **Goal & Scope:**
  Integrate `supabase_flutter` for player accounts (instant Anonymous Guest login + Apple/Google Sign-In account linking), PostgreSQL profile/match tables with Row-Level Security, and a Deno Edge Function that pairs players within `±150 ELO` and generates the authoritative `mapSeed`.
  - **Files to create/modify:**
    - `pubspec.yaml` (add `supabase_flutter`, `flutter_secure_storage`)
    - `lib/features/multiplayer/data/supabase_client_provider.dart`
    - `lib/features/multiplayer/data/matchmaking_repository.dart`
    - `lib/features/multiplayer/domain/matchmaking_state.dart`
    - `lib/features/multiplayer/presentation/ranked_lobby_screen.dart`
    - `supabase/migrations/001_initial_schema.sql` (`profiles`, `matchmaking_queue`, `matches`, RLS policies)
    - `supabase/functions/matchmake-elo/index.ts` (Deno Edge Function: ±150 ELO pairing, server-generated `mapSeed`, post-match shard validation)

- **Technical Details:**
  - Anonymous auth runs automatically on first online tap so players enter ranked queues in <2 seconds, with an optional "Link Google/Apple Account" button in settings.
  - `matchmake-elo` Edge Function returns `{ matchId, channelId, mapSeed, opponentProfile, isHost }` so neither client can spoof obstacle layouts.

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Deploy Supabase migration and `matchmake-elo` Edge Function (or run against Supabase local/staging project).
  2. Run `flutter run` on two emulators/devices.
  3. Tap **TRENCH DUEL (1v1 RANKED)** on both -> verify both sign in anonymously, enter the queue, and pair together with the **exact same** `matchId` and `mapSeed`.
  4. Verify RLS blocks direct client writes to other players' ELO or shard balances.

---

### Phase 14: Supabase Realtime Broadcast (15–20 Hz) & Disconnect Handling
**Status:** `[x] Completed`

- **Goal & Scope:**
  Wire live 1v1 multiplayer state synchronization over Supabase Realtime Broadcast + Presence channels at 15–20 Hz, including sabotage transmission, Sonar Ping cross-fault reveals, local dead-reckoning on packet loss, and Technical Extraction Wins.
  - **Files to create/modify:**
    - `lib/features/multiplayer/domain/duel_packet.dart`
    - `lib/features/multiplayer/data/realtime_duel_channel.dart`
    - `lib/features/game/flame/hadal_game.dart` (remote pod interpolation + dead-reckoning)
    - `lib/features/game/presentation/controllers/match_controller.dart` (disconnect timers & Edge Function result submission)
    - `lib/features/game/presentation/hud/opponent_hud_overlay.dart` (`SIGNAL INTERFERENCE...` overlay)

- **Technical Details:**
  - Broadcast packet (`50–66ms` interval = 15–20 Hz): `{ x, vx, y, hullPsi, capacitorBars, isDiving, activeSabotageEvent, sonarPingActive }`.
  - Smoothly interpolate remote pod `(x, y)` on the top viewport; apply local velocity dead-reckoning if a packet is delayed.
  - **Case D — Disconnect / Lag Handling:**
    - If no packet arrives from opponent for `> 4.0s`, display `"SIGNAL INTERFERENCE..."` diegetic warning on top half while dead-reckoning continues.
    - If disconnected for `12.0s+` (or Presence `leave` event persists), award **Technical Extraction Win** to the connected player (server-validated with anti-abuse rate limits).

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter run` on two devices/emulators and matchmake into a live 1v1 Trench Duel.
  2. Steer your pod -> verify opponent sees your movement smoothly on their top viewport at 15–20 Hz.
  3. Fire a sabotage module (e.g. Silt Cloud or EMP Depth Charge) -> verify it bends the fault line and triggers on the opponent's bottom viewport.
  4. Toggle Airplane Mode on Device B -> verify Device A displays `"SIGNAL INTERFERENCE..."` after 4 seconds and awards a Technical Extraction Win at 12 seconds.

---

### Phase 15: Google AdMob (UMP Consent, Rewarded & Interstitial) & RevenueCat IAP
**Status:** `[x] Completed`

- **Goal & Scope:**
  Integrate store-compliant monetization using `google_mobile_ads` (with Google UMP GDPR/ATT consent) and `purchases_flutter` (RevenueCat), framed diegetically inside the Trench Protocol UI.
  - **Files to create/modify:**
    - `pubspec.yaml` (add `google_mobile_ads`, `purchases_flutter`)
    - `lib/features/monetization/ads/consent_manager.dart`
    - `lib/features/monetization/ads/ad_service.dart`
    - `lib/features/monetization/iap/revenuecat_service.dart`
    - `lib/features/monetization/presentation/transmission_relay_modal.dart`
    - `lib/features/monetization/presentation/store_screen.dart`

- **Technical Details:**
  - **Google UMP:** Request consent info on app launch before initializing Mobile Ads SDK.
  - **Rewarded Ads (Test IDs in debug):**
    1. *Emergency Hull Patch:* Once per Campaign run after a crash, watch ad to restore `40%` Hull PSI and continue.
    2. *Decrypt Blackbox Fast:* Instantly unlock a 4-hour lore/reward crate.
    3. *2x Salvage Extraction:* Double earned Aether-Shards post-match.
  - **Interstitial Ads:** Shown only after completing a Campaign stage or every 3rd Online Duel, framed as a `"TRANSMISSION RELAY SYNC"` modal—automatically bypassed if player owns **Ad-Free Relay License**.
  - **RevenueCat Products:**
    - `hadal_no_ads_license` ($3.99 non-consumable -> removes interstitials + unlocks **Obsidian Gold Hull**).
    - `hadal_tactical_pack` ($2.99 -> unlocks all 5 launch sabotage modules + 2 extra preset deck slots).
    - `hadal_season_pass` ($4.99 -> 30-day pass with 30-tier reward track).

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter run` with AdMob Test IDs and RevenueCat sandbox API keys.
  2. Verify UMP consent dialog appears on fresh install (debug EEA geography) before ads load.
  3. Crash in Campaign -> tap **Emergency Hull Patch** -> watch test rewarded ad -> verify pod resumes with 40% Hull PSI.
  4. Complete 3 Online Duels -> verify `"TRANSMISSION RELAY SYNC"` interstitial triggers on the 3rd match.
  5. Purchase test `ad_free_relay_license` in sandbox -> verify **Obsidian Gold Hull** unlocks in Hangar and interstitials never appear again.

---

### Phase 16: Firebase Crashlytics, Remote Config & Store Release Readiness
**Status:** `[x] Completed`

- **Goal & Scope:**
  Wire production observability (`firebase_core`, `firebase_crashlytics`, `firebase_remote_config`, analytics), implement live-tunable Remote Config parameters, and finalize Play Store / App Store build & CI/CD readiness.
  - **Files to create/modify:**
    - `pubspec.yaml` (add `firebase_core`, `firebase_crashlytics`, `firebase_remote_config`)
    - `lib/core/constants/remote_config_defaults.dart`
    - `lib/main.dart` (global `FlutterError.onError` & `PlatformDispatcher.instance.onError` -> Crashlytics)
    - `codemagic.yaml` (CI/CD pipeline for signed `.aab` and `.ipa` builds)
    - `docs/RELEASE_CHECKLIST.md` (Play Console, App Store Connect, privacy manifests, icon/splash verification)

- **Technical Details:**
  - **Firebase Remote Config:** Live-tune `silt_cloud_duration`, `emp_disable_duration`, `warden_ai_reaction_ms`, and `interstitial_duel_cadence` without an app update, falling back cleanly to `remote_config_defaults.dart` when offline.
  - Run `flutter build appbundle --release` (and iOS archive via Codemagic) with Impeller enabled and obfuscation/split-debug-info configured for Crashlytics symbolication.

- **Step-by-Step Verification Checklist (How I Will Test It):**
  1. Run `flutter run --release` (or profile mode) on a physical device.
  2. Trigger a test non-fatal/fatal Crashlytics report and verify it appears in Firebase Console.
  3. Update `interstitial_duel_cadence` in Firebase Remote Config Console -> relaunch app and verify the updated value is fetched and applied.
  4. Run `flutter test && flutter analyze && flutter build appbundle --release` -> confirm zero errors and clean signed bundle output.
