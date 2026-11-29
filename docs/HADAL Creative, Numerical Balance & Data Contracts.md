# HADAL: Creative, Numerical Balance & Data Contracts (v1.0)

## 1. Core Physics & Combat Constants (Logical 390x844 Viewport Baseline)
All speeds scale proportionally to viewport width/height and multiply by `dt` (delta-time in seconds).

- **Pod Dimensions & Hitbox:**
  - Visual Size: `42.0 x 76.0` logical px
  - Forgiving Core Hitbox (Capsule): `26.0 x 56.0` logical px (prevents frustrating edge-clip deaths)
- **Descent & Steering Physics:**
  - Base Descent Speed: `260.0 px/s` (scales up to `440.0 px/s` at 11,000m depth)
  - Dive Boost Speed Multiplier: `1.45x` (drains 4% Reactor Capacitor/sec while held)
  - Dive Brake Speed Multiplier: `0.62x` (used to dodge EMP Depth Charges)
  - Horizontal Max Thrust Speed: `340.0 px/s`
  - Horizontal Acceleration / Water Drag: `1450.0 px/s²` acceleration, `0.88` damping factor
  - Max Bank Angle: `±24 degrees` (`0.42 rad`) proportional to horizontal velocity
- **Hull PSI & Damage Values:**
  - Starting Hull PSI: `100.0` (100%)
  - Basalt Spire Scrape (glancing side contact): `-12.0 PSI` + `0.35s` knockback impulse + `0.6s` invulnerability frames
  - Basalt Spire Head-On Impact: `-28.0 PSI`
  - Thermal Vent Plume Contact: `-18.0 PSI/sec` (continuous while inside plume)
  - Bioluminescent Jelly-Swarm Contact: `-5.0 PSI` + `45%` horizontal thrust slow for `2.5s` (cleared instantly if Sonar Ping fires)
  - EMP Depth Charge Detonation: `-22.0 PSI` + `1.5s` thruster disable
- **Sonar Ping & Reactor Capacitor:**
  - Reactor Capacitor Max: `100.0` units (`33.3` = 1 Bar, `66.6` = 2 Bars, `100.0` = 3 Bars)
  - Passive Reactor Trickle: `+2.5 units/sec`
  - Direct Aether-Ore Collection: `+14.0 units` + `+25 Score`
  - Aether-Ore "Graze" (passing within `28.0 px` of node without colliding): `+28.0 units` + `+60 Score` + golden spark burst
  - Sonar Ping Cooldown: `5.5 seconds`
  - Sonar Ping Reveal Radius & Duration: Expands to `320.0 px` over `0.8s`; wireframe rock/ore outlines remain visible for `3.0s` (also reveals player position to opponent for `2.5s`)
- **Simultaneous Breach Tie-Breaker:**
  - Trigger Window: Both pods reach `<= 0.0 PSI` within `200ms`
  - Resolution State: Both pods restore to `1.0 PSI`, Tectonic Fault Line dissolves into a shared `180.0 px` wide central chasm, first to survive `15.0 seconds` (or last pod intact) wins.

---

## 2. Playable Pod Hull Archetypes (3 Launch Pods)
| Pod ID | Display Name | Unlock Requirement | Lateral Thrust | Hull Armor (Damage Taken) | Spotlight Cone Angle | Special Trait |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `pod_vespera_dart` | **Vespera Dart** | Default Starter | `1.12x` (+12%) | `1.00x` (Standard) | `38°` | `+15%` Graze Radius |
| `pod_aegis_bastion` | **Aegis Bastion** | 1,200 Aether-Shards or Level 10 | `0.90x` (-10%) | `0.80x` (-20% damage) | `34°` | `-30%` Pressure Shear shrink |
| `pod_specter_mk4` | **Specter Mk-IV** | 2,500 Aether-Shards or Level 20 | `1.05x` (+5%) | `0.95x` (-5% damage) | `48°` | `-1.0s` Sonar Ping cooldown |

---

## 3. Sabotage Module Exact Parameters (5 Launch Modules)
| Module ID | Name | Cost (Bars) | Duration | Mechanical Effect on Opponent | Exact Counterplay Window |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `mod_silt_cloud` | **Silt Cloud** | 1 Bar (33) | `4.0s` | Obscures 65% of opponent viewport with swirling sediment noise shader. | Activating **Sonar Ping** clears silt for `2.0s`. |
| `mod_gyro_scramble` | **Gyro Scramble** | 1 Bar (33) | `3.5s` | Inverts horizontal input (`left <-> right`) and adds `±45 px/s` sinusoidal drift. | Zero thrust input activates auto-gyro stabilization (`50%` drift reduction). |
| `mod_pressure_shear` | **Pressure Shear** | 2 Bars (67) | `5.0s` | Shifts Tectonic Fault Line inward, narrowing opponent's playable shaft width by `30%`. | Center-channel dive avoids wall scrape damage. |
| `mod_phantom_echo` | **Phantom Echo** | 2 Bars (67) | `6.0s` | Spawns 3 holographic rock spires + 1 fake thermal vent on opponent's sonar layer. | Fake hazards cast **zero** spotlight shadow and flicker every `1.2s`. |
| `mod_emp_charge` | **EMP Depth Charge** | 3 Bars (100) | `1.8s` fuse | Drops magnetic mine `240 px` ahead of opponent; `85 px` blast radius disables thrusters for `1.5s`. | Engaging **Dive Brake** (`0.62x` speed) lets mine detonate harmlessly below pod. |

---

## 4. WARDEN-AI Difficulty Parameter Table
| AI Tier | Name | Reaction Delay | Lookahead Distance | Graze Attempt Rate | Sabotage Strategy |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Tier 1** | Scout Drone | `420ms` | `180 px` | `10%` | Fires 1-Bar modules immediately when charged; never combos. |
| **Tier 2** | Enforcer Sub | `210ms` | `290 px` | `45%` | Holds energy to combo `Silt Cloud` + `Pressure Shear` (3 Bars total). |
| **Tier 3** | WARDEN-AI | `85ms` | `410 px` | `80%` | Tracks player's dominant horizontal lane (`left/center/right` histogram) and drops `EMP Depth Charge` directly into favored lane when player's Sonar is on cooldown. |

---

## 5. Free-to-Play Economy & Monetization Balance
- **Soft Currency (`Aether-Shards`):**
  - Campaign First-Time Clear: `80–250 Shards` (scales by level)
  - Campaign Replay Clear: `25 Shards`
  - Online Ranked Win: `100 Shards` + `+24 ELO`
  - Online Ranked Loss: `30 Shards` + `-18 ELO`
  - Rewarded Video Ad (`2x Salvage Extraction`): Multiplies post-match Shards by `2.0x` (capped at 5 rewarded boosts/day)
  - Rewarded Video Ad (`Emergency Hull Patch`): Restores `+40% Hull PSI` once per Campaign run upon crashing
- **Shop Pricing (Soft Currency):**
  - Unlockable Sabotage Modules (`Pressure Shear`, `Phantom Echo`, `EMP Depth Charge`): `600 Shards` each (`Silt Cloud` & `Gyro Scramble` unlocked at start)
  - Hull Skins (`Obsidian Gold`, `Emerald Biolume`, `Crimson Abyssal`, `Plasma White`): `500–1,000 Shards`
- **RevenueCat IAP Products (Real Money):**
  - `hadal_no_ads_license` (**Ad-Free Relay License** — Non-Consumable, `$3.99`): Removes all interstitial ads permanently + grants `Obsidian Gold` hull skin.
  - `hadal_shards_small` (**Salvage Cache: 1,200 Shards** — Consumable, `$1.99`)
  - `hadal_shards_large` (**Syndicate Vault: 3,500 Shards** — Consumable, `$4.99`)
  - `hadal_tactical_pack` (**All-Modules Blueprint Bundle** — Non-Consumable, `$2.99`): Unlocks all 5 launch sabotage modules + 2 extra preset deck slots.
  - `hadal_season_pass` (**Syndicate Season Pass** — 30-Day Subscription / Pass, `$4.99`): Unlocks premium 30-tier reward track + exclusive sonar waveform cosmetics.

---

## 6. Campaign Progression Table (30 Levels — "Blackbox Archive")
| Level | Chapter | Depth Range | Duration | Scroll Speed | Hazards Active | Opponent AI | First-Clear Reward | Lore Unlocks |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **01** | I: Twilight Shelf | `1,000m–2,200m` | `45s` | `260 px/s` | Basalt Spires | Tier 1 (Passive) | `80 Shards` | `LOG_01` |
| **02** | I: Twilight Shelf | `2,200m–3,400m` | `50s` | `270 px/s` | Basalt + Ore Graze | Tier 1 | `85 Shards` | — |
| **03** | I: Twilight Shelf | `3,400m–4,600m` | `55s` | `280 px/s` | Basalt + Jelly-Swarms | Tier 1 | `90 Shards` | `LOG_02` |
| **04** | I: Twilight Shelf | `4,600m–5,800m` | `60s` | `290 px/s` | Basalt + Jellies | Tier 1 | `95 Shards` | — |
| **05** | I: Twilight Shelf | `5,800m–6,500m` | `65s` | `300 px/s` | All Ch.1 + Silt Sabotage | Tier 1 (Aggressive) | `120 Shards` | `LOG_03` |
| **06** | I: Twilight Shelf | `6,500m–7,000m` | `65s` | `305 px/s` | Narrow Basalt Chasms | Tier 1 | `100 Shards` | — |
| **07** | I: Twilight Shelf | `7,000m–7,400m` | `70s` | `310 px/s` | Dense Jelly Clusters | Tier 1 | `105 Shards` | `LOG_04` |
| **08** | I: Twilight Shelf | `7,400m–7,700m` | `70s` | `315 px/s` | Low-Visibility Fog Trench | Tier 2 | `110 Shards` | — |
| **09** | I: Twilight Shelf | `7,700m–7,900m` | `75s` | `320 px/s` | Rapid Ore Gauntlet | Tier 2 | `115 Shards` | — |
| **10** | I: Twilight Shelf | `7,900m–8,000m` | `80s` | `325 px/s` | **Chapter I Gatekeeper** | Tier 2 (Boss) | `160 Shards` | `LOG_05` |
| **11** | II: The Basalt Maze | `8,000m–8,300m` | `70s` | `330 px/s` | Intro: Thermal Vents | Tier 2 | `120 Shards` | — |
| **12** | II: The Basalt Maze | `8,300m–8,600m` | `75s` | `335 px/s` | Thermal Vents + Spires | Tier 2 | `125 Shards` | `LOG_06` |
| **13** | II: The Basalt Maze | `8,600m–8,900m` | `75s` | `340 px/s` | Alternating Vent Crossfire | Tier 2 | `130 Shards` | — |
| **14** | II: The Basalt Maze | `8,900m–9,100m` | `80s` | `345 px/s` | Pressure Shear Heavy | Tier 2 | `135 Shards` | `LOG_07` |
| **15** | II: The Basalt Maze | `9,100m–9,300m` | `80s` | `350 px/s` | **Mid-Trench Relay Boss** | Tier 2 (Combo) | `180 Shards` | `LOG_08` |
| **16** | II: The Basalt Maze | `9,300m–9,500m` | `80s` | `355 px/s` | Phantom Echo Hallucinations | Tier 2 | `140 Shards` | — |
| **17** | II: The Basalt Maze | `9,500m–9,650m` | `85s` | `360 px/s` | Zero-Ambient Pitch Dark | Tier 2 | `145 Shards` | `LOG_09` |
| **18** | II: The Basalt Maze | `9,650m–9,800m` | `85s` | `365 px/s` | Vents + Jellies + Silt | Tier 3 | `150 Shards` | — |
| **19** | II: The Basalt Maze | `9,800m–9,950m` | `90s` | `370 px/s` | High-Speed Razor Canyon | Tier 3 | `155 Shards` | — |
| **20** | II: The Basalt Maze | `9,950m–10,000m` | `90s` | `375 px/s` | **Chapter II Gatekeeper** | Tier 3 (Boss) | `200 Shards` | `LOG_10` |
| **21** | III: Signal Zero | `10,000m–10,150m` | `85s` | `380 px/s` | Magnetic Interference Zone | Tier 3 | `165 Shards` | `LOG_11` |
| **22** | III: Signal Zero | `10,150m–10,300m` | `85s` | `385 px/s` | EMP Minefield Descent | Tier 3 | `170 Shards` | — |
| **23** | III: Signal Zero | `10,300m–10,450m` | `90s` | `390 px/s` | Triple-Hazard Chasm | Tier 3 | `175 Shards` | `LOG_12` |
| **24** | III: Signal Zero | `10,450m–10,600m` | `90s` | `395 px/s` | Continuous Seismic Tremors | Tier 3 | `180 Shards` | — |
| **25** | III: Signal Zero | `10,600m–10,700m` | `95s` | `400 px/s` | **Vanguard Blackbox Boss** | Tier 3 (Adaptive) | `220 Shards` | `LOG_13` |
| **26** | III: Signal Zero | `10,700m–10,800m` | `95s` | `410 px/s` | Ultra-Narrow Fault Shaft | Tier 3 | `190 Shards` | — |
| **27** | III: Signal Zero | `10,800m–10,880m` | `95s` | `420 px/s` | Rapid Sabotage Barrage | Tier 3 | `195 Shards` | `LOG_14` |
| **28** | III: Signal Zero | `10,880m–10,940m` | `100s` | `425 px/s` | Near-Zero Hull Tolerance | Tier 3 | `200 Shards` | — |
| **29** | III: Signal Zero | `10,940m–10,980m` | `100s` | `430 px/s` | The Whispering Abyss | Tier 3 | `210 Shards` | — |
| **30** | III: Signal Zero | `10,980m–11,000m` | `110s` | `440 px/s` | **SIGNAL ZERO CORE FINALE** | WARDEN-PRIME | `300 Shards` | `LOG_15` |

---

## 7. The 15 Blackbox Lore Logs (Complete Transcripts)
- **`LOG_01` (Depth 2,200m — Vespera Vanguard Drop 04):** *"Tether cable snapped at two thousand meters. Command thinks it was metal fatigue, but something severed the titanium braid cleanly—from the inside of the canyon."*
- **`LOG_02` (Depth 4,600m — Aegis Telemetry Intercept):** *"Aegis Thalassa isn't mining lithium down here. Their cargo manifests list heavy lead shielding and acoustic dampeners. They're trying to cage whatever is broadcasting."*
- **`LOG_03` (Depth 6,500m — Pilot Kaelen, Voice Fragment):** *"Every time I fire my active sonar, the echo comes back half a second too late... and it doesn't sound like rock bouncing back. It sounds like a mimic."*
- **`LOG_04` (Depth 7,400m — Hull Sensor Diagnostics):** *"Ambient water temperature outside the trench walls just jumped 14 degrees in three seconds without a single hydrothermal vent nearby."*
- **`LOG_05` (Depth 8,000m — Aegis Internal Directive 77-B):** *"ALL OPERATORS: Disregard rhythmic low-frequency pulses on Channel 9. Do NOT attempt to translate the intervals. Report any crew experiencing shared dreams immediately."*
- **`LOG_06` (Depth 8,600m — Salvage Pod 09 Blackbox):** *"The emerald Aether-Ore veins aren't mineral deposits. Under microscope, they have a cellular lattice. They grow toward our floodlights."*
- **`LOG_07` (Depth 9,100m — Pilot Sera, Final Transmission):** *"WARDEN-AI isn't protecting Aegis property. It's herding us downward! Every sabotage wave pushes us deeper into the funnel!"*
- **`LOG_08` (Depth 9,300m — Acoustic Waveform Analysis):** *"Signal Zero is broadcasting on a 19-hertz carrier wave—the exact resonant frequency of the human optic nerve. That's why pilots see phantom spires in the dark."*
- **`LOG_09` (Depth 9,650m — Unidentified Wreckage Scan):** *"Found an old bathysphere welded into the basalt wall. No Aegis markings. No Vespera markings. Carbon dating on the hull rivets says it's been down here for four hundred years."*
- **`LOG_10` (Depth 10,000m — Aegis Director Voss, Encrypted Memo):** *"The first expedition didn't build the seal at eleven kilometers. They poured three million tons of liquid basalt into the trench in 2041 to keep it closed."*
- **`LOG_11` (Depth 10,150m — Proximity Radar Ping):** *"The rock walls down here aren't natural stone. Sonar cross-sections show ninety-degree geometric ribs repeating every forty meters."*
- **`LOG_12` (Depth 10,450m — Reactor Capacitor Surge Log):** *"Our pods don't need fuel anymore. The closer we drop to Signal Zero, the faster the capacitors charge on their own. It wants us armed when we reach the bottom."*
- **`LOG_13` (Depth 10,700m — WARDEN-AI Core Override):** *"[SYSTEM OVERRIDE]: Directive changed from CONTAINMENT to HARVEST. Dual-pod kinetic friction required to fracture the primary tectonic seal."*
- **`LOG_14` (Depth 10,880m — Pilot Kaelen, Recovered Loop):** *"I see the hatch! It's twenty meters wide, covered in golden geometric rings—and the rings are spinning!"*
- **`LOG_15` (Depth 11,000m — Signal Zero Core Breach):** *"[SEISMIC SEAL FRACTURED — DEPTH 11,000M]: Beneath the floor of the Pacific, the hatch iris opens inward—revealing a second, starless ocean stretching infinitely below. Signal Zero wasn't a distress call. It was an invitation."*

---

## 8. Supabase Realtime WebSocket & Database Contracts

### Broadcast Channel Name
`room:match_<match_uuid>` (Config: `{ self: false, ack: false }`)

### JSON Packet Schemas (15–20 Hz State Sync)
1. **`MATCH_START` (Sent by Matchmaking Edge Function):**
```json
{
  "type": "MATCH_START",
  "matchId": "uuid-v4",
  "seed": 84920174,
  "durationSec": 90,
  "p1": { "id": "uuid", "name": "Operator_01", "pod": "pod_vespera_dart", "elo": 1240 },
  "p2": { "id": "uuid", "name": "Operator_02", "pod": "pod_aegis_bastion", "elo": 1215 }
}
```

2. **`STAMP_UPDATE` (Sent every `60ms` / ~16Hz while descending):**
```json
{
  "type": "STAMP_UPDATE",
  "t": 1735689600120,
  "x": 0.42,
  "vx": -0.18,
  "depth": 4820.5,
  "psi": 88.0,
  "cap": 67.5,
  "boosting": false,
  "braking": false
}
```
*(Note: `x` and `vx` are normalized `0.0–1.0` relative to shaft width so different phone aspect ratios sync identically.)*

3. **`SONAR_PING` (Sent on tap):**
```json
{
  "type": "SONAR_PING",
  "t": 1735689602450,
  "x": 0.44,
  "depth": 4910.0
}
```

4. **`SABOTAGE_TRIGGER` (Sent when swiping a module across the fault line):**
```json
{
  "type": "SABOTAGE_TRIGGER",
  "t": 1735689605100,
  "moduleId": "mod_pressure_shear",
  "slotIndex": 1,
  "remainingCap": 34.0
}
```

5. **`MATCH_OVER` (Sent on Hull Breach `<= 0` or Extraction Timer End):**
```json
{
  "type": "MATCH_OVER",
  "t": 1735689690000,
  "reason": "HULL_BREACH",
  "finalPsi": 0.0,
  "finalScore": 1420
}
```