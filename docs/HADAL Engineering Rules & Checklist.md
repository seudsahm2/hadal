# HADAL: The Trench Protocol — Engineering Rules & Future-Proofing Checklist (v1.0 → v4.0)

> **Purpose:** This is the non-negotiable engineering constitution for *HADAL: The Trench Protocol* (`hadal`). Every phase, PR, shader, Flame component, Riverpod provider, and backend contract MUST pass these rules before being marked complete.
>
> **Core Philosophy:** This is a **120 FPS tactical deep-sea thriller**, not a CRUD app or a toy arcade clone. Every frame, sound, vibration, and architectural boundary must honor both **immediate v1.0 polish** and **v1.5–v4.0 extensibility**.

---

## 1. Frame Budget & 120 FPS Impeller Discipline (8.33ms Budget)

1. **Zero Hot-Loop Allocations:**
   - NEVER allocate `Paint`, `Path`, `Rect`, `Offset`, `Vector2`, `TextPainter`, or closures inside `Component.update(double dt)` or `Component.render(Canvas canvas)`.
   - Pre-allocate `Paint` objects, `Path`s, and scratch `Vector2`s as `final` fields on the component or a shared pool.
2. **Mandatory Object Pooling:**
   - All repeating hazards (`BasaltSpire`, `ThermalVent`, `JellySwarm`, `AetherOreNode`, particles, projectiles) MUST be managed by `TrenchComponentPool` (`ComponentPool` / free-list recycling). No `new` + GC churn during descent.
3. **Precompiled Impeller Shaders Only:**
   - All `.frag` shaders must be declared in `pubspec.yaml` under `flutter: shaders:` and loaded **once** during `HadalGame.onLoad()` via `FragmentProgram.fromAsset(...)`. Never load or compile shaders mid-match.
4. **Widget Tree Isolation:**
   - NEVER drive 60–120 Hz position/physics updates through `setState` or `ref.watch` on the root game widget.
   - Flame owns the 120 Hz simulation loop. `flutter_riverpod` HUD overlays subscribe to **throttled or discrete** state changes (e.g., Hull PSI integer %, Capacitor bar count, cooldowns, match phase) via `.select(...)` so only the affected HUD badge rebuilds.
5. **Texture Atlas & Vector Efficiency:**
   - Pack UI/hazard sprites into TexturePacker atlases (`Flame.images`) to minimize GPU draw calls, or use lightweight cached `Picture`/Rive/shader primitives.

---

## 2. Determinism & Multiplayer-Safe Simulation

1. **Pure Simulation vs. Presentation Separation:**
   - Core physics, RNG, collision outcomes, and match state transitions must be deterministic and testable in pure Dart without requiring a GPU/window where possible.
2. **Authoritative Seeded RNG:**
   - All procedural trench generation MUST use `DeterministicRng(seed)` (`dart:math` `Random(seed)`).
   - **Never** call `Random()` (unseeded) or `DateTime.now()` inside trench generation, hazard timing, or AI decision-making that affects lockstep/replay determinism.
3. **Fixed-Step / Clamped `dt`:**
   - Clamp frame `dt` (`dt.clamp(0.0, 0.05)`) before stepping physics so app-switching or OS hiccups never tunnel a pod through basalt spires.
4. **Versioned Network & Replay Contracts:**
   - Every `DuelPacket` and saved replay/ghost structure includes a `schemaVersion` field (`int`) so v1.5 Replays and v2.0 Co-Op packets remain backward-compatible.

---

## 3. Future-Proofing Hooks (v1.5 → v4.0)

Design every v1.0 abstraction so future expansions plug in without rewriting the engine:

| Future Version | Upcoming Feature | Required v1.0 Architectural Hook |
|---|---|---|
| **v1.5 — The Blackbox Update** | 15s Replay Blackbox Theater, Private Rooms, Cryo Freeze & Gravity Well modules | Record lightweight `(tick, inputEvent, sabotageEvent)` ring-buffer during matches; keep `SabotageModule` data-driven via enum/registry rather than hardcoded `switch` sprawl. |
| **v2.0 — Sunken Sanctum** | 2-Player Co-Op ("Dual Tether"), acoustic rhythm gates, module perk crafting | Abstract `MatchMode` (`soloCampaign`, `rankedDuel`, `coopTether`); decouple `TrenchWorld` from assuming player 1 & 2 are always adversaries; design `PodLoadout` with extensible `perks` list. |
| **v3.0 — Leviathan Awakening** | 3-Way Split-Screen ("Leviathan Pursuit"), Dynamic Gravity Inversion Zones | Never hardcode "exactly 2 viewports" in `TrenchWorld`—parameterize `List<ViewportSlot>` and `gravityDirection` (`+1.0` down / `-1.0` inverted) on `BathyspherePod` and `TrenchWorld`. |
| **v4.0 — The Core Singularity** | Trench Architect (custom level JSON/seed), Quantum phase-shift hulls | Separate level definition (`TrenchBlueprint` / `CampaignLevel`) from `SeededTrenchGenerator`; represent hull abilities via `PodHullStats` (including `canPhaseShift` capability flag). |

---

## 4. Diegetic UI, Audio & Game-Feel ("Zero Toy Feel")

1. **Diegetic Naming Everywhere:**
   - Never label stats "HP", "Mana", or "Cards" in player-facing UI. Always use **Hull Integrity (PSI)**, **Reactor Capacitor**, **Acoustic & Seismic Countermeasures**, **Aether-Shards**, and **Transmission Relay**.
2. **Visual & Audio Coherence:**
   - Palette strictly adheres to `HadalColors` defined in `docs/VISUAL_DESIGN_BIBLE.md` (Abyssal Void `#04070B`, Foreground Basalt `#0A1118`, Sonar Gold `#F5B041`, Aether-Ore Emerald `#10B981`, Thermal/Breach Crimson `#EF4444`).
   - Every physical impact, Graze Bonus, Sonar Ping, and Fault Line bend must pair **visual feedback + preloaded `AudioPool` SFX + `HapticManager` pulse** (respecting user mute/haptic preferences).
3. **Readable Contrast Under Darkness:**
   - Hazards must remain silhouette-legible inside the spotlight cone and unmistakably highlighted during Sonar Ping reveals. Real rocks cast faint spotlight shadows; `Phantom Echo` fakes do not.

---

## 5. Security, Privacy & Monetization Integrity

1. **No Secrets in Client Code:**
   - Only public anon keys / public SDK keys belong in client config; service-role keys, webhook secrets, and ELO mutation logic live exclusively in Supabase Edge Functions.
2. **Server-Authoritative Ranked Integrity:**
   - `mapSeed` for 1v1 Ranked Duels is generated server-side in `matchmake-elo`. Post-match ELO and Aether-Shard grants are validated server-side with rate limits on disconnect wins.
3. **Consent Before Ads:**
   - Google UMP (`ConsentInformation`) MUST resolve before initializing `google_mobile_ads`.
   - **Ad-Free Relay License** (`hadal_no_ads_license`) must immediately suppress all interstitials everywhere.

---

## 6. Mandatory Per-Phase Verification Gate

Before marking **any** phase `[x] Completed` in `docs/IMPLEMENTATION_PLAN_V1.md`, execute all 5 checks:

- [ ] **1. Static Analysis:** `flutter analyze` passes with **0 errors and 0 warnings**.
- [ ] **2. Automated Tests:** `flutter test` passes all unit, determinism, and widget tests.
- [ ] **3. Live Device / Emulator Run:** `flutter run` boots cleanly and every item in the phase's *Step-by-Step Verification Checklist* is manually verified.
- [ ] **4. Performance Sanity:** No visible GC stutter, shader hitch, or excessive widget rebuilds during gameplay.
- [ ] **5. Future-Proofing Audit:** New code respects pure simulation separation, extensible `MatchMode`/`PodHullStats`/`SabotageModule` contracts, and clean feature-first boundaries.