# HADAL v3 — "THE LIVING TRENCH" · Master Design & Architecture Spec

> **Status:** Authoritative Source of Truth for HADAL v3. Supersedes `HADAL_V2_DESIGN.md`, `GAME_STORY_AND_MECHANICS.md`, `VISUAL_DESIGN_BIBLE.md`, `IMPLEMENTATION_PLAN_V1.md`, and `HADAL Creative, Numerical Balance & Data Contracts.md`. Legacy v1/v2 docs should be moved to `docs/archive/`.
>
> **One-Line Pitch:** *A 60-second, 3D underwater combat-racing thriller through 8 living abyssal oceans, where 8 salvage-built submersibles weaponize hydro-abilities, dodge colossal leviathan guardians, and race real pilot Echoes to touch the Lantern—and experience the mystery of Meridian purely through gameplay.*

---

## 0. Architectural Shift: v2 → v3

| v2 Legacy Baseline | v3 Production Standard (Locked to New Assets) |
|---|---|
| 6 PNG/tinted ships & 4 pilot specials | **8 Tiered 3D `.glb` Submersibles (`ROV-7` → `Ω-X1`)**, each with a dedicated hull animation rig, weapon sockets, and signature active ability |
| 8 legacy weapons (`Cavitation Torpedo`, `Cryo Wake Cutter`, etc.) | **8 Dedicated `.glb` Track Power-Ups** (`Apex Trident` → `Pulse-Net Hook`) paired 1-to-1 with 17 studio `.ogg` Launch/Impact/Loop SFX |
| One static 5-piece Ocean Circuit loop | **8 Modular Ocean Biomes** assembled from **20 `.glb` Natural Structures** (Season 1) + **10 Batch-3 Structures (#21–#30)** ready for Season 2 |
| Background billboard fauna | **8 Active 3D `.glb` Ocean Hazard Creatures** mounted directly onto structure perch sockets with telegraphed strikes, weak points, and 3D spatial audio |
| `flame_audio` basic sound pools | **`flutter_soloud` 6-Bus Audio Engine** driving **93 lossless-mastered `.ogg` files** via 7 JSON routing manifests (dynamic RPM pitch, combo semitone escalation, 3D rolloff, 650 Hz underwater LPF) |
| Text-only story chapters & menu archive | **Playable `StoryDirector` Engine**: zero mandatory text walls—story unfolds live on-track via `.glb` socket triggers, live Echo chases, dynamic collapse animations, boss gauntlets, and optional 2-second diegetic radio blips |

---

## 1. Playable Narrative Universe — "The Living Trench"

### 1.1 The Core Premise (Unchanged Canon, Upgraded Scale)
**2091.** Forty thousand people lived on **Meridian**, a floating city anchored over the Mariana Trench. At **03:17 on March 9**, Meridian was pulled straight down in eleven seconds—anchor cables cut **from below**. Forty days later, every radio on the survivor raft-city (**the Wake**) began picking up **the Signal**: ordinary voices from Meridian riding a 19 Hz abyssal carrier wave.

When Meridian fell, it tore open **8 Distinct Abyssal Strata** awakened by **the Lantern** burning at 11,000 meters. The first pilot to touch the Lantern during a Shift receives a **Return**—salvage at first, then living people pulled back from the moment of the Pull. **Commodore Adaira Soll** and the **Tidewardens** turned the descent into a sanctioned combat-racing league, secretly feeding pilot telemetry to the Lantern.

**The Core Secret:** The Echoes racing beside you aren't passive recordings—the Lantern is *learning* how humans fly, fight, and survive. The Lantern is an anglerfish lure on a planetary scale.

### 1.2 Pilots (Narrative Voices & Faction Anchors)
Pilots drive diegetic radio blips, hangar identity, and passive perks, while **Submersibles (Tiers 1–8)** own active combat abilities and hull upgrades:

| Pilot | Role & Passive Perk | Playable On-Track Presence |
|---|---|---|
| **Nami Kade** *(Starter)* | Youngest Wake Runner. **Undertow:** Drafting & slipstream ribbons charge Boost +25% faster. | Chases her brother **Joren's** gold Echo across Sector 1 and leads the final Lantern breach in Sector 8. |
| **Ozias Brandt** *(Sector 2)* | Ex-Tidewarden cable chief. **Breakwater:** +20% ram mass; hull scrape speed loss reduced by 30%. | Cuts through Tidewarden volcanic blockades hunting his daughter Ida's Return Pod. |
| **Dr. Ilse Varga** *(Sector 4)* | Signal acoustician. **Resonance:** Reveals hidden weak points & blind-fork safe routes 1.5s earlier; resists `Sonar Disruptor` HUD static by 40%. | Exposes rogue Echoes in the Frost-Shelf Labyrinth and decodes the Lantern's 19 Hz pulse. |
| **Wick** *(Sector 6)* | A Return who dove back down. **Afterglow:** Boost gates & `Slipwarp Surge` duration +20%. | Guides you through the pitch-black Midnight Void via golden wake trails when Soll cuts your radar. |

### 1.3 Zero-Text-Wall Story Integration (`StoryDirector`)
Story is never gated behind mandatory text popups. Every narrative beat is experienced through **four live gameplay mechanisms**:
1. **Spatial Socket Triggers:** Crossing named `.glb` sockets (`Socket_BlindFork_Decision`, `Socket_TitanSkull_MouthPerch`, `Socket_ZeroVis_DarknessVolume`, `Socket_TitanMaw_RiftExitPerch`) triggers real-time animation clip switches (`ActiveLoop` → `Overdrive`/`CollapseSurge`), spawns named Ghost Echoes (`JOREN`, `WICK`), fires creature strikes, and ducks BGM cleanly.
2. **5 Playable Narrative Mission Formats:**
   * **`echo_chase` (Live Decode):** Draft inside a legendary Ghost Echo's glowing wake for `10–14s` cumulative seconds. `amb_05_biolum_glow_draft_hum` rises in pitch as a diegetic waveform fills; hitting 100% triggers a live audio-visual revelation flash mid-race.
   * **`guardian_gauntlet` (Boss Confrontation):** Race through a sector while its Apex Creature strikes from its perch socket. Hit glowing weak points (`mp_04_boss_weakpoint_crit_hit`) with abilities or power-ups to stagger the guardian and unlock the exit portal.
   * **`shift_escape` (Collapse Run):** Starts immediately in `Overdrive` / `CollapseSurge` + `bgm_06_midnight_void_final_lap_boss_loop`. Outrun collapsing frost shelves, slamming basalt jaws, or vortex suction before the trench seals.
   * **`return_extraction` (Salvage Heist):** Snatch a floating Meridian Return Relic on a high-risk split route and carry it across the finish portal while rivals target you with `Pulse-Net Hook` and `Apex Trident`.
   * **`combat_descent` (4-Pod Championship Race):** Classic 4-pod combat race (player vs. 3 ranked Echoes) with full power-up combat, boost-gate combos, and Lantern finish.
3. **Optional Non-Blocking Cockpit Radio Strip:** Max 1-line diegetic radio chirp (`≤ 12 words`, auto-dismisses in `2.8s`) in the upper-left corner—players can toggle captions completely off in settings without losing a single gameplay cue.
4. **Physical Hangar Evolution:** Defeating each Sector's Guardian adds visual salvage props to the live 3D Hangar and unlocks the next Tier `.glb` submersible with a 3D docking-bay reveal (`stinger_05_unlock_new_ship_or_tier_oneshot`).

### 1.4 Multi-Season Scalability Contract
All campaign and story data lives strictly in external JSON manifests under `assets/story/`:
* `assets/story/story_index.json` — Master registry of installed Seasons.
* `assets/story/season_01_the_lantern.json` — **8 Sectors, 24 Playable Missions** using Structures `#1–#20`, Ships `T1–T8`, Creatures `#1–#8`.
* `assets/story/season_02_the_rising.json` *(Drop-in Ready)* — **Sectors 9–12** using Batch-3 Structures `#21–#30` (`Tidal Siphon Archway` → `Abyssal Lantern-Arch Trench`), new Co-Op Dual-Tether Raids, and rising-ocean mechanics.
* `assets/story/season_03_second_ocean.json` *(Future)* — Beyond the 11,000m hatch; zero Dart engine rewrites required.

---

## 2. Complete Asset & Gameplay Roster (v3 Canonical Contracts)

### 2.1 The 8 Tiered Submersibles (`assets/models/ships/`)

| Tier | Ship Name | `.glb` Filename | Engine Loop Audio (`Cat 3`) | Signature Active Ability & Audio (`Cat 4`) | Primary Sockets |
|---|---|---|---|---|---|
| **1** | **ROV-7 Reef Striker** | `tier1_rov7_reef_striker_hq_v2.glb` | `eng_mechanical_hydro_turbine` | **Mag-Winch Slingshot:** Fires magnetic harpoon at rival or rock anchor, siphons speed, and slingshots past (`ability_01` + `01b`) | `Socket_MagWinch_Left/Right`, `Socket_Thruster_Rear` |
| **2** | **UAF-9 Shadow Ray** | `tier2_uaf9_shadow_ray_hq.glb` | `eng_mhd_stealth_ion_hum` | **MHD Acoustic Ghost:** Cloaks hull for `3.5s`, breaks all homing locks, phases through ink/spore clouds (`ability_02` + `02b`) | `Socket_GhostCloak_Origin`, `Socket_MHD_Exhaust_Right` |
| **3** | **VX-1 Abyssal Viper** | `tier3_vx1_abyssal_viper_hq.glb` | `eng_mechanical_hydro_turbine` | **Supercavitation Flak Curtain:** `5.0s` dual-barrel autocannon overclock shredding mines, jellies, ice blocks & rival shields (`ability_03` / `03b`) | `CannonPod_Left/Right`, `Socket_Thruster_Rear` |
| **4** | **S-12 Barracuda** | `tier4_s12_barracuda_hq.glb` | `eng_heavy_dreadnought_reactor` | **Active Sonar Concussion:** Naval sonar ping into `250m` forward shockwave cone that shatters fragile ice & stuns rivals (`ability_04`) | `Sonar_Nose`, `Thruster_Center/Right` |
| **5** | **KR-5 Crimson Mako** | `tier5_kr5_crimson_mako_hq.glb` | `eng_mechanical_hydro_turbine` | **Quad Shkval Salvo:** Opens bow bay doors and fires 4 staggered supercavitating rocket-torpedoes (`ability_05`) | `Bow_Torpedo_Tubes`, `Socket_Thruster_Rear` |
| **6** | **X-13 Cavitation Dart** | `tier6_x13_cavitation_dart_hq.glb` | `eng_mhd_stealth_ion_hum` | **Zero-Drag Warp Envelope:** Snaps into a frictionless supercavitation bubble for `3.2s` at `1.75×` top speed, ignoring cross-currents (`ability_06` + `06b`) | `Nose_Cavitator`, `Socket_Thruster_Rear` |
| **7** | **TR-7 Manta Sovereign** | `tier7_tr7_manta_sovereign_hq.glb` | `eng_mhd_stealth_ion_hum` | **Saltwater EMP Maelstrom:** `360°` high-voltage plasma discharge disabling nearby rival thrusters & clearing toxic spore clouds (`ability_07`) | `EMP_Origin`, `WingTip_Left/Right` |
| **8** | **Ω-X1 Trench Leviathan** | `tier8_ox1_trench_leviathan_hq.glb` | `eng_heavy_dreadnought_reactor` | **Abyssal Vortex Charge:** Engages invincible split-prong gravitational bow ram that pulls rivals aside and punches through hazards (`ability_08`) | `Socket_BowRam_VortexOrigin`, `MaelstromWake_Rear` |

**Upgrade Economy (Lumen):** Each ship has 4 upgrade tracks (**Top Speed, Acceleration, Handling, Hull Armor** — 5 levels each). Maxing all 4 lets players **Reforge** the hull to keep early favorites competitive in higher leagues.

### 2.2 The 8 Track Power-Ups (`assets/models/powerups/`)
Collected from track orbs (`pwr_00_pickup_lock_in_oneshot`). Drop odds scale dynamically by race placement so back-markers get catch-up tools without artificial physics rubber-banding:

| # | Power-Up | Role | Mechanical Effect & Counterplay | Audio IDs (`Cat 5`) | Odds (1st / 2nd / 3rd / 4th) |
|---|---|---|---|---|---|
| **1** | **Apex Trident** | Attack | Fires 3 armor-piercing energy spears in a tight forward spread (`-26` hull, `0.65s` stagger). *Counter:* Barrel roll or `Force Aegis`. | `pwr_01_apex_trident_fire`, `_impact` | 10 / 22 / 20 / 15 |
| **2** | **Stinger Swarm** | Attack | Releases 6 homing micro-missiles targeting rivals ahead (`-8` hull each, stacking micro-slow). *Counter:* Dive through kelp/bone cover or `MHD Ghost`. | `pwr_02_stinger_swarm_launch`, `_cluster_hit` | 8 / 22 / 24 / 18 |
| **3** | **Helix Nova** | Attack | Launches twin spiraling plasma orb that detonates in a massive radial blast (`18m` radius). *Counter:* High-altitude pitch climb or `Slipwarp Surge`. | `pwr_03_helix_nova_launch`, `_detonation` | 5 / 12 / 18 / 22 |
| **4** | **Force Aegis** | Defense | `5.0s` hexagonal plasma shield blocking 1 heavy hit or boss strike with resonant deflection boost. | `pwr_04_force_aegis_activate`, `_deflect`, `_active` | 28 / 14 / 8 / 5 |
| **5** | **Anchor Vortex** | Trap | Drops chained iron anchor behind hull creating a `4.5s` gravity-well snare (`-45%` speed). *Counter:* Boost or `Zero-Drag Warp` through rim. | `pwr_05_anchor_vortex_deploy`, `_gravity_drag` | 26 / 12 / 6 / 4 |
| **6** | **Slipwarp Surge** | Speed | Instant spatial-tear forward blink + `2.5s` hyper-speed rush (`1.65×`). | `pwr_06_slipwarp_surge_activate` | 0 / 5 / 12 / 24 |
| **7** | **Sonar Disruptor** | Disruption | Fires acoustic jammer wave scrambling rival HUD, inverting radar, and triggering `650 Hz` underwater LPF for `2.5s`. *Counter:* Follow bioluminescent floor guides. | `pwr_07_sonar_disruptor_fire`, `_victim_hit` | 15 / 8 / 6 / 4 |
| **8** | **Pulse-Net Hook** | Control | Snaps electric grappling net onto rival ahead, yanking them backward (`-30%` speed) and stalling thrusters `1.1s`. *Counter:* `Force Aegis` or late barrel roll. | `pwr_08_pulsenet_hook_fire`, `_tether_stun` | 8 / 5 / 6 / 8 |

### 2.3 The 8 Ocean Hazard Creatures (`assets/models/creatures/`)

| # | Creature | Tier | Perch Socket(s) | Telegraph (`a`) & Strike (`b`) Audio (`Cat 6`) | Combat Interaction |
|---|---|---|---|---|---|
| **1** | **Crush-Jaw Reef Dragon** | 1 | `Socket_Creature_ArchAmbush` | `creature_01a` (Growl) → `creature_01b` (Bone-Jaw Slam @ `0.14s`) | Lunges across archways; shooting jaw weak point stuns `4s` and drops bonus coins. |
| **2** | **Pyroclast Magma-Kraken** | 2 | `Socket_Creature_KrakenPerch`, `Socket_Creature_FissurePerch` | `creature_02a` (Steam Bellow) → `creature_02b` (Tentacle Slam @ `0.34s`) | Slams obsidian tentacles across lava lanes; dodge via roll or cloak with `MHD Ghost`. |
| **3** | **Volt-Stinger Goliath** | 3 | `Socket_Creature_WaterfallLair`, `Socket_Creature_ArchAmbush` | `creature_03a` (3D Pulse Loop) → `creature_03b` (Whip Crack @ `0.24s`) | Sweeps bio-electric tentacles; grazing outer bell grants `+30%` boost charge. |
| **4** | **Frost-Bight Titan-Squid** | 4 | `Socket_TitanSquid_VaultPerch` | `creature_04a` (Arctic Shriek) → `creature_04b` (Cryo Snap @ `0.20s`) | Fires freezing cone that slows thrusters; `Sonar Concussion` shatters its frost armor. |
| **5** | **Grave-Grip Shadow Maw** | 5 | `Socket_TitanSkull_MouthPerch` | `creature_05a` (3D Chains Loop) → `creature_05b` (Ambush Lunge @ `0.14s`) | Lurks inside titan skull mouth; shoots anchor tether unless severed by `Quad Shkval` or `Flak`. |
| **6** | **Cavitator Dread-Serpent** | 6 | `Socket_DreadSerpent_BlindAmbush` | `creature_06a` (Ultrasonic Hiss) → `creature_06b` (Sonic Flyby Boom @ `0.42s`) | Slashes across blind S-loop turns; sonic shockwave pushes ships laterally toward walls. |
| **7** | **Spore-Mouth Bramble-Ophidian** | 7 | `Socket_Ophidian_CanopyPerch` | `creature_07a` (Cobra Hiss) → `creature_07b` (Spore Eruption @ `0.55s`) | Floods bramble canopy with toxic spore clouds; `Saltwater EMP` instantly clears the lane. |
| **8** | **Core-Crush Titan-Maw** | 8 | `Socket_TitanMaw_RiftExitPerch` | `creature_08a` (Global Boss Horn-Roar) → `creature_08b` (Vortex Inhale → Crush @ `2.55s`) | World Raid & Sector 8 Boss; vortex suction pulls racers back toward basalt jaws unless counter-boosted. |

### 2.4 Modular Ocean Structures (`assets/models/structures/`)
Each biome course chains 2–3 modular `.glb` structures seamlessly via `Socket_Track_Entry` → `Socket_Track_Exit` splines plus connecting open-water slipstream straights:
* **Season 1 Active (20 Structures):**
  * Sector 1 (T1): `#1 Vortex Caldera`, `#11 Abyssal Charybdis Eye`
  * Sector 2 (T2): `#2 Magma Helix Corkscrew`, `#12 Hydrothermal Helix Spiral` (`structure12_hydrothermal_helix_spiral_hq.glb`)
  * Sector 3 (T3): `#6 The Spire Slalom`, `#7 Multi-Tier Subduction Gorge`, `#16 Needle-Spire Colonnade` (`structure16_needle_spire_colonnade_hq.glb`), `#17 Cascade Tiered Subduction Trench` (`structure17_cascade_tiered_subduction_trench_hq.glb`)
  * Sector 4 (T4): `#3 Shattering Glacial Maze`, `#13 Cryogenic Frost-Shelf Labyrinth` (`structure13_cryogenic_frost_shelf_labyrinth_hq.glb`)
  * Sector 5 (T5): `#9 Fossil Mega-Ribs Tunnel`, `#19 Ancient Leviathan Spine Vault` (`structure19_ancient_leviathan_spine_vault_hq.glb`)
  * Sector 6 (T6): `#10 Pitch-Black Void Loop`, `#20 Midnight Void Slalom Loop` (`structure20_midnight_void_slalom_loop_hq.glb`)
  * Sector 7 (T7): `#5 Bramble Overgrowth Maze`, `#15 Toxic Tanglewood Abyss` (`structure15_toxic_tanglewood_abyss_hq.glb`)
  * Sector 8 (T8): `#4 Shifting Tectonic Crush`, `#8 Geothermal Vent Escalator`, `#14 Magma-Rift Fault Crush` (`structure14_magma_rift_fault_crush_hq.glb`), `#18 Abyssal Vent Escalator` (`structure18_abyssal_vent_escalator_hq.glb`)
* **Season 2 Expansion Ready (10 Batch-3 Concept Structures `#21–#30`):** `#21 Tidal Siphon Archway`, `#22 Basalt Lava-Bridge Viaduct`, `#23 Glacial Half-Pipe Chute`, `#24 Seismic Piston Caldera`, `#25 Luminous Fungi Canopy Bowl`, `#26 Razor-Fin Canyon Chicanes`, `#27 Fractured Quarry Step-Well`, `#28 Thermal Geyser Gauntlet`, `#29 Titan Jawbone Amphitheater`, `#30 Abyssal Lantern-Arch Trench`.

---

## 3. Core 3D Flight, Combat & Camera Mechanics

* **Orientation & Camera:** Locked landscape (`sensorLandscape`), forward 3D chase camera (`Cam3D`) banking dynamically with hull roll, pulling FOV slightly wider during boost/warp, and clamping cleanly inside canyon/tunnel collision bounds so rock never blocks the lens.
* **Controls (Two-Thumb Ergonomics):**
  * **Left Thumb (Floating Virtual Stick):** Horizontal drag = bank-to-turn yaw/roll; vertical drag = pitch-to-climb/dive (critical for waterfall drops, Abyssal Vent Escalator 48° climbs, and dodging hanging bone spurs).
  * **Left Auxiliary Button (`ROLL`):** Tap = 90° Barrel Roll dodge (`move_03_canyon_roll_90deg`, breaks incoming projectiles); Hold `≥ 0.3s` = Knife-Edge vertical trim for narrow coral/jaw gaps.
  * **Right Thumb Cluster:** Big **BOOST** trigger (`move_01_turbo_boost_ignite`), **POWER-UP** trigger, and **SHIP SPECIAL** trigger (fills in `~20s`, accelerated by proximity skims, boost-gate chains, and drafting).
* **Skill Multipliers (Addictive Loop):**
  * **Boost-Gate Combo Chains:** Chaining consecutive rings (`Socket_SlalomGate_*`, `Socket_ThermalDraftRing_*`) stacks `+6%` top speed per ring and pitches `race_03_boost_gate_combo_chime` up `+1 semitone` (`pow(2, min(combo, 8)/12)`).
  * **Proximity Skimming:** Shaving within `2.5m` of spires, jaws, or creature tentacles triggers `move_04_proximity_skim_near_miss` (`+1 semitone` per chain) + `+18%` Boost + `+12%` Special charge.
  * **Slipstream Drafting:** Riding inside glowing bioluminescent rivers or rival wakes grants `+18%` speed and fades in `amb_05_biolum_glow_draft_hum`.
* **Determinism Contract:** Fixed-step `1/60s` simulation in pure Dart (`lib/features/descent/sim/`) using `DescentRng(seed)`—zero unseeded `Random()` or `DateTime.now()` calls inside physics—enabling lightweight (~6 KB) asynchronous Ghost Echo files and server-side cheat verification.

---

## 4. Audio Engine Specification (`flutter_soloud`)

All **93 studio `.wav` masters** are converted to gapless **OGG Vorbis (`-q:a 4`, ~15–18 MB total APK footprint)** and driven by `SoLoudAudioManager` reading `assets/audio/manifests/master_audio_index_all_7_categories.json`:

| Bus | Default Vol | Load Mode | Key Runtime Rules |
|---|---|---|---|
| `bus_bgm` | `0.68` | Stream | Seamless gapless loop; `900ms` crossfade to `bgm_06` on Final Lap or Boss; duck to `0.22` on Stingers, `0.42` on Boss Roars; apply `650 Hz` LPF during `Sonar Disruptor` stun or `<25%` hull HP |
| `bus_ambience` | `0.42` | Stream | Always-on `amb_01` base bed + 3D spatial structure loops (`amb_02`–`04`) + dynamic `amb_05` slipstream hum |
| `bus_engines` | `0.56` | Preload RAM | Dynamic speed pitch `0.75 + 0.90 * clamp(speed / maxSpeed, 0, 1)`; rival engines capped at `0.28` |
| `bus_combat` | `0.92` | Preload RAM | Ship Abilities (Cat 4) + Power-Ups (Cat 5); hard cap at **16 simultaneous voices**; `±5–6%` pitch jitter on rapid fire/impacts |
| `bus_creatures` | `0.94` | Preload RAM | 3D spatial inverse-distance rolloff (`min 18m`, `max 140m`) attached to perch sockets; `creature_08a` & `06b` play 2D/global for maximum impact |
| `bus_ui_economy_mp` | `0.85` | Preload RAM | Zero-latency 2D playback for UI clicks, coin cascades, countdowns, boost-gate semitone chains, and kill confirms |

---

## 5. Game Modes, Retention & Monetization

* **Offline / Async First (Zero Empty Queues):**
  * **Story Descent (Season 1 — 8 Sectors / 24 Missions):** Unlocks all 8 Ships, 8 Biomes, and 8 Bosses through playable missions.
  * **Daily Shift:** One global seeded trench per day (`seed = YYYYMMDD`). 3 free runs/day + 1 per rewarded ad.
  * **Abyssal Knockout & Leviathan Escape:** High-retention survival modes (last pod eliminated every 15s, or outrunning a rising boss wave).
* **Online Competitive Modes (Supabase Async Echoes → Live Rooms):**
  * **Ranked Echo League:** Instant matchmaking against real uploaded player Echoes of matching rank + seed.
  * **1v1 Wager Duels & Maelstrom Royale:** Real-time friend rooms and tournament brackets (deterministic input sync).
  * **Global World Raid:** Community-wide boss event against `Core-Crush Titan-Maw` with weak-point damage leaderboards.
* **Respectful High-Yield Monetization:**
  * **Opt-In Rewarded Ads (`google_mobile_ads` + UMP):** `2×` Match Payout (`econ_02_coin_jackpot_cascade`), Free Mystery Crate (`econ_04_mystery_crate_open`), +1 Daily Shift attempt, Emergency Hull Patch once per story mission.
  * **Interstitials:** Max 1 per 3 races, never in the first 5 lifetime races, never after a win, permanently removed by **Ad-Free License**.
  * **RevenueCat IAP:** `hadal_no_ads_license` ($4.99), `hadal_season_pass` ($4.99), Pearl & Lumen bundles (strictly cosmetic/time-saver—zero pay-to-win stats).

---

## 6. Target Flutter Repository Layout (`lib/` & `assets/`)

```text
assets/
├── audio/
│   ├── manifests/                # 7 category manifests + master_audio_index_all_7_categories.json
│   └── ogg/                      # 93 gapless .ogg files organized in 01_music/ .. 07_ui_mp/
├── models/
│   ├── ships/                    # 8 tiered submersible .glb files
│   ├── powerups/                 # 8 power-up .glb files
│   ├── creatures/                # 8 creature .glb files
│   └── structures/               # 20 Season 1 modular structure .glb files
└── story/
    ├── story_index.json
    └── season_01_the_lantern.json

lib/
├── core/
│   ├── audio/soloud_audio_manager.dart
│   ├── haptics/haptic_manager.dart
│   └── storage/hive_service.dart
└── features/
    ├── descent/
    │   ├── sim/                  # Pure deterministic Dart (no Flutter imports)
    │   │   ├── descent_rng.dart
    │   │   ├── descent_tuning.dart
    │   │   ├── ship_specs.dart
    │   │   ├── powerup_specs.dart
    │   │   ├── creature_specs.dart
    │   │   ├── modular_course.dart
    │   │   ├── race_sim.dart
    │   │   └── race_events.dart
    │   ├── story/                # Playable StoryDirector & JSON loader
    │   │   ├── story_models.dart
    │   │   ├── story_repository.dart
    │   │   └── story_director.dart
    │   ├── render/               # 3D chase camera, GLB mesh/socket/anim renderer
    │   ├── progress/             # Hive persistence (sectors, ships, upgrades, Lumen/Pearls)
    │   └── ui/                   # Landscape HUD, non-blocking radio strip, Hangar, Sector Map
    ├── multiplayer/              # Supabase Echo upload/matchmaking & Friend Rooms
    └── monetization/             # UMP + AdMob Rewarded/Interstitial + RevenueCat
```

---

## 7. Six-Phase Migration Roadmap (For Antigravity / Claude)

| Phase | Scope | Acceptance Gate (Zero Assumptions) |
|---|---|---|
| **V3-1: Foundation & Audio** | Archive v1 docs; add `HADAL_V3_DESIGN.md` + `assets/story/`; convert 93 `.wav` → `.ogg`; implement 6-bus `SoLoudAudioManager`; upgrade `tools/build_ocean_course.py` to export `.glb` sockets & animation clips. | `flutter analyze` = 0; unit test loads all 7 audio manifests + `season_01_the_lantern.json`; all 6 audio buses play cleanly on Android. |
| **V3-2: 8 Ships & Abilities** | Integrate all 8 `.glb` submersibles (`ROV-7` → `Ω-X1`), Hangar upgrade/reforge stats, dynamic RPM engine loops (`eng_01`–`03`), and all 8 active ship abilities + Cat 4 audio. | Every ship renders cleanly in chase cam + Hangar; all 8 specials fire with exact socket VFX, physics, and audio timestamps. |
| **V3-3: 8 Power-Ups & Combat** | Replace legacy weapons with the 8 `.glb` Track Power-Ups (`Apex Trident` → `Pulse-Net Hook`), placement-weighted drop odds, counterplays, and Cat 5 audio + `650 Hz` disruptor LPF. | All 8 power-ups pass deterministic simulation tests (`test/powerups_sim_test.dart`) and play distinct launch/hit/loop SFX. |
| **V3-4: 20 Modular Structures** | Replace fixed 5-piece loop with modular biome course builder loading Structures `#1–#20`, socket-linked spatial ambience (`amb_01`–`05`), and animation-synced hazard audio (`env_hazard_01`–`05`). | All 8 biomes assemble cleanly entry→exit with zero camera clipping, working boost gates, and 60 FPS on Samsung Galaxy A15-class hardware. |
| **V3-5: 8 Creatures & `StoryDirector`** | Mount Creatures `#1–#8` onto perch sockets with weak-point hitboxes + Cat 6 audio; implement `StoryDirector` executing all 24 missions in `season_01_the_lantern.json` across all 5 narrative formats. | Completing Sector 1–8 missions triggers every socket story beat, Echo Chase decode, Shift Escape collapse, and Boss Gauntlet without any blocking text walls. |
| **V3-6: UI Juice, Online & Release** | Wire all 17 Cat 7 UI/Economy/MP SFX, Supabase Echo matchmaking, World Raid boss sync, AdMob UMP + RevenueCat v3 keys, and release `.aab` verification. | `flutter test && flutter analyze` pass 100%; APK asset budget stays within mobile target; zero frame drops under 4-pod + boss combat. |
