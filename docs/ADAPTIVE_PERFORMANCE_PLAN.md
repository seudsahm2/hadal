# HADAL · Adaptive performance and visual consistency

Proposed implementation plan · 21 December 2026 · P11.1–3, P05.1–3, P04.6

## Build 4 progress

The first controller runs for human Sunlit Shelf races online and offline. Open Graphics in the dock for Auto, Battery Saver or Quality. Auto remembers a bounded starting level by viewport class after sustained racing. Budget changes use separate UI and raster windows, opt out of loading, reset on lifecycle transitions and preserve native controls. A 30 Hz target reuses a single world image between deadlines. It does not cap the Flutter interface or change simulation ticks. Android's existing refresh choice remains in place.

Use the same Flutter profile build with `--dart-define=HADAL_RENDER_PATH=legacy` for the prior policy, `direct` for full resolution or the default adaptive path. No per-phone lookup table is involved.

Run `dart --packages=.dart_tool/package_config.json tools/shelf_replay.dart --record` once, then omit --record to compare against the saved fixtures. The local generated JSON holds seed, accepted inputs and reference frames in build/shelf-replay. The two-pilot fixture completed one lap with 979 accepted samples and 118 events. Six pilots completed three laps with 8038 samples and 1629 events. The same state, actions, guardian events and results were reproduced at simulated 15, 30, 60, 90 and 120 Hz schedules. This checks simulation consistency only. Actual display timing, matched image captures, sensor adapters and sustained cross-device comparisons remain separate validation tasks. Keep checklist rows open until all criteria in the row are met.

## Build 5 follow-up

The A05 missed 30 FPS on the first adaptive beta. See the build 4 measurement in ONLINE_BATTLE_LOG.md. Budget levels 3–4 now use the already bundled lightweight mesh of the same ship and fewer wake samples. The HUD and local marker stay at display resolution. The marker follows the rendered pose even on a reused frame. The last six summaries are available via Graphics → Race Stats after leaving a race. They retain no JWT, room code, or player names. Keep the device-specific measurements separate from policy thresholds.

For an Android compositor check use `python tools/shelf_present.py SERIAL --seconds 20 --tag auto` during the race. The script uses the HADAL layer only, rejects partial capture and saves time stamps to build. This includes reused world images, so compare with the world's draw rate in Race Stats. The controller does not choose higher refresh modes. Measurements on live traffic alone cannot establish regression or improvement across two different scenes.

## Version 31 fewer pictures

`ScreenPace` decides when Flutter may draw. Menus get 30 pictures a second and go back to 60 for two seconds after every touch. A race whose target is 30 FPS gets exactly 30. Before, Battery Saver drew the water 30 times but the whole screen 60 times. In oceans without the adaptive controller Battery Saver now has the same effect. Gold buttons sweep once and rest for five seconds without asking for pictures.

## Version 30 heat signal

On Android 10 and later `MainActivity` passes the thermal status to `PhoneHeat`. Status 2 draws at most level 2, status 3 at most level 3 at 30 FPS, and status 4 level 4 at 30 FPS. The steps apply at once and end after the phone stayed cooler for 30 seconds. They apply to Quality and Battery Saver too. The saved starting level leaves heat out, so a cool phone does not start the next race with the detail of a hot one. Phones without the signal keep the frame measurements alone.

Try it with `adb shell cmd thermalservice override-status 3` and end with `adb shell cmd thermalservice reset`.

## Local rendering benchmark

Run from the repository root with the saved build/shelf-replay/2.json and 6.json fixtures. Leave the reference files unchanged. Run each Flutter command separately to avoid native build locks.

```powershell
flutter test --no-pub --dart-define=HADAL_RENDER_PATH=adaptive tools/shelf_render_test.dart
flutter test --no-pub --dart-define=HADAL_RENDER_PATH=legacy tools/shelf_render_test.dart
flutter test --no-pub --dart-define=HADAL_RENDER_PATH=direct tools/shelf_render_test.dart
python tools/shelf_compare.py
```

The test uses the first pilot's camera, the confirmed controls for every 60 Hz tick and the normal Shelf world renderer. It checks phase, order, events, position, velocity and hull at every saved frame. It runs outside the app without opening storage, starting a network session or awarding progress. Reports and lossless images go to build/shelf-render/PATH/SEATS/. Each run replaces that path's outputs. Compare only successful runs from the same revision and environment.

The 1800 × 900 canvas accounts for the test view's pixel ratio. Three countdown frames warm up rendering. Racing samples default to every 300 ticks plus the first guardian warning and bite. Pass the same positive `--dart-define=SHELF_SAMPLE_TICKS=60` to each command for denser sampling. PNGs capture tick 300, the two guardian events and the final tick. Countdown and finish stay outside the timing percentiles. The comparison checks dimensions, camera seat, sample and capture ticks, race setup and finish order.

Recording measures the synchronous game.render and picture recording work, including any synchronous offscreen work. The second interval covers picture rasterization and raw pixel readback. PNG compression is excluded. These host measurements exclude simulation, Flutter widget HUD, input and presentation. Fixed 60 Hz updates and no device timing feedback keep adaptive at its starting level and legacy at its initial budget. Sparse sampling cannot establish sustained FPS, thermal behavior, rematch memory or visibility between captures.

## Android profile replay

The signed private build 6 uses the original Android package and the optional entry point tools/shelf_profile.dart. Build with the original arm64 profile settings and defines, substituting this target for lib/main.dart. Without a staged request it delegates to the original main. The replay requires a debuggable profile install with ADB run-as, an unlocked foreground device and the original local fixtures. Close HADAL before starting.

```powershell
python tools/shelf_device.py SERIAL --tag unique_label
```

For a bounded rematch test, append `--six-races 5` to replace the default sequence with five identical three-lap races. The driver accepts 2–8 races. Keep the count fixed for comparisons because build 6 decodes the entire sequence at startup. Each race starts with a fresh Auto policy. Sampled Android thermal status, live HAL skin estimate and battery temperature accompany the memory readings when available. The driver stops the benchmark if it observes thermal status 3 or higher. Record charging state and compare similar starting temperatures. These readings do not control game quality.

The driver stages one request in app-private cache. The app consumes it once, keeps the screen awake for this activity and runs seat 0 through the one-lap two-pilot fixture, the three-lap six-pilot fixture and its rematch in one process. Each race gets a fresh race screen, native HUD and Auto controller. The four-second break removes the prior race screen. There is no normal app bootstrap, save box, network session, results menu or reward processing. The benchmark validates recorded tick, phase, order, x/y, hull and event tick/type/participants. If interrupted, discard the run.

Read build/LABEL-profile.json for race timings, policy changes, mismatch counts and dumpsys meminfo samples. Each listed build/LABEL-RUN-TICK-present.json covers about 20 seconds after the indicated tick and memory query. Presentation includes reused images. Compare the separate world draw rate in each report. PSS is in Android kB and varies with shared pages, garbage collection and swapping. Compare the same milestones, including one second into each break. One rematch cannot establish a long-term leak trend.

### Fresh world draws and visual checks

With profile build 7, run `python tools/shelf_device.py SERIAL --tag LABEL --check-world` followed by `python tools/shelf_world.py build/LABEL-profile.json`. The first race records Flutter frame timestamps when the world draw counter advances. Summaries separate targets and omit the interval crossing a target change. This measures newly drawn frames at the framework level. Android presentation still includes reused images and cannot establish which draws reached the panel.

Two independent visual passes step one recorded tick per update through tick 1560. They pin detail to L1 and L4 with reuse disabled for matching. Compare the lossless HUD and world captures at ticks 300, 1348, 1400 and 1463. Only the first race supplies timing evidence. Animated decoration and HUD timers may vary with elapsed time.

## Decision

Use one performance controller for all supported phones. Choose what to draw from measured performance in this race. Keep a single art direction and a single competitive simulation. Ship a conservative fallback for missing platform signals. Never use brand, price, model name or operating system version as a speed rating. Use platform capabilities only to choose supported rendering and timing paths.

The A05 and A56 are repeatable test cases. Neither defines a tier. A fast phone under sustained load may need less detail than it did at launch. An unfamiliar phone must work on its first race without a device listing, an account or a benchmark download.

## What we know

- The supplied A56 and A05 results both show 46.296 s for P1 and 47.242 s for P2. YOU follows the local seat. The two result screens agree. This verifies that finish only.
- A56 capture 1280 × 591. A05 capture 1280 × 576 with about 47 black pixels at the left midpoint and rounded inner corners. The visible button is approximately 226 × 61 versus 220 × 59 pixels. Check actual view bounds, OS insets, capture scaling and cutout handling before changing margins. Never hardcode 47 pixels.
- The median RGB in a plain strip near the top of Race Again is (137,250,222) and (137,249,222). The upper-right background averages (1.7,19.7,33.7) and (2,20,34). These files show close colors in sampled areas. They cannot measure panel output or establish a color shift during underwater play.
- The results page uses a Flutter gradient outside SafeArea in shelf_battle_screen.dart. Its color is independent of the underwater render scale. The current Shelf renderer adapts using a 19 ms update threshold and 720/600/480 pixel heights. It can confuse slow CPU work, GPU pressure, deliberate frame pacing and network starvation. The offscreen picture and image allocation per frame also need measurement.
- The A05 delivered 31.93 FPS during 44.67 seconds of measured play. The A56 showed 57.5–59.8 FPS on a lighter run and a 20 FPS window on a heavier one. Different workloads prevent a fair hardware comparison. Use identical replays.

## Implementation order

### 1 · Establish a reproducible baseline

- [ ] Record a seed and accepted input stream for a quiet lap, tight passes, guardian strike, six-ship weapons pileup, finish and immediate rematch. Replay locally without accounts. Use the same camera and tick numbers for visual comparisons. Keep the current renderer as a switchable baseline.
- [ ] Replace the 240-frame mixed log with race-only time windows. Separate loading, countdown, gameplay, results, pauses and resume. Record build and raster p50/p95, actual presentation intervals where available, missed deadlines, frame gaps over 50/100 ms, scene cost, pixel count, memory pressure and quality changes. Use monotonic clocks. Measure CPU and raster separately because they overlap.
- [ ] Record input-to-send, acknowledgement round trip, packet arrival gaps, buffered ticks, catch-up steps and corrections separately. Collect a bounded local summary without credentials. With one cable, save each phone's report by race ID and seat and retrieve them sequentially. Use a short optional overlay for diagnosis, off by default.
- [ ] Run three consecutive laps with recording off. Compare direct drawing with the current offscreen pass and a reduced-resolution pass at the same scene. Identify the dominant cost before selecting a rendering path. Verify actual presentation timing independently of Flutter callbacks.

### 2 · Lock visual and gameplay invariants

- [ ] Centralize color, material, fog, sunlight, grading and HUD tokens. Use a consistent SDR sRGB reference for assets and UI. Audit embedded profiles, channel conversion, alpha blending and renderer differences. Use the same fonts, weights and icons. Preserve accessibility settings.
- [ ] Extend scenery behind system areas where supported. Keep controls and text inside the usable safe rectangle. Inspect cutouts in both landscape rotations, gesture and button navigation, tablets, foldables, narrow screens and larger text. Avoid double insets. Preserve vertical field of view and sufficient forward visibility. Keep HUD and touch coordinates at native layout precision.
- [ ] Capture lossless screenshots from an identical results fixture and identical race ticks. Align on the content rectangle and compare solid swatches away from text and antialiasing. Proposed tolerance is ±3 per 8-bit channel on flat reference patches. Review gradient banding, near-black visibility and silhouette contrast separately. For physical display comparisons use matched brightness and display modes. Never change the user's system settings.
- [ ] Protect race geometry, minimum hazard warning distance, pickups, weapons, guardian tells, ship silhouettes, aiming, hit feedback and critical light contrast at every quality. Verify every tier with the same replay and authoritative event and placement checks. No reduced detail may expose hidden rivals or remove cover.

### 3 · Build a shared runtime controller

Inputs flow from Flutter frame timings and the active view into a pure Dart policy. Optional Android and iOS adapters report supported refresh rates, memory warnings and thermal pressure when available. The renderer consumes an immutable frame policy. The race simulation never reads it. Share the controller across online and offline Shelf play after separate validation. Leave the rest of the game unchanged until it passes.

- [ ] Start an unknown device at balanced detail. Sample representative work during the normal warm-up and first seconds of play. Exclude shader compilation and lifecycle transitions from the sustained estimate, while recording their stalls separately. Cache a conservative last stable starting point locally by renderer version and viewport class. Re-evaluate on rotation, resume, display changes and updates.
- [ ] Prefer sustainable 60 FPS (16.67 ms). Offer a stable 30 FPS (33.33 ms) on constrained hardware. Consider intermediate rates only when measured display pacing supports them, such as 40 on 120 Hz or 45 on 90 Hz. Enable 90/120 only after sustained headroom, platform support and control parity tests. Verify actual presentation cadence. Avoid busy waits or slowing the simulation to cap frames.
- [ ] Use total world pixels and aspect ratio to size the render target. Retain the native HUD. Begin with an 80–85% working budget for each pipeline stage. Evaluate overlapping two-second windows every half second. Lower one relevant cost after two overloaded windows. React immediately to persistent severe stalls or memory warnings. Restore one step only after 10–15 seconds of headroom. Hold changes for several seconds and log the reason. These are tuning hypotheses.
- [ ] If a lower detail step yields no benefit, switch strategy. When minimum detail cannot sustain the selected cadence, lower the target and recalculate thresholds. If 30 remains unsustainable, preserve controls and offline play, report the limitation and avoid promising competitive readiness. Never silently change race speed or drop simulation events.

| Measured problem | First response | Verify |
|---|---|---|
| Raster time or fill cost | Reduce overlapping translucent layers, distant particles, wake samples and light passes. Then reduce world pixel budget in small steps. | Lower raster p95, no flicker or altered lighting cues |
| UI or CPU time | Cull invisible sections earlier, reuse arrays and meshes, simplify distant decoration and avoid per-frame allocation. | Lower UI p95 and fewer garbage collection stalls |
| Memory pressure | Bound texture and mesh residency, discard unused distant caches and stage reloads. | No repeated eviction spikes or increasing rematch memory |
| Sustained heat or power limits | Reduce effects and frame target early when signals are available. Require sustained recovery before raising either. | Stable later laps and fewer quality changes |
| Packet jitter with healthy rendering | Keep graphics stable. Tune jitter buffer, client prediction, reconciliation and resync under P05. | Smaller position corrections and fewer input stalls |
| One-off loading spike | Prewarm common effects and stage uploads. | First-use stall falls without permanent quality loss |

### 4 · Keep competition fair

- [ ] Keep server physics at 60 Hz and inputs independent of rendering. Test steering, release, boost, roll combinations and specials at 15/30/60/90/120 FPS. Measure delays before increasing playback buffering. Predict only reversible local motion. Reconcile to the host and preserve its hits, guardian, rewards and order.
- [ ] Test 40/100/200 ms latency with jitter, packet loss, backgrounding and handoff. Distinguish stale frames from malformed data. Plan authenticated snapshot restore with a bounded grace period. Reject duplicate actions and recover to neutral input. Retain current unranked protections until recovery is proven.

### 5 · Validate and roll out

- [ ] Run policy tests with synthetic slow CPU, slow raster, missing sensors, changing refresh, heat, memory pressure, packet bursts and recovery. Quality must settle without oscillation. Network-only stress must never lower graphics quality.
- [ ] Test by capability class across constrained and fast Android GPUs, several aspect ratios, 60/90/120 Hz displays, older supported iPhones and high-refresh iPhones. Use real hardware for sustained tests. Simulators help check layout. Include hardware slower than the A05 if available. Report untested classes explicitly.
- [ ] Proposed gates after warm-up for three combat laps: at least 95% of presented intervals within 1.25× target, fewer than 1% beyond twice target, investigate every gap above 100 ms, no progressive memory growth, identical authoritative results, no clipped controls or lost tactical cues. Report raw gaps and network stalls separately. Require a longer soak before ranked rollout.
- [ ] Release to the private preview first with Auto, Battery Saver and Quality preferences. All modes retain overload protection. Keep an offline-safe switch to restore the previous renderer, then expand only after identical replay comparisons and two-human internet races pass.

**First implementation milestone** — a replay, per-race diagnostics and matched screenshots. Compare the same scene on both phones before changing thresholds. No per-model configuration or new paid service is needed.
