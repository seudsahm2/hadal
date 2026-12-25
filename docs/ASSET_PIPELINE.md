# HADAL v3 — Asset Pipeline & Layout

> **Status:** Authoritative. How designer deliveries become bundled game assets.
> Re-run the pipeline whenever a ZIP in `art_source/v3_masters/zips/` changes.

---

## 1. Folder Layout

```text
art_source/v3_masters/                (git-ignored, never bundled)
├── zips/                             designer deliveries, untouched
│   ├── ships/        (8)   ├── powerups/   (8)
│   ├── creatures/    (8)   ├── structures/ (20)
│   └── audio/        (7 category ZIPs)
├── models/<kind>/<id>.glb            44 lossless GLB masters (canonical names)
├── audio_wav/<01_music..07_ui_mp>/   93 WAV masters (16-bit 44.1 kHz stereo)
└── audio_manifests_original/         8 designer JSON manifests, verbatim

assets/                               (bundled)
├── models/
│   ├── glb_registry.g.json           GENERATED socket / animation / stats registry
│   ├── ships/<id>.glb        (8)     optimised runtime copies
│   ├── powerups/<id>.glb     (8)
│   └── creatures/<id>.glb    (8)
├── audio/
│   ├── manifests/                    8 normalised schema-v3 manifests
│   └── ogg/01_music … 07_ui_mp/      93 OGG Vorbis q4 files (7.3 MB)
└── ocean/                            compiled course meshes (structures end up here)
```

Structures are **build-time inputs**: `tools/build_ocean_course.py` compiles
them into compact course meshes, collision voxels and racing lines under
`assets/ocean/`. Their raw GLBs are never bundled.

## 2. Pipeline (run in order)

```powershell
python tools/import_v3_models.py      # ZIPs -> masters + optimised runtime GLBs
python tools/inspect_glb_sockets.py   # masters -> assets/models/glb_registry.g.json
python tools/prepare_audio.py         # WAV -> OGG + normalised manifests (validates vs registry)
flutter test test/glb_registry_test.dart test/audio_manifest_test.dart
```

`tools/v3_asset_catalog.py` is the single source of truth for canonical IDs,
display names, tiers, output paths and per-kind texture limits. Requirements:
Python 3 with `numpy` and `Pillow`, and `ffmpeg` on `PATH`.

## 3. Canonical IDs (= file names)

Runtime code resolves `id → assets/models/<kind>/<id>.glb` with no special cases.

| Kind | Pattern | Example |
|---|---|---|
| Ships | `tier<N>_<model>_<name>` | `tier3_vx1_abyssal_viper` |
| Power-ups | `pwr_<name>` | `pwr_force_aegis` |
| Creatures | `creature_<NN>_<name>` | `creature_04_frost_squid` |
| Structures | `structure_<NN>_<name>` | `structure_16_needle_spire_colonnade` |

These match the IDs in `HADAL_V3_BALANCE_AND_DATA_CONTRACTS.md`. Delivery
suffixes (`_hq`, `_v2`, `_clean`, `_v2_aura`, ` (1)`) are dropped on import.

## 4. Runtime Model Optimisation

Applied to ships, power-ups and creatures only (lossless for gameplay):
- Embedded textures capped at **512 px** and re-encoded (JPEG q85; PNG only where alpha is used).
  The hull renderer bakes albedo into a 256 px atlas, so 512 keeps a 2× margin.
- 32-bit indices → **16-bit** (every primitive is under 65,536 vertices).
- Float `COLOR_0` (baked shading) → **normalised 8-bit**.
- Node names, hierarchy, morph targets and animation clips are byte-for-byte untouched.

Result: 24 runtime models **97.0 MB → 44.9 MB** (ships 31.7 → 15.2, power-ups 46.9 → 20.1, creatures 18.4 → 9.5); all 44 masters total 163 MB.

## 5. GLB Registry (`assets/models/glb_registry.g.json`)

Per model: id, kind, display name, tier/slot, master & runtime paths, SHA-256,
byte sizes, geometry stats, bounding box, sockets, attachment parts, VFX nodes
and animation clips.

- **Sockets** (`Socket_*`, 549 total) carry world `translation`, `rotation`
  (quaternion `x,y,z,w`), `parent`, and a semantic **`role`**:
  `track_entry`, `track_exit`, `track_waypoint`, `checkpoint`, `boost_gate`,
  `proximity_skim`, `thread_gate`, `route_marker`, `hazard_zone`,
  `hazard_emitter`, `kill_zone`, `force_center`, `creature_perch`,
  `creature_path`, `trigger`, `hitbox`, `limb_tip`, `telegraph_light`,
  `spawn_zone`, `ship_hardpoint`, `weapon_origin`, `propulsion`, `camera`,
  `pickup`, `attach_point`, `projectile_part`, `vfx_origin`, `trap_anchor`.
- **Animation `kind`**: `ambient_loop`, `overdrive`, `hazard_or_vfx`,
  `telegraph_idle`, `attack_quick`, `attack_full_sequence`, `ship_special`,
  `ship_cruise`, `ship_maneuver`, `ship_powerup_demo`, `pickup_idle`,
  `showcase_spin`, `hud_overlay`, `partial_loop`.
- **Structures** expose `track.entry_socket` / `track.exit_socket` (resolved
  even when named `_Bottom`, `_Top`, `_Summit`, `_Upper`, `_Lower`), plus
  creature perches, boost gates and kill zones.

## 6. Audio Manifest Schema (v3)

Each category manifest has: `schema_version`, `category_id`, `category_key`,
`name`, `bus`, `folder`, `global_mix_rules`, `entry_count`, `total_bytes`,
`entries[]`. Every entry has `id`, `file`, `path`, `source_wav`, `bus`,
`type`, `loop`, `duration_sec`, `volume`, `streaming`, `preload`,
`spatial_3d`; plus, where relevant, `attach_to_sockets` (exact node names) with
`socket_owners`, `ship_id` / `powerup_id` / `creature_id` (`*` = shared),
`sync_animation` with `animation_owners`, and every other designer field verbatim.

## 7. Repairs Applied to the Designer Manifests

The originals are preserved in `audio_manifests_original/`. These references
did not exist in any model and were corrected in the bundled manifests:

| Entry | Designer reference | Resolved to |
|---|---|---|
| `amb_vortex_charybdis_suction` | `Socket_Vortex_Center` | `Socket_Whirlpool_PullCenter`, `Socket_Charybdis_PullCenter` |
| `env_hazard_tectonic_jaw_grind_slam` | `Socket_JawGate1..4_ThreadCenter` | `Socket_JawGate1_EntryCrush_ThreadCenter` … `Gate4_FinalAbyss_…` |
| `env_hazard_magma_geyser_burst` | `Socket_SideJet1..4_Origin` | `Socket_SideJet1_RightToLeft_Origin` … |
| `ability_t5_kr5_quad_shkval_salvo` | `Bow_Torpedo_Tubes` | `Socket_Torpedo_UpperRight/UpperLeft/LowerRight/LowerLeft` |
| `ability_t7_tr7_saltwater_emp_maelstrom` | `EMP_Origin` | `Socket_EMP_Origin_360` |
| `ability_t3_vx1_flak_curtain_*` | anim `Attack_Supercavitation_Flak_Curtain` | `Special_Supercavitation_Flak_Curtain` |
| several | references missing the `Socket_` prefix (`CannonPod_Left`, `Sonar_Nose`, `WingTip_*`, `Thruster_Center`…) | `Socket_CannonPod_Left`, … |
| several | range shorthand `_1..4`, `A / B` pairs | explicit socket lists |

Also normalised: one list key (`entries`), `attach_to_socket` →
`attach_to_sockets`, stale file names in `ship` / `powerup` / `creature` text →
canonical IDs, and `schema_version: 3` on every file.

## 8. Known Asset Notes (for upcoming phases)

- `pwr_force_aegis` carries the S-12 Barracuda's sockets and hull as a demo
  carrier (104k triangles, 16 textures, the heaviest model). Runtime should
  render only the `ForceAegis_*` nodes; ideally re-export it without the hull.
- `tier8_ox1_trench_leviathan` (the "v2 aura" delivery) shows its vortex-shield
  and aura meshes at rest. Runtime must hide `vfx_nodes` until the special fires.
- Each ship includes one `PowerUp_*` demo clip; treat these as showcase-only.
- Audio and music manifests reference Structures `#21–#30` (Season 2 concept
  only; no GLBs yet). These are ignored until delivered.

## 9. Story Manifests (`assets/story/`)
- `story_index.json` lists seasons; only `status: "active"` seasons load (`StoryRepository.loadPlayableSeasons`). Adding Season 2 = drop in its JSON + flip its status — no Dart changes.
- References are **canonical IDs only**: structures (`structure_01_vortex_caldera`), creatures, ships, audio ids from `assets/audio/manifests/`, sockets/clips as named in `assets/models/glb_registry.g.json`. No file paths or `.glb` names.
- `test/story_manifest_test.dart` fails the build if any id, socket, clip or unlock doesn't resolve, if a radio line exceeds 12 words, or if the season stops being 8 sectors × 3 missions across all 5 formats.
- Designer originals are kept untouched in `art_source/v3_masters/story_original/`.

## 10. Ship LODs (`tools/bake_ship_lods.py` → `assets/models/ships_lod/`)

### Ship 1, the ship of the logo (`tools/shipyard/`)

ROV-7 is the ship of `branding/hadal-master.png`. Its shape, paint, light and reflections are measured from that picture through the picture's own camera, so the model and the logo match. It needs NumPy, SciPy and Pillow, and moderngl for the studio pictures (`pip install --target build/pylib moderngl`).

```sh
python tools/shipyard/build.py rov7 paint      # paint the parts (all, or only the ones named)
python tools/shipyard/build.py rov7 light      # read the light and the mirrors of the logo, put the sheet together
python tools/shipyard/build.py rov7 models     # write show, race and far
python tools/shipyard/build.py rov7 portrait   # draw assets/images/ship_rov7_tidelance.png
python tools/shipyard/build.py rov7 proof      # draw what the game must match (test/support/hulls)
flutter test test/painted_hull_test.dart test/ship_lod_test.dart test/engine_wash_test.dart
```

| File | What it holds |
|---|---|
| `rov7_shape.py` | The surfaces, the places on the paint sheet, the drawing order and the mounts |
| `rov7_paint.py` | The paint of every part, and which parts take it from the logo |
| `logo.py`, `paint.py`, `forge.py` | Reading the logo, the paint sheet, the shape tools |
| `studio.py` | True pictures of the hull with a depth buffer |
| `export.py` | The three game models |

The model carries one paint sheet and its light (`extras.painted`). `render/painted_hull.dart` draws every triangle twice in one call: what the gloss mirrors, then the paint over it. Paint alpha is the cover, so clear alpha means a mirror. Light and mirrors depend only on how a surface stands to the eye, so no light is worked out in the game. Parts are ordered by planes (`cut`), not by their distance; `when` draws a group only from one side. A hull like this costs about a third of the old one per frame.

A new hull needs its own `<name>_shape.py` and `<name>_paint.py`. Keep about 12 units from bow to stern, +Z forward, +Y up, and the mounts `Socket_Camera_Cockpit`, `Socket_Thruster_Left/Right`, `Socket_Wingtip_Left/Right` and the ship's own special.

### Ship 2 and the guardian

```sh
python tools/build_shadow_ray.py
python tools/render_shadow_ray.py
python tools/build_guardian_skin.py
flutter test test/ship_lod_test.dart test/reef_striker_test.dart test/sunlit_shelf_test.dart test/descent_render_snapshot_test.dart
```

The first two commands make the three meshes and the portrait of `uaf9_shadow_ray`. The Shelf renderer applies the 1.6� multiplier once to all racers. Use the same shaft coordinates for rotor pivots, exhaust sockets and the offline portrait.

The third command bakes the tileable skin for the Reef Dragon. Its geometry and jaw hinges live in `render/reef_guardian.dart`. The simulation owns the den, warning, strike and recovery state. For reproducible captures, the Shadow Ray encounter test uses seed 11.

### Original designer hulls

The race renderer lights every vertex on the CPU, 4 ships per frame, so the designer hulls (12–36k verts, 4–9 tiled 2K textures, ability VFX meshes) are baked per ship into two GLBs:
- `<id>.race.glb` ≈ 6.6k verts (ROV-7 9.7k: its open frame collapses below that), `<id>.show.glb` ≤ 16k for the garage.
- **Stripped:** VFX hidden at rest (scale 0.001), oversized always-on auras (OX-1), and any part using a `VFX_*` material (wakes, halos, plumes). Ability visuals are drawn by the game's FX system from the ship's sockets.
- **Paint:** tiled textures can't repeat in this renderer, so they're baked to vertex colour (texture mean × factor + 35 % texel at each vertex), in display space. Metal/rough textures are folded into their factors.
- **Kept:** node hierarchy, all `Socket_*` nodes, T/R/S animations. A `HADAL_NormalisedRoot` node centres each hull and scales it to a per-class length (11.0–13.4 units).
- Only the LODs are bundled; `assets/models/ships/` stays as a pipeline input. `test/ship_lod_test.dart` checks budgets, engines, sockets and writes `build/ship_previews/sheet.png`.

## 11. Power-Up Parts (`tools/bake_powerups.py` → `assets/models/powerups_lod/<powerup>.<part>.glb`)
Each designer power-up GLB is a staged scene: the device, a demo victim ship, projectiles, blasts, the pickup capsule, sockets and animations. The game poses the pieces from sim state, so each one is baked separately:
- **Parts:** listed in `PARTS` in the tool. Each part is a set of named subtrees, plus an optional regex for nodes to drop (sockets, impact ripples). Hidden-at-rest scales (0.001, the animation start pose) are opened to 1, and the part root sits at the origin.
- **Paint and budget:** same vertex-colour bake and decimation curve as the ships, with a 500–3,000 vertex budget per part. Animations are dropped; the game spins, scales and fades the parts itself.
- **Extras:** `centre` and `radius` (bounding sphere, model units). The renderer sizes parts in world units from these.
- **Rendering:** solid materials are lit like hulls. `VFX_*` materials draw in an unlit additive pass with fresnel falloff (`ShipLook.pass = 2`).
- Only the parts are bundled. The full `pwr_*.glb` scenes in `assets/models/powerups/` are pipeline inputs (still indexed in the GLB registry), like `assets/models/ships/`. `assets/models/creatures/` is also unbundled until V3-5 bakes creature LODs; together that saves about 30 MB of APK.

## 12. Ocean Water (`tools/bake_ocean_water.py` → `assets/ocean_water/`)
Source: `hadal_master_ocean_water_system_v3.zip`, extracted to `art_source/v3_masters/ocean_water/`. It holds a water-volume GLB, the lens shader, caustic and wave textures, and a manifest with 8 biome presets.
- **Water layers:** the 160 × 96 × 54 m tile is atmosphere. The bake keeps it as separate textured layers in `water_layers.json` and `.bin`. The first cut was 7.3k verts per tile and cost about 4 ms per frame, which made the race stutter; it is now 2.3k verts per tile, under 1 ms:
  - Snell's window (decimated)
  - god rays
  - caustic projector sheets (on the seabed)
  - depth veils
  - 3 marine-snow layers (thinned)
  - bubbles (each 3D sphere becomes one quad)
- **Dropped:** the pack's floor and kelp (the course has its own seabed), the depth shell (course fog does that job) and the lens veils (the shader does refraction).
- **Textures:** premultiplied for additive drawing, 256 px.
- **Rendering** (`render/ocean_water.dart`): tiles are chained along the course; each layer is one additive `drawVertices` call through the course curve.
  - Snow sinks, bubbles rise and caustics scroll.
  - Back layers are drawn before the world, caustics and particles after it.
- **Lens:** the designer shader (`shaders/hadal_underwater_optics.frag`, `ui/underwater_lens.dart`) runs as a full-screen `ImageFilter.shader`. It re-sampled the whole screen every frame and stuttered on a Galaxy A56, so it is **off** and kept for a future high-quality setting.
  - The race paints the cheap part of the same look itself (`DescentGame._paintLens`): the Beer-Lambert absorption multiply, the deep vignette, and two scrolling caustic-wash layers.
  - Refraction and chromatic aberration are dropped.
- **Biome presets** come from the manifest. Course biomes map to them until V3-4: sunlit → Sunlit Vortex Shelf, ruins → Spire Colonnade, chasm → Leviathan Graveyard, mining → Volcanic Helix, kelp → Toxic Tanglewood. They blend over 600 units at section seams.

## 13. v3 Structures in the Course (`tools/build_ocean_course.py` → `assets/ocean/`)
The 13 straight Season 1 structures are built into `course.bin.gz` (render meshes) and `course_data.g.dart` (voxel collision, lanes, racing line, boost gates). They are indexed after the 5 classic pieces, which are unchanged. `piece_v3()` rules:
- **Scale:** 8 units per metre, then wider (1.45x, up to 1.9x) and taller (1.15x, up to 1.6x) where the lane statistics showed single-ship pinch points.
- **Dropped:**
  - VFX, particles and fish;
  - parts hidden at rest (scale ~0, which would leave invisible collision specks);
  - animated hazards (Compactor, JawGate, ShiftingCeiling, CreakingRib, Crumbling, Crusher, Piston) until V3-5 animates them.
- **Not solid:** rings, gates, trackers, beacons and pods. Ring, BoostGate and SlalomGate parts become boost gates `(u, v, w, r)`.
- **Glow:** only `Emissive_*` materials. Rock materials carry a masked emissive that would light whole walls.
- **Lanes:** the walls are the outer free envelope over ±96 units of flight height (`band`); interior obstacles stay voxels.
- **Check:** `test/ocean_worlds_test.dart` races bots through every ocean.

