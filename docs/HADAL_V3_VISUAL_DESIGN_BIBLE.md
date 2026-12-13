# HADAL v3 — Visual Design & Art Direction Bible ("Bioluminescent Abyss")

> **Status:** Authoritative Visual Standard for HADAL v3. Supersedes v1 `VISUAL_DESIGN_BIBLE.md` (portrait 9:16 split-screen and 82% pitch-black blindfold lighting are retired).

---

## 1. Core Aesthetic Direction
* **Visual Tone:** Unreal-grade, high-contrast 3D underwater combat racing. Every environment feels physically immense, wet, and pressurized—never flat, cartoonish, or "toy-like."
* **The Lighting Law ("Light Is the Brand"):** Darkness is used as atmospheric depth and contrast, **never** as a blindfold. Every navigable lane, boost gate, jump ramp, power-up orb, and creature weak point must glow with unmistakable emissive readability at high speed.
* **Orientation & Camera (`Cam3D`):**
  * Locked landscape (`sensorLandscape`).
  * Forward 3D chase camera behind the submersible, banking smoothly with hull roll (`±24°`), widening FOV subtly during `Turbo Boost` / `Slipwarp Surge` / `Zero-Drag Warp`, and clamping inside canyon/tunnel voxel bounds so rock never occludes the lens.

---

## 2. The 8 Ocean Biome Color & Lighting Palettes

Each Sector's lighting, fog gradient, and emissive accents match its paired `.glb` structures (`#1–#20` in Season 1, `#21–#30` in Season 2):

| Sector / Tier | Biome Name | Water & Depth Fog Gradient | Primary Rock / Terrain Material | Emissive Navigation & Hazard Accents |
| :--- | :--- | :--- | :--- | :--- |
| **1 (T1)** | **Sunlit Vortex Shelf** | `#0E4D64` → `#062431` (Turquoise god-rays) | Wet stratified slate-grey basalt (`#1E2D36`) | Foaming aqua-white vortex rims (`#A8F5FF`), Meridian gold Echo wakes (`#F5B841`) |
| **2 (T2)** | **Volcanic Helix** | `#2B1410` → `#0D0606` (Smoky ember haze) | Charred obsidian & basalt (`#181414`) | Molten magma rivers (`#FF5714`), white-hot geyser cores (`#FFE082`) |
| **3 (T3)** | **Spire Rapids & Cascade** | `#0C3D52` → `#051B29` (Misty oceanic blue) | Stratified granite-slate & titanium ramps (`#25343F`) | Cyan brine-flow ribbons (`#00E5FF`), warm amber-gold guardrails (`#FFB300`) |
| **4 (T4)** | **Cryogenic Frost-Shelf** | `#0D3559` → `#061529` (Arctic sapphire) | Translucent glacier ice (`#7DD3FC` rim) | Cryo-cyan fracture lines (`#38BDF8`), bright ice-shatter speculars (`#F0F9FF`) |
| **5 (T5)** | **Titan Bone Graveyard** | `#0B2C4A` → `#041120` (Deep cerulean) | Weathered fossil bone (`#C8C2B0`), limestone | Cobalt, magenta & peach deep-sea corals (`#3B82F6`, `#EC4899`, `#FB923C`) |
| **6 (T6)** | **Midnight Void** | `#03060E` → `#010206` (Zero-vis indigo-black) | Glossy pitch-dark obsidian (`#090E1A`) | Braided cyan/mint/lavender energy rivers (`#22D3EE`, `#A78BFA`), holo `<<<` signs |
| **7 (T7)** | **Toxic Tanglewood** | `#082E29` → `#031412` (Murky emerald-teal) | Knotted abyssal bramble & fungi (`#172B24`) | Neon-magenta spore pods (`#E838F5`), chartreuse-lime biolume (`#84CC16`) |
| **8 (T8)** | **Magma-Rift Core & Lantern** | `#1A0B14` → `#050208` (Volcanic abyss) | Fractured black basalt jaws (`#141218`) | Blazing magma veins (`#FF3D00`), cathedral-gold Lantern bloom (`#FFD166`) |

---

## 3. Landscape Diegetic HUD & Cockpit Layout

All HUD chrome uses **Diegetic Cockpit Glass** (`#0B131C` at 82% opacity, `1px` `#263849` metallic bezel) with **Exo 2** (display/headers/labels, Black Italic for hero numerals — bundled in `assets/google_fonts/`) and **JetBrains Mono** (live numbers: depth, speed, timers, combo counters — tabular digits never jitter). Rajdhani is retired (decision 2026-12-11: one display family keeps menus and HUD consistent).

```text
┌─────────────────────────────────────────────────────────────────────────┐
│ [POS: 1/4]  [LAP 2/3]   [Optional 1-Line Radio Blip]    [DEPTH: 8,420m] │
│                         (auto-dismisses in 2.8s)        [HULL PSI BAR ] │
│                                                                         │
│ [DEPTH]                                                                 │
│ [RAIL ]                                                                 │
│ [4 POD]                      3D CHASE VIEW                              │
│ [ICONS]               (Full-Screen Landscape Canvas)                    │
│ [  ↓  ]                                                     [POWER-UP ] │
│ [LANTN]                                                     [  SLOT   ] │
│                                                                         │
│   (Left Thumb: Invisible Virtual Stick)     [SPECIAL]       [  BOOST  ] │
│   [ ROLL / HOLD: KNIFE-EDGE ]               (Charge Ring)   (3 Charges) │
└─────────────────────────────────────────────────────────────────────────┘
```

* **Slim Depth-Race Rail (Left Edge):** Vertical progress bar showing all 4 pods' live positions relative to **The Lantern** finish icon—replaces split-screen completely.
* **Zero-Text-Wall Radio Strip (Top-Center/Left):** Strictly `<= 12` words, subtle pilot portrait icon, auto-fades in `2.8s`, never blocks touch input, and can be muted/hidden in Settings.
* **Boss Weak-Point Reticles:** When a Sector Guardian (`Creatures #1–#8`) telegraphs an attack, a pulsing crimson-gold lock reticle (`#EF4444` / `#F5B841`) highlights its weak point in 3D screen space.

---

## 4. 3D Asset Presentation & Visual Juice Rules

* **Submersibles (`T1–T8` `.glb`):** Always-lit rear afterburners/MHD ion trails, twin wingtip cavitation ribbons during high-G banking, and metallic hull-scrape spark emitters on wall glances.
* **Ghost Echoes:** Rendered with translucent Fresnel-cyan (`#38BDF8`) or Meridian-gold (`#F5B841` for `JOREN` and `WICK`) holograms leaving a bright draftable wake ribbon.
* **Screen-Space Feedback ("Juice"):**
  * **Turbo Boost / Warp:** Radial speed lines around screen edges + subtle FOV kick.
  * **Heavy Impact / Boss Slam:** `60 ms` hit-stop + directional camera shake + brief crimson hull-vignette flash.
  * **Sonar Disruptor Hit:** Chromatic aberration scanline static + scrambled depth numbers for `2.5 s` (paired with `650 Hz` underwater LPF).
  * **The Lantern Finale:** Rising gold-white radial bloom (`#FFD166` → `#FFFFFF`) with rotating geometric rings filling the final `250 m` of every course.