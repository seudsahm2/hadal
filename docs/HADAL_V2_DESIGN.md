# HADAL v2 — "THE LANTERN" · Master Design Document

> **Status:** Source of truth for v2. Supersedes `GAME_STORY_AND_MECHANICS.md`, the split-screen sections of
> `VISUAL_DESIGN_BIBLE.md`, and the v1 balance tables. v1 docs remain for history only.
>
> **One-line pitch:** *A 60-second, 4-pod race down a living ocean trench, where the winner gets back
> something the sea stole — and every rival in the dark might be the echo of someone who never came home.*

---

## 0. Why v1 failed, and the rules v2 obeys

| v1 problem (observed in code & playtest) | v2 rule |
|---|---|
| The player's only verb was "steer left/right in a corridor". | **Five verbs, all skill-expressive:** steer with momentum, draft, boost, bump, fire. |
| Two players in two separate copies of the trench, never touching. Winner decided by a formula. | **One shared trench.** Rivals are physically present. **First to the Lantern wins.** You can see who's winning at every moment. |
| Split screen halved the playfield and asked a reflex player to watch a game they cannot touch. | **Single full-screen camera.** Rival information lives in a slim depth-race rail on the side of the screen. |
| 82% darkness hid all content; the world was flat polygons and circles. | **Light is the brand.** Bioluminescence, light shafts, depth color grading, everything glows. Darkness is only used as a mood gradient, never as a blindfold. |
| Real-time matchmaking with no players = empty queue. Each phone decided its own winner. | **Echo racing (async ghosts) first.** Real-time friend rooms come later, and results are verified server-side. |
| Lore delivered as 15 static logs in a menu. | **Story is the reward for racing:** each race win unlocks the next Signal fragment; ranks unlock chapters with a cliffhanger. |
| Everything simulated twice and HUD rebuilt every frame (battery). | **One deterministic fixed-step simulation**, one world, HUD notified ≤ 10 Hz, art baked once into cached pictures. |

---

## 1. The Story — "The Lantern" (Season 1)

### 1.1 The world in one paragraph
**2091.** The coasts are gone. Forty thousand people lived on **Meridian**, a floating city anchored over the
Mariana Trench. At **03:17 on the 9th of March**, Meridian was not sunk. It was **pulled down** whole, in eleven
seconds. The sea was flat calm. When the rescue divers reached the anchor cables, they had been cut — **from below.**
No wreckage was ever found. No bodies. Nothing.

Forty days later, every radio in the rescue flotilla started playing the same thing: **the voices of Meridian.**
Ordinary conversations from that night — a mother calling a kid to bed, a bartender closing up, a boy telling his
sister he'd see her tomorrow. They call it **the Signal.**

### 1.2 The rules of the deep (the lore *is* the game design)
| Lore truth | What it means in the game |
|---|---|
| **The Shift.** Every night at 03:17 the trench walls grind into a new shape. | **Daily Shift:** one new seeded trench per day, the same for every player on Earth. Daily leaderboard. |
| **The Lantern.** At the bottom of the trench burns a light the size of a cathedral. | The finish line. Every race ends with you touching (or missing) the Lantern. |
| **The Return.** The first pod to touch the Lantern during a Shift receives a *Return* — something of Meridian floats up. Objects at first: a child's shoe, a wedding ring, a music box still playing. Then, on Day 112, a pilot touched the Lantern and **her husband surfaced next to her pod. Alive. Unaged.** He said it had only been a moment. | Why everyone races, and why **only first place matters.** Winning a race unlocks the next Signal fragment. |
| **The Descent.** After Day 112, thousands dove. Hundreds died. The survivors' raft-city — **the Wake** — turned it into a sanctioned race, run by the **Tidewardens**, who build pods from Meridian's salvage. | Why there are rules, licenses, ranks, and four pods per race. |
| **Echoes.** The trench remembers every pilot who descends. In the dark you will race beside **Echoes** — perfect copies of real pilots' dives, even pilots long dead. *Echoes don't know they're echoes.* | **Asynchronous multiplayer made diegetic.** The rivals in a race are recordings of real players (ghosts). No empty queues, ever. |
| **Lumen.** Light shed by the Lantern crystallizes on the trench walls as glowing crystal. | Soft currency and boost fuel. Grazing crystal at speed charges your boost. |

### 1.3 The pilots (launch roster)
Every pilot has a **reason**, a **secret** and a **signature trait**. Players pick a pilot, not a stat block.

| Pilot | Pod (art) | Why they race | Secret (revealed in story) | Signature trait |
|---|---|---|---|---|
| **NAMI KADE**, 19 — youngest licensed pilot in the Wake. Fearless, funny, broke. | **Kestrel** (`pod_vespera_dart.png`) — light, agile | She was on the last ferry out that night. Her brother **Joren** gave her his seat. | Joren's voice is on the Signal, and he's talking *to her* — about things that happened **after** the Pull. | **Undertow** — drafting charges boost **2× faster**. Lateral thrust +12%. |
| **OZIAS BRANDT**, 54 — ex-Tidewarden cable chief. A wall of a man. | **Bastion** (`pod_aegis_bastion.png`) — heavy, armored | His daughter **Ida** was on Meridian. | He was on duty during the Pull. He saw the cables cut from below — and was **ordered to say nothing.** | **Breakwater** — mass 1.6×: wins every bump. Stuns last 30% shorter. |
| **DR. ILSE VARGA**, 41 — the acoustician who first decoded the Signal. | **Specter** (`pod_specter_mk4.png`) — sensor-heavy | Not for a Return. **For an answer.** | She hasn't slept in 200 days. The Signal plays in her dreams, and in the dreams **it asks her questions.** | **Resonance** — sees the contents of supply caches; ink clouds don't blind her. |
| **WICK** — age unknown. Unlocked in Chapter 4. | **Lanternfish** (gold-lit Kestrel variant) | Nobody knows. Wick has no record, no face, and speaks Meridian street slang that's six months out of date. | **Wick is a Return** — the first person the Lantern sent back who *chose* to dive again. | **Afterglow** — boost lasts 30% longer. |

**Antagonist — COMMODORE ADAIRA SOLL**, head of the Tidewardens. Controls the licenses, takes a tithe of every Return.
Calm, reasonable, terrifying. She calls the Echoes "recordings". She knows they're not.

### 1.4 Season 1 arc — five chapters, each ends on a hook
Chapters unlock by **Depth Rank** (see §4). Each chapter = a short illustrated cold-open (3–5 panels of text over the
pilot's art and the live trench background) + 6 Signal fragments unlocked by winning races.

| # | Chapter | Unlocks at | The hook |
|---|---|---|---|
| 1 | **The Shift** | Rank 0 | Nami's first licensed race. Halfway down, an Echo pod pulls alongside hers. Its hull carries Meridian ferry markings. Its callsign is **JOREN.** |
| 2 | **What Comes Back** | 150 | Ozias wins a Return: **Ida surfaces.** She's perfect. She's fine. But at night she hums a melody nobody taught her — and Varga recognizes it: **it's the carrier wave of the Signal.** |
| 3 | **Echoes Don't Know** | 400 | Varga proves the Echoes aren't recordings: they make choices the real pilots never made. **The trench isn't remembering us. It's practising being us.** |
| 4 | **The Tithe** | 750 | Wick appears. Soll's deal is exposed: the Tidewardens *feed* the Lantern racers — every race teaches it — and in exchange it sends people back. |
| 5 | **Lure** | 1200 | Nami touches the Lantern and sees through it: **Meridian, intact, lit, forty thousand people standing in the streets looking up.** Joren waves. Varga's voice on the radio: *"Nami — anglerfish. The light is a lure. It's not keeping them. It's learning how to be them. And when it's finished learning…"* — **"…it's coming up."** *(Season 2: "The Rising".)* |

### 1.5 Signal fragments (Season 1, first 18 — one unlocked per race win)
Short, specific, human. Each one asks a question the next one half-answers.

1. **[03:16:52] MERIDIAN · HARBOR BAR** — "Last call, folks. Sea's flat as glass tonight. Never seen it this flat."
2. **[03:17:01] JOREN KADE → FERRY 7** — "Nami. You've got my seat, don't argue. I'll get the morning boat. See you tomorrow."
3. **[03:17:04] UNKNOWN CHILD** — "Mama, why is the water going down instead of up?"
4. **[03:17:06] ANCHOR CONTROL** — "Tension on cables four through nine — that's not possible, the load's pulling *downward*—"
5. **[03:17:09] T. BRANDT, CABLE CREW** — "Chief, they're being cut. Something is cutting them from underneath."
6. **[DAY 41] SIGNAL · FIRST CONTACT** — (laughter) "—so I told him, keep the change. Anyway. Goodnight, everyone."
7. **[DAY 63] TIDEWARDEN LOG** — "Divers report the trench geometry changed overnight. Third time this week. Same minute every time: 03:17."
8. **[DAY 112] RETURN LOG · PILOT ESME ROW** — "He's breathing. He's *warm*. He asked me why I'm crying. He says it's still the 9th."
9. **[DAY 140] DR. VARGA, PRIVATE** — "The Signal has a carrier wave under the voices. 19 hertz. It isn't broadcasting. It's *listening.*"
10. **[DAY 151] ECHO TELEMETRY** — "Echo of pilot Hale, deceased Day 98, took the left channel today. Hale always took the right."
11. **[DAY 166] JOREN KADE → ???** — "Nami, I saw your pod today. Kestrel's a good name. Don't come down here."
12. **[DAY 166] NAMI KADE (reply, unsent)** — "You can't have seen it. I named it yesterday."
13. **[DAY 170] IDA BRANDT, HUMMING** — (eleven seconds of a melody. Varga's note: *identical to carrier wave.*)
14. **[DAY 181] COMMODORE SOLL → COUNCIL** — "We will continue to call them recordings. Panic is a bigger killer than the trench."
15. **[DAY 190] WICK** — "Y'all still drinking at the Harbor? Tell Marta I owe her. … Why's everyone looking at me like that?"
16. **[DAY 203] TIDEWARDEN LEDGER** — "Tithe received: 1 Return (male, 30s). Paid: 214 race-hours of pilot telemetry."
17. **[DAY 214] DR. VARGA** — "The Lantern isn't a light. It's the lure on the end of something very, very large."
18. **[DAY 220] JOREN KADE** — "It's warm down here, Nami. Everyone's here. It's learning our names. It wants to learn yours."

---

## 2. The Race — core gameplay

### 2.1 Format
- **4 pods** dive one shared, seeded trench. **Race length 24,000 px** (displayed as **6,200 m → 11,000 m**).
  Target race time **55–65 s.**
- Three depth zones with distinct palettes: **Twilight** (teal, light shafts) → **Midnight** (indigo, jellies) →
  **Abyss** (violet-black, Lumen crystals, the Lantern's gold glow growing below).
- **Finish:** the first pod to cross the Lantern line wins the Return. Places 2–4 are recorded by finish time.
- **Countdown 3-2-1-DIVE.** A perfectly timed boost press at "DIVE" grants a **Launch Boost** (skill moment #1).

### 2.2 Controls (one thumb steers, one thumb acts)
- **Steer:** touch anywhere on the left 60% of the screen and drag horizontally. The pod's lateral thrust follows
  the drag offset from where you touched down (a floating virtual stick, no visible joystick). Pod banks into turns.
- **BOOST** button (bottom right, big) — spends 1 of 3 boost charges.
- **ITEM** button (above boost) — fires the held item. Shows the item icon.
- Haptics on every impact, graze and item hit.

### 2.3 Physics (fixed step 1/60 s, deterministic)
| Constant | Value |
|---|---|
| Cruise descent speed | **430 px/s** |
| Boost descent speed | **×1.55** for **1.2 s** per charge |
| Draft bonus | **+14%** descent speed after **0.25 s** in a wake |
| Descent acceleration toward target | **520 px/s²** (recovery after a hit takes ~0.7 s) |
| Lateral max speed / acceleration / damping | **310 px/s** / **2,300 px/s²** / **7.0 /s** |
| Pod collision body | circle **r = 15** (×2 along the hull, ±20 px) |
| Wall scrape | descent speed **×0.62**, lateral bounce **×0.45**, sparks |
| Pillar head-on | descent speed **×0.30**, stun **0.35 s** |
| Pod-pod bump | elastic lateral impulse weighted by mass (Kestrel 1.0, Specter 1.1, Bastion 1.6) |

### 2.4 Skill systems
- **Drafting (the Wake):** being **40–220 px behind** another pod and within **±30 px laterally** puts you in its
  wake → +14% speed and **+0.30 boost/s**. Encourages tailing, then slingshotting past. Visible as a bubbling
  wake trail that brightens when you're in it.
- **Lumen grazing:** Lumen crystals grow out of the walls and pillars. Passing within **26 px** of a crystal without
  touching rock = **Graze** → **+0.34 boost**, +3 Lumen, gold spark burst, haptic tick.
- **Boost meter:** 3 charges, filled by draft, grazes, and **near-misses** (passing a rock within 10 px: +0.12).
- **Route splits:** rock **islands** split the trench into a short, narrow channel (crystal-rich, risky) and a wide, safe
  channel. Readable 1.5 screens ahead.

### 2.5 Items — SUPERSEDED by the combat rulebook (see §8 V2-2b and `DescentTuning`)

_Original v2.0 table kept for history:_
Item odds depend on **current place** (catch-up without rubber-banding the physics).

| Item | What it does | Counterplay | Odds 1st / 2nd / 3rd / 4th |
|---|---|---|---|
| **Leech Mine** | Dropped behind you. Contact: stun **0.8 s**, speed ×0.35. Arms after 0.4 s. | Steer around; it pulses red. | 50 / 30 / 15 / 10 |
| **Ink Bloom** | Dropped behind: cloud **r = 70** for **6 s**. Inside: speed ×0.78, player view inked for 1.4 s. | Boost through it (boost ignores the slow). | 35 / 30 / 15 / 10 |
| **Harpoon** | Fired at the nearest pod ahead; homes laterally (turn 2.6 rad/s), speed 900 px/s, lives 2.5 s. Hit: stun **0.9 s**. | A sharp late lateral move breaks the lock. | 15 / 35 / 35 / 30 |
| **Surge** | Instantly fills all 3 boost charges. | — | 0 / 5 / 20 / 25 |
| **Rockfall** | Targets **the leader**: after a 1.0 s red warning, two boulders drop **360 px ahead** of them. | Read the warning, change lane. | 0 / 0 / 15 / 25 |

### 2.6 Hazards
- **Glass jellies:** drift on slow sine paths; touching one = shock: stun **0.4 s**, speed ×0.7.
- **Thermal vents:** wall fissures that pulse (1.0 s glowing warning → 1.1 s jet). The jet pushes pods sideways
  (420 px/s) and slows them. Timing a pass is a skill check.
- **Pillars & islands:** jagged rock spires (head-on hits hurt; scrapes cost speed).

### 2.7 Rivals (Echoes)
- **v2.0 (this build):** rivals are AI "Echoes" with 3 skill tiers and named callsigns. Light rubber band
  (±4% target speed) keeps races close without being felt.
- **v2.1:** every race the player finishes is recorded as an **Echo file** (seed, pilot, input stream,
  positions at 10 Hz, item events; ~6 KB) and uploaded. Matchmaking picks 3 real Echoes of similar rank for
  the same seed. Hitting an Echo with an item adds penalty seconds to its recorded time and staggers it visually
  (it snaps back to its line, as Real Racing 3 does). The server re-simulates submitted runs to reject cheats.
- **v2.3:** real-time 4-pod **Friend Rooms** (room code) using the same deterministic sim, with input-only
  packets and server-verified results.

---

## 3. Modes

| Mode | Description | Ships in |
|---|---|---|
| **Descent** | Quick race vs 3 Echoes on a fresh seed. Ranked (Depth Rank). | v2.0 |
| **Daily Shift** | Today's trench (seed = date). Same for everyone. 3 free attempts/day, +1 per rewarded ad. Best time on a global board. Shareable result card. | v2.0 (local board), v2.1 (global) |
| **Story** | Chapter cold-opens + the Signal archive. | v2.0 |
| **Challenge Link** | Send your Echo to a friend: "Beat my dive". | v2.1 |
| **Friend Rooms** | Real-time 4-pod private races. | v2.3 |

---

## 4. Progression & economy
- **Depth Rank** (trophy road): 1st +30, 2nd +14, 3rd −4, 4th −10. No losses below 300. Daily Shift doesn't move rank.
  Ranks: Licensed 0 → Diver 150 → Deepwalker 400 → Trench Ace 750 → Lantern Seeker 1200 → Abyssal 1800.
  Chapters 1–5 unlock at the first five thresholds; Wick unlocks at Trench Ace.
- **Echo difficulty** scales with rank: rank < 60 → tiers 1/1/2, < 150 → 1/2/2, < 400 → 2/2/2, < 750 → 2/2/3,
  < 1200 → 2/3/3, then 3/3/3. Daily Shift always uses 2/2/3.
- **Lumen** (soft currency): 1st 60, 2nd 40, 3rd 25, 4th 15, + crystals grazed (3 each). Spent on pilots,
  pod liveries, wake trails, Lantern-touch effects. **Cosmetic or side-grade only.** No pay-to-win.
- **Signal fragments:** each 1st place unlocks the next fragment in the current chapter.
- **Session hook:** finishing any race shows the next fragment's timestamp and caller, blurred: *"[DAY 166] JOREN
  KADE → ???"* — **win to decode.**

## 5. Monetization (respectful, evidence-based)
- **Rewarded ads only for things the player asks for:** ×2 Lumen after a race, +1 Daily Shift attempt, decode a
  fragment early (once per day).
- **Interstitials:** max one per 3 races, never before the first 5 races of a player's life, never after a win
  (don't punish the high).
- **IAP:** Ad-free (one-time), **Season Pass** (cosmetic track + Wick early), Lumen packs.

---

## 6. Art direction — "Bioluminescent Noir"

**Rule: the world is dark, but everything you need glows.**

| Element | Treatment |
|---|---|
| Water | Vertical gradient that **shifts with depth zone**: Twilight `#0B3A4A → #062431`, Midnight `#0A1B3D → #050D22`, Abyss `#120A26 → #04030A`. God-rays in Twilight. Marine snow everywhere (slow drifting particles). |
| Trench walls | Jagged noise-driven silhouettes, **baked once per 600 px chunk into a `ui.Picture`**: deep fill gradient, inner strata lines, a cool **rim light** along the edge, scattered glowing lichen dots. Two **parallax** wall layers behind (0.35× and 0.6×). |
| Lumen crystals | Faceted emerald/teal shards with an additive glow halo; flare gold when grazed. |
| Pods | Existing painted PNGs (downscaled at load). Warm headlight cone (additive), engine glow, bubbling wake trail, bank-angle tilt. |
| Jellies | Procedural translucent bells (gradient dome + rim + 6 animated tentacles), pink/cyan glow, gentle pulse. |
| Vents | Orange-red fissure glow, heat-shimmer warning, then a particle jet. |
| Items | Leech Mine (red pulsing sphere with spikes), Ink Bloom (indigo volumetric cloud), Harpoon (gold bolt with trail), Rockfall (red warning zone, falling boulders). |
| The Lantern | A massive gold-white radial bloom rising from the bottom of the trench during the last 3,000 px, with rotating rings. |
| Juice | Screen shake on impacts, 60 ms hit-stop on stuns, camera look-ahead increases with speed, speed lines while boosting, chromatic ink vignette. |
| Typography | Rajdhani (display), JetBrains Mono (numbers) — kept from v1. |

**Performance contract:** 60 FPS on mid-range Android (120 FPS optional). One world, one camera. All static art
baked to `Picture`/`Image` at load. Particles in fixed-size pools. No allocation in the hot loop. HUD fed through
`ValueNotifier`s throttled to 10 Hz. Simulation pauses when the app is backgrounded. Large source PNGs decoded at
the size they are drawn (≤ 256 px wide).

---

## 7. Architecture (v2)

```
lib/features/descent/
  sim/                       # Pure Dart. No Flutter imports. Deterministic. Unit-testable. Server-reusable.
    descent_rng.dart         # xorshift32 PRNG (portable to Deno/TS for server verification)
    descent_tuning.dart      # every number in §2 lives here
    trench_track.dart        # seeded track: wall profile, islands, crystals, caches, jellies, vents
    racer.dart               # per-pod state + pilot stats
    race_sim.dart            # fixed-step world: physics, drafting, items, hazards, events
    bot_pilot.dart           # Echo AI (3 tiers)
    race_events.dart         # one-shot events the renderer turns into sound/particles/haptics
  render/                    # Flame. Reads sim state, never mutates it.
    descent_game.dart        # FlameGame: fixed-step accumulator, camera, input bridge
    procedural_art.dart      # bakes glow sprites, jelly frames, wall chunk pictures
    layers/…                 # background, walls, entities, pods, fx
  story/                     # pilots, chapters, fragments (data)
  progress/                  # DescentProgress (rank, lumen, fragments, daily best) on Hive
  ui/                        # home, pilot select, race HUD, results, story screens
```

**Determinism contract:** the sim only uses `DescentRng`, fixed `dt = 1/60`, and no `DateTime`/unseeded random.
Given `(seed, pilots, input streams)` it produces identical results — the basis for Echo files, the Daily
Shift, and server verification.

---

## 8. Build phases

| Phase | Deliverable | Done when |
|---|---|---|
| **V2-1 Core race** | Sim + track gen + physics + drafting + boost + bots + items + hazards + full-screen renderer + HUD + results + new home. | A 60 s race vs 3 bots is fun on a phone; testers press "again" unprompted. |
| **V2-2a Living Ocean (world art)** | Painted assets wired in; seamless basalt texture on walls/islands/pillars (no line art); water volume (backdrop, fog, light shafts); Lumen crystal / supply cache / glass jelly / thermal vent sprites; swaying bioluminescent kelp reefs that push aside as pods pass; background whales, sharks, oarfish, squid, anglerfish per depth zone. | Screenshot reads as a real deep-sea trench. |
| **V2-2b Combat & ecosystem (DONE 2026-12-01)** | 8 weapons per the combat rulebook — Cavitation Torpedo (nose-aimed straight shot), Hydro-Shock Nova (360° short pulse), Abyssal Rail-Lance (charge → piercing beam, passes through jellies), Depth-Charge Fusion Shell (splash, self-hit point-blank), Trench-Bouncer Flak (bounces off walls/islands/pillars), Vortex Tow-Harpoon (yank target back, slingshot shooter, steering lock), Bioluminescent Swarm (5 seeking bolts, stacking stagger), Cryo Wake Cutter (side beams). Odds by place (leaders: Nova/Cutter/Flak; back: Lance/Harpoon/Fusion). Ecosystem: electric eel & stingray patrols (contact = EMP stun + boost drain, close pass = graze boost), kelp reefs (drag, break seeking locks), spore-urchins (burst into blinding spore clouds when shot, blasted or hit by vent jets), siphonophore current ribbons (slipstream + boost charge), kinetic shots and blasts clear jellies for 6 s, boosting punches through vent jets. Old items (Leech Mine, Ink Bloom, Surge, Rockfall) retired. | Every hit is readable and satisfying. |
| **V2-2c Ships & skills** | Distinct hull per pilot with an active signature skill (charged by racing), opponent ships visibly different. Needs ship art (see §9). | Each rival plays differently. |
| **V2-2d Clarity & UI** | Non-template UI redesign; unmistakable goal (Lantern distance bar, gap to leader, first-race briefing); dramatic Start gate (Tidewarden launch rig) and Finish (the Lantern chamber). | A new player explains the goal after 1 race. |
| **V2-2e Story & progression** | (shipped in V2-1) Pilot select, Depth Rank, Lumen, chapter cold-opens, Signal archive, Daily Shift (local). | A new player gets a chapter hook within 3 races. |
| **V2-3 Art & juice pass** | Parallax depth, god-rays, Lantern finale, vent jets, polish all FX, audio remix, haptics tuning. | Screenshot looks like the key art. |
| **V2-4 Echo network** | Echo recording/upload, Supabase storage + matchmaking by rank+seed, server verification, global Daily board. | Real players' Echoes appear in races. |
| **V2-5 Monetization** | Rewarded/interstitial rules from §5, Season Pass, store. | — |
| **V2-6 Friend Rooms** | Real-time 4-pod rooms. | — |
| **V2-7 Retire v1** | Delete the split-screen engine, old HUD, old campaign. | Repo has one game. |

---

## 9. Playtest #1 feedback (2026-12-01) and art pipeline

**Kept:** steering feel (responsive, tight) and difficulty (wins sometimes, mostly 2nd/3rd).
**Must fix:** line-art rocks, plain hulls, template-looking UI, unclear goal, trench not reading as water,
weak shooting, plain start/finish, no ocean life → phases V2-2a–d above.

**Art pipeline:** raw generated images go to `art_source/` (not bundled). `tools/process_art.py` keys out
black backgrounds into alpha, trims, downsizes to draw size, makes the rock texture seamless, and writes the
named PNGs into `assets/images/`.

| Source | Asset | Use |
|---|---|---|
| photo_20 | `rock_basalt_tile.png` | Seamless texture: walls, islands, pillars |
| photo_16 | `bg_trench_backdrop.png` | Far backdrop (slow parallax) |
| photo_17 | `lumen_crystal.png` | Lumen crystals |
| photo_21 | `supply_cache.png` | Item caches |
| photo_18 | `glass_jelly.png` | Jelly hazard |
| photo_19 | `thermal_vent.png` | Vent jet |
| photo_3 | `ent_bioluminescent_kelp.png` | Swaying reefs |
| photo_1 / photo_2 | `ent_electric_stingray.png` / `ent_electric_gulper.png` | Patrol hazards (V2-2b) |
| photo_4, 9 / 5 / 6 / 7 / 8 | `bg_sperm_whale(_b).png` / `bg_abyssal_anglerfish.png` / `bg_colossal_squid.png` / `bg_giant_oarfish.png` / `bg_hammerhead_shark.png` | Background fauna |
| photo_10 / 11 / 12 / 13 / 14 / 15 | `fx_beam` / `fx_fan_bolts` / `fx_tether_harpoon` / `fx_flame_shell` / `fx_lightning_bolt` / `fx_shock_ring` | Weapon FX (V2-2b) |

**Still needed from the artist:** Lanternfish pod (Wick), vampire squid, 3–4 extra rival hull designs (top-down,
nose pointing down, black background), Start gate (Tidewarden launch rig), Finish (Lantern chamber).

---

## 10. Career & Garage (V2-3, built 2026-12-01)

Inspired by the progression loop of top kart racers (playtest #2 reference), re-themed for Hadal.

**Ships ≠ pilots.** Ships (Kestrel, Bastion, Specter, Mako, Wraith, Lanternfish) carry four upgradeable stats —
Acceleration, Top Speed, Handling, Strength — 5 levels each, paid in Lumen. When all four are maxed the hull can be
**Reforged** into the next **pressure class**: 3,000 m → 6,000 m → 9,000 m → HADAL (11,000 m). Class raises every
stat's base (`ShipLoadout`). Mako / Wraith / Lanternfish are won from career bosses; Specter is bought.

**Pilots** bring a charged **Special** (fills in ~22 s, faster with grazes and hits):
Nami — Riptide (1.6 s rocket, stun-immune, phases through rivals) · Ozias — Breakwater (4 s ram-shield, bumps stun) ·
Varga — Resonance (destroys incoming shots, clears jellies/spores, steals boost, cloaks from homing) · Wick — Afterglow
(blinds nearby rivals 2 s, +1 boost). Varga unlocks at 20 career stars, Wick for 120 Pearls.

**Career:** 5 series × 8 events (Twilight Run, Midnight Gauntlet, Abyss Circuit, Hadal Trials, The Lantern Cup),
unlocked at 0/14/32/52/75 stars. Each series runs at a pressure class, so upgrading matters. Event formats:
Race, Echo Trail (follow the pacing Echo, collect orbs), Target Range (45 s, shoot drone-mines), Pressure Collapse
(last pod eliminated at 15 s then every 12 s), Time Trial, Boss Duel (win the boss's ship). 3 stars per event, stars
calibrated by `test/descent_career_test.dart`. Results → CONTINUE goes straight to the next event.

**Economy:** Lumen (soft, from racing) and Pearls (premium: achievements, gift, store). Arsenal: Torpedo, Nova, Flak,
Swarm free; Fusion 600 L, Tow-Harpoon 900 L, Cryo 1,400 L, Rail-Lance 40 P. Supply caches only roll unlocked weapons
for the player. 18 achievements pay Pearls. 7-day Daily Dive Gift. Store: Premium (no ads + 300 Pearls), Pearl packs,
Lumen packs (RevenueCat). Deliberately **no ticket/energy gate** — play is never blocked.

**Art still needed:** dedicated hulls for Mako / Wraith / Lanternfish (currently tinted variants), a pearl icon,
series cover art, Start gate & Lantern finish chamber.
