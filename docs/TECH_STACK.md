[11/28/2026 8:50 PM] seud: `.md To build Abyssal Signal at 120 FPS with low-latency online multiplayer, custom shaders, and seamless store monetization, use this complete, modern production tech stack.
1. Core Game Engine & Graphics (Client)
 * Framework: Flutter SDK (Latest Stable with Impeller Rendering Engine) — Impeller precompiles shaders ahead of time, eliminating runtime shader compilation stutters ("jank") when sonar waves, silt clouds, or explosions trigger on mobile GPUs.
 * 2D Game Engine: flame — Provides the FlameGame loop, CameraComponent with split-viewport rendering (top rival viewport + bottom player viewport), ComponentPool object pooling (so rock spires and particle sparks reuse memory instead of triggering garbage collection spikes), and CollisionCallbacks.
 * 2D Physics (Optional for Tether/Debris): flame_forge2d — Box2D physics port for realistic ragdoll debris, bouncing depth charges, and fluid drag simulation.
 * Custom Atmospheric Shaders: GLSL Fragment Shaders (dart:ui FragmentProgram) — Write lightweight .frag shaders for volumetric spotlight cones, underwater caustics, sonar ripple distortion, and the bending tectonic fault line without needing heavy sprite assets.
 * State & HUD Overlays: flutter_riverpod — Connects Flame’s internal game state (Hull PSI, Reactor Capacitor, active sabotage cooldowns) to crisp Flutter UI overlays without rebuilding the game canvas.
2. Audio, Haptics & Asset Pipeline
 * Low-Latency SFX & Adaptive Music: flame_audio (backed by audioplayers) — Preloads AudioPool instances into RAM for zero-delay sonar pings, metallic hull scrapes, and EMP blasts, while streaming looping ambient abyssal bass tracks.
 * Tactile Feedback: Flutter HapticFeedback + vibration package — Triggers distinct micro-vibrations when grazing Aether-Ore, firing sonar pings, or taking a Pressure Shear hit.
 * Vector & Particle Visuals:
   * Rive (rive package): State-machine-driven interactive animations for your bathysphere pod thrusters, hull crack animations, and animated store badges.
   * TexturePacker / Sprite Sheets (Flame.images): Packs UI icons and hazard sprites into single texture atlases to minimize GPU draw calls.
3. Real-Time 1v1 Multiplayer & Backend
 * Real-Time State Sync: Supabase Realtime (supabase_flutter — Broadcast & Presence Channels):
   * Presence: Tracks online players in the matchmaking lobby and detects disconnects within seconds.
   * Broadcast: Sends lightweight JSON/binary packets (x, velocityX, hullPsi, sabotageEvent) at 15–20 Hz directly over WebSockets without database write latency.
 * Database & Auth: Supabase PostgreSQL + Supabase Auth (Sign in with Apple, Google Sign-In, plus Anonymous Guest Login so players start playing in 2 seconds and link accounts later).
 * Server-Side Matchmaking & Anti-Cheat: Supabase Edge Functions (Deno / TypeScript) — Pairs players within ±150 ELO rating, generates the shared deterministic mapSeed so neither client can spoof obstacle layouts, and validates post-match shard rewards.
4. Local Persistence & Offline Support
 * Fast Local Key-Value & Object Cache: hive_ce (Community Edition) or shared_preferences + flutter_secure_storage — Saves offline Campaign progress, unlocked Blackbox lore logs, and cached AI difficulty telemetry locally for instant startup without internet.
5. Monetization, Ads & LiveOps
 * In-App Purchases & Subscriptions: RevenueCat (purchases_flutter) — Single unified API handling Apple App Store and Google Play Store consumables (Aether-Shards), non-consumables (Ad-Free Relay License), and recurring passes (Syndicate Season Pass) with automatic receipt validation.
 * Ad Mediation & Placements: Google AdMob (google_mobile_ads) — Implements RewardedAd (for Emergency Hull Patch and 2x Salvage) and InterstitialAd (between campaign missions), paired with Google UMP SDK (ConsentInformation) for mandatory GDPR/ATT privacy consent.
[11/28/2026 8:50 PM] seud: * Remote Config & Live Tuning: Firebase Remote Config — Lets you tweak sabotage energy costs, AI difficulty reaction speeds, and ad frequency across all live devices without pushing a new App Store update.
6. Analytics, Crash Reporting & CI/CD Deployment
 * Crash & Frame-Drop Monitoring: Firebase Crashlytics + Firebase Performance Monitoring — Tracks real-world ANRs (Application Not Responding), Dart exceptions, and frame-render times across low-end Android and iOS devices.
 * Player Funnel Analytics: PostHog (posthog_flutter) or Firebase Analytics — Tracks where players drop off in Campaign levels, which sabotage modules have the highest win rates, and paywall conversion rates.
 * Automated Store Builds (Especially for iOS without a Mac): Codemagic CI/CD — Automatically builds signed .aab (Google Play) and .ipa (App Store Connect) binaries from your GitHub repository on every release tag.
Recommended pubspec.yaml Core Dependencies
dependencies:
  flutter:
    sdk: flutter
  # Game Engine & Visuals
  flame: ^1.36.0
  flame_audio: ^2.11.0
  rive: ^0.13.20

  # State & Local Storage
  flutter_riverpod: ^2.6.1
  hive_ce_flutter: ^2.2.0
  flutter_secure_storage: ^9.2.4

  # Multiplayer & Backend
  supabase_flutter: ^2.8.4

  # Monetization & Analytics
  purchases_flutter: ^8.6.0
  google_mobile_ads: ^5.3.1
  firebase_core: ^3.12.1
  firebase_crashlytics: ^4.3.4
  firebase_remote_config: ^5.4.2

`