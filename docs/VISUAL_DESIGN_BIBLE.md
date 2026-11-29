[11/28/2026 10:38 PM] seud: # HADAL: Visual Design & Art Direction Bible (v1.0)

## 1. Core Aesthetic Direction ("Abyssal Luxury")
- Visual Tone: High-tension submarine thriller merging the stark silhouette contrast of *Limbo*/*Inside* with the diegetic cockpit instrumentation of *Dead Space*.
- Strict Negative Rules: NO bright arcade blues, NO flat solid-color rectangles, NO cartoonish bubble fonts, and NO floating generic mobile buttons. Every UI element must look like a calibrated deep-sea bathysphere instrument.

## 2. Color System (Exact Hex Codes)
- Abyssal Void (Primary Background): #04070B (top) transitioning via vertical linear gradient to #010204 (deep trench floor).
- Foreground Basalt Rock: #0A1118 with a 1.5px #1E2E3E rim-light edge facing the player's spotlight.
- Midground Canyon Parallax Layer: #070D14 (scrolls at 0.55x foreground speed).
- Distant Trench Ridge Layer: #05090E (scrolls at 0.25x foreground speed).
- Primary Light & Active UI — Sonar Gold: #F5B041 (core glow) and #FFD166 (specular highlights).
- Rival Telemetry Tint: #38BDF8 at 8% opacity with subtle 2px horizontal scanlines (#000000 at 15% opacity) over the top viewport.
- Aether-Ore Energy Nodes: #10B981 (core) with #34D399 outer pulse halo.
- Thermal Vents & Hull Breach Warning: #EF4444 (core) with #F97316 heat distortion.
- Diegetic Cockpit Glass: #0B131C at 85% opacity with a 1px #263849 metallic bezel border.

## 3. Split-Screen Layout Proportions (Portrait 9:16)
- Top 44% — Rival / WARDEN-AI Viewport:
  - Displays rival pod descent, spotlight cone, and hazards with the subtle cyan-slate tactical scanline filter so the player never confuses the rival pod with their own.
  - Top-right compact telemetry readout: Rival HULL PSI % bar and DEPTH (m).
- Middle 4% — The Tectonic Fault Line (Living Divider):
  - Rendered via custom GLSL shader (fault_line.frag) as a jagged molten-gold seismic seam (#F5B041) spanning the full screen width, with scrolling depth markers (-8,400m).
  - Physically bends and sends a shockwave ripple into the target's half whenever a Sabotage Module crosses it.
- Bottom 52% — Player Active Descent Viewport:
  - Full contrast, zero scanline filter.
  - Dynamic Darkness & Lighting: Ambient water outside the spotlight is darkened to 82% shadow. Visibility comes strictly from:
    1. **Volumetric Spotlight Cone (spotlight_cone.frag):** Warm amber-gold beam projecting forward from the pod nose, tilting smoothly with horizontal thrust.
    2. **Sonar Ping Wave (sonar_ripple.frag):** Expanding 2px concentric gold waveform ring that illuminates wireframe edges of hidden rocks and Aether-Ore for 3.0 seconds.

## 4. Pod & Hazard Visual Specs
- Tether-Class Bathysphere Pod: Heavy riveted dark-titanium capsule (42px x 76px logical size) angled downward, twin rear micro-thruster particle jets, warm forward floodlight lens, and directional spark emitters when scraping rock walls.
- Basalt Spires: Sharp, angular multi-polygon rock formations (never rounded blobs) with subtle edge highlights.
- Aether-Ore Nodes: Jagged emerald crystal clusters embedded on rock edges with a visible 18px outer "Graze Ring" indicator when the pod approaches.
- Thermal Vents: Side-wall fissures emitting rising orange-red bubble plumes and heat shimmer.

## 5. Diegetic Cockpit HUD & Typography
- Typography: Condensed geometric technical sans-serif (e.g., Rajdhani or Chakra Petch for headers/gauges; JetBrains Mono for depth numbers, PSI readouts, and telemetry logs).
- Bottom Cockpit Dashboard:
  - Bottom-Left: Curved analog/digital HULL PSI dial + DEPTH (m) counter.
  - Next to Dial: Vertical segmented REACTOR CAPACITOR bar (3 charge segments glowing gold as energy fills).
[11/28/2026 10:38 PM] seud: - Bottom-Right (Thumb Zone): 3 dark-glass Sabotage Blueprint Chips showing etched wireframe icons. Dimmed while charging; illuminated with a crisp gold border when ready to swipe upward across the Tectonic Fault Line.
- Main Menu ("The Bathysphere Hangar"): Live animated Flame canvas background showing the equipped submarine suspended in a dark docking bay with volumetric top-down light shafts and floating deep-sea dust motes.