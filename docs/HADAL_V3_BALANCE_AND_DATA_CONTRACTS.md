# HADAL v3 — Numerical Balance & Data Contracts

> **Status:** Authoritative Balance & Network Spec for HADAL v3. Supersedes v1 `HADAL Creative, Numerical Balance & Data Contracts.md`.

---

## 1. Core 3D Flight, Boost & Skill Constants (Fixed Step `dt = 1/60 s`)

| Parameter | Value | Gameplay Purpose |
| :--- | :--- | :--- |
| **Base Cruise Speed (Tier 1)** | `68 m/s` (scales to `96 m/s` at Tier 8) | High-speed 3D underwater flight feel (`45–65 s` target race) |
| **Turbo Boost Multiplier** | `1.55x` for `1.35 s` per charge (3 charges max) | Rewarding burst speed; punches through thermal cross-jets |
| **Slipstream / Wake Drafting** | `+18%` speed, `+0.32` boost/s (within `5–38 m` behind rival or inside glow-draft) | Drives `echo_chase` missions and overtaking slingshots |
| **Boost-Gate Combo Chain** | `+6%` top speed per chained ring (cap `8` rings); audio pitch `$2^{\min(c, 8)/12}$` | High-skill reward on Slalom Gates & Thermal Draft Rings |
| **Proximity Skim (Near-Miss)** | Within `2.5 m` of rock/jaw/tentacle → `+18%` boost, `+12%` Special charge | Encourages aggressive apex hugging |
| **90° Barrel Roll (Tap `ROLL`)** | `0.45 s` duration, `1.8 s` cooldown; breaks homing locks + dodges projectiles | Active defensive skill button |
| **Knife-Edge Trim (Hold `ROLL >= 0.3 s`)** | Rotates hull vertical (`90°`) to thread narrow slit gates / basalt jaws | Precision maneuvering skill |
| **Glancing Wall Scrape** | Speed `x0.78`, `-6` Hull HP, sparks, smooth slide (no tumble flip) | Forgiving, weighty flight feel |
| **Head-On Impact / Crushed** | Speed `x0.38`, `-22` Hull HP, `0.40 s` stagger, `0.60 s` invulnerability | Punishes missed timing without instant-death frustration |

---

## 2. The 8 Tiered Submersibles (`assets/models/ships/`)

All 4 upgradeable stats (**Top Speed, Acceleration, Handling, Hull Armor**) have **5 upgrade levels** (`+4%` per level). Maxing all 4 unlocks **Reforge** (`+12%` base stat tier-bump) so any favorite hull stays viable in higher leagues.

| Tier | Ship ID | Display Name | Unlock / Cost | Base Speed | Accel | Handling | Hull HP | Signature Active Special (Cooldown / Duration) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **1** | `tier1_rov7_reef_striker` | **ROV-7 Reef Striker** | Starter (Free) | `68` | `76` | `84` | `100` | **Mag-Winch Slingshot** (`18 s` CD / instant yank + `1.8 s` surge) |
| **2** | `tier2_uaf9_shadow_ray` | **UAF-9 Shadow Ray** | Clear Sector 1 | `72` | `80` | `88` | `105` | **MHD Acoustic Ghost** (`20 s` CD / `3.5 s` cloak: shots pass through, no locks) |
| **3** | `tier3_vx1_abyssal_viper` | **VX-1 Abyssal Viper** | Clear Sector 2 | `76` | `82` | `82` | `115` | **Supercavitation Flak Curtain** (`22 s` CD / `5.0 s` 500-RPM barrage) |
| **4** | `tier4_s12_barracuda` | **S-12 Barracuda** | Clear Sector 3 | `79` | `74` | `76` | `140` | **Active Sonar Concussion** (`21 s` CD / `250 m` shockwave cone) |
| **5** | `tier5_kr5_crimson_mako` | **KR-5 Crimson Mako** | Clear Sector 4 | `84` | `88` | `85` | `120` | **Quad Shkval Salvo** (`22 s` CD / 4 staggered homing rocket-torpedoes, `1.35x` stun) |
| **6** | `tier6_x13_cavitation_dart` | **X-13 Cavitation Dart** | Clear Sector 5 | `90` | `92` | `86` | `115` | **Zero-Drag Warp Envelope** (`24 s` CD / `1.6 s` at `1.25x` speed, slip-through + stun immunity) |
| **7** | `tier7_tr7_manta_sovereign` | **TR-7 Manta Sovereign** | Clear Sector 6 | `92` | `86` | `94` | `130` | **Saltwater EMP Maelstrom** (`24 s` CD / `360°` plasma disable) |
| **8** | `tier8_ox1_trench_leviathan` | **Ω-X1 Trench Leviathan** | Clear Sector 7 | `96` | `84` | `78` | `165` | **Abyssal Vortex Charge** (`25 s` CD / `3.5 s` invincible bow ram — trimmed from 4.0 s once hull HP made invincibility worth more) |


> **Implementation notes (Phase V3-2, evidence in `test/ability_balance_test.dart` + `test/descent_career_test.dart`):**
> * **Speed scale:** the *order* above is kept, but in-game top-speed ratings span the tested v2 range (≈3.7 % cruise between Tier 1 and Tier 8). The literal 68 → 96 m/s spread (41 %) made starter-hull boss duels unwinnable (0.6★ average) and would defeat Reforge.
> * **Specials are balanced in mirror races** (identical hulls, only the special differs, 210 races): every special must average 2.25–2.75 place. The doc's Warp (1.75x / 3.2 s) won 78 % of races and was cut to 1.25x / 2.0 s, then 1.6 s once power-ups auto-lock (V3-3); Ghost and Salvo were buffed as noted (Salvo stun 1.5x). Current spread: 2.30–2.69 mean place, 18–31 % wins.
> * **Pilots** carry passive perks (Undertow / Breakwater / Resonance / Afterglow, values in `PerkTuning`); the SPECIAL button belongs to the ship.
---

## 3. Track Power-Ups Exact Combat Parameters (`assets/models/powerups/`)

| # | Power-Up ID | Role | Damage / Effect | Duration / Radius | Counterplay | Odds (1st / 2nd / 3rd / 4th) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **1** | `pwr_apex_trident` | Attack | `3` piercing bolts, `-26` HP, `0.65 s` stagger | Straight high-speed spread | Barrel Roll or `Force Aegis` | `10 / 22 / 20 / 15` |
| **2** | `pwr_stinger_swarm` | Attack | `6` homing micro-missiles, `-8` HP each | `3.5 s` tracking | Cover weave, Roll, or `MHD Ghost` | `8 / 22 / 24 / 18` |
| **3** | `pwr_helix_nova` | Attack | `-34` HP radial plasma blast + knockback | `18 m` blast radius | Pitch climb or `Slipwarp Surge` | `5 / 12 / 18 / 22` |
| **4** | `pwr_force_aegis` | Defense | Blocks `1` heavy hit or boss strike + `+15%` deflect boost | `5.0 s` dome | Strip with `Flak` or `EMP` | `28 / 14 / 8 / 5` |
| **5** | `pwr_anchor_vortex` | Trap | Drops rear gravity snare (`-45%` speed) | `4.5 s` world trap, `14 m` pull | Boost or `Zero-Drag Warp` | `26 / 12 / 6 / 4` |
| **6** | `pwr_slipwarp_surge` | Speed | Spatial-tear blink (`+22 m`) + `1.4x` speed *(doc 1.65x: +0.72 places/use; 1.5x until auto-lock)* | `2.0 s` surge | — | `0 / 5 / 12 / 24` |
| **7** | `pwr_sonar_disruptor` | Disruption | Scrambles HUD + `650 Hz` underwater LPF | `2.5 s` effect | Follow floor biolume / Varga perk | `15 / 8 / 6 / 4` |
| **8** | `pwr_pulsenet_hook` | Control | Yanks target ahead (`-30%` speed) + thruster stall | `1.1 s` stun | `Force Aegis` or late Barrel Roll | `8 / 5 / 6 / 8` |


> **Implementation notes (Phase V3-3):** Force Aegis blocks one *attack* (the dome shatters over 0.3 s, absorbing the rest of a trident volley or swarm). Power-ups are pickup-only — the v2 Arsenal shop is gone and past purchases were refunded. Balance is measured as places gained in the 5 s after use, relative to racers in the same place (`test/powerup_balance_test.dart`). **Auto-lock and reach (user playtest: "most power-ups only work if the ship is right beside me"):**
- Trident, Swarm, Hook and Disruptor lock the nearest rival ahead within 1900 / 1700 / 1600 / 1900 units, with no manual aim (a reticle shows the lock).
- Locked shots are guided: they aim where the rival will be, turn at 10 rad/s, match altitude above the seabed, and pass scenery (54 % of shots used to die on rock). They keep the lock if they overshoot, and release it on hit, so Trident bolts still pierce. A Trident volley hits each hull once.
- Counterplay stays: barrel roll, Force Aegis, Acoustic Ghost.
- Helix Nova radius is 18 m → 51 m (480 units).
- `test/powerup_effect_rate_test.dart`: firing as soon as a rival is in view, every attack affects someone ≥ 70 % of the time (now 81–100 %; was 13–58 %).

---

## 4. Ocean Hazard Creatures & Boss Balance (`assets/models/creatures/`)

| # | Creature ID | Tier | Weak-Point Hits to Stagger | Telegraph → Strike Sync | Strike Damage / Effect | Stagger Reward |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **1** | `creature_01_reef_dragon` | 1 | `3` | `0.80 s` growl → `0.14 s` bite | `-22` HP + lateral knockback | `+50` Lumen, `4.0 s` safe pass |
| **2** | `creature_02_magma_kraken` | 2 | `4` | `0.90 s` bellow → `0.34 s` slam | `-26` HP + thermal burn | `+75` Lumen, vents pause `5.0 s` |
| **3** | `creature_03_volt_stinger` | 3 | `4` | `0.75 s` pulse → `0.24 s` whip | `-20` HP + `1.0 s` EMP slow | `+90` Lumen, full boost refill |
| **4** | `creature_04_frost_squid` | 4 | `5` | `0.95 s` shriek → `0.20 s` cryo | `-24` HP + `-40%` thrust `2.0 s` | `+110` Lumen, shatters ice gate |
| **5** | `creature_05_shadow_maw` | 5 | `5` | `0.85 s` chains → `0.14 s` lunge | `-28` HP + anchor tether yank | `+130` Lumen, `4.5 s` stagger |
| **6** | `creature_06_dread_serpent` | 6 | `5` | `0.70 s` hiss → `0.42 s` boom | `-25` HP + heavy lateral shove | `+150` Lumen, lights void lane |
| **7** | `creature_07_bramble_ophidian` | 7 | `6` | `0.90 s` hiss → `0.55 s` spore | `-22` HP + `2.5 s` blind cloud | `+175` Lumen, clears canopy |
| **8** | `creature_08_titan_maw` | 8 / Raid | `8` *(Raid: global pool)* | `2.55 s` vortex inhale → crush | `-35` HP + reverse pull | Opens Lantern Finale / Raid chest |

---

## 5. Economy, Progression & Monetization Balance

* **Currencies:**
  * **Lumen (Soft):** 1st `120–250`, 2nd `80–160`, 3rd `50–100`, 4th `30–60` (scales by Sector Tier) + `+3` per crystal/skim. Spent on Ship Upgrades (`150 → 350 → 700 → 1,200 → 2,000` Lumen) and Reforge (`3,000` Lumen).
  * **Pearls (Premium):** Earned from Sector Boss clears (`15–100` Pearls), Achievements, Daily Streak, and Store. Spent on cosmetics, liveries, and early Season Pass tiers. **Zero pay-to-win stats.**
* **Opt-In Rewarded Ads (`google_mobile_ads` + UMP):**
  * `2x` Match Lumen Payout (cap: `5`/day).
  * Free Mystery Crate (`econ_04_mystery_crate_open`, cap: `2`/day).
  * `+1` Daily Shift Attempt (cap: `3`/day).
  * Emergency Hull Patch (`+40%` HP once per Story Mission crash).
* **Interstitials:** Max `1` per `3` races, never in first `5` lifetime races, never after a 1st-place win, permanently disabled by `hadal_no_ads_license`.
* **RevenueCat IAP Products:** `hadal_no_ads_license` ($4.99), `hadal_season_pass` ($4.99), `hadal_pearls_small` ($1.99), `hadal_pearls_large` ($4.99), `hadal_lumen_pack` ($0.99).

---

## 6. Supabase Async Echo & Realtime Data Contracts (`schemaVersion: 3`)

### 6.1 Async Echo Recording Payload (`~6 KB`, compressed)
```json
{
  "schemaVersion": 3,
  "echoId": "uuid-v4",
  "pilotId": "pilot_nami_kade",
  "shipId": "tier3_vx1_abyssal_viper",
  "sectorId": "s1_sector_03_spire_cascade",
  "seed": 20261211,
  "depthRank": 740,
  "finishTimeMs": 54320,
  "samples10Hz": [
    { "t": 100, "u": 6.8, "v": 0.4, "w": 2.1, "roll": 0.12, "boost": false }
  ],
  "events": [
    { "t": 14200, "type": "ABILITY", "id": "Special_Supercavitation_Flak_Curtain" }
  ]
}
```

### 6.2 Realtime Friend Room / Wager Duel Tick (`room:race_<uuid>`, `15–20 Hz`)
```json
{
  "schemaVersion": 3,
  "type": "RACE_TICK",
  "t": 1765445520100,
  "racerId": "uuid",
  "u": 1420.5,
  "v": -3.2,
  "w": 8.4,
  "roll": -0.28,
  "pitch": 0.14,
  "hullHp": 88,
  "boosting": true
}
```

### 6.3 Combat & World Raid Event Packet
```json
{
  "schemaVersion": 3,
  "type": "COMBAT_EVENT",
  "t": 1765445522400,
  "sourceId": "uuid",
  "targetId": "creature_08_titan_maw",
  "weaponId": "pwr_apex_trident",
  "isWeakPointCrit": true,
  "damage": 26
}
```