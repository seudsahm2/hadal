// Power-up models in the world (Phase V3-3, part 3): the designers' baked
// parts (tools/bake_powerups.py) posed from sim state - track capsules,
// projectiles, shields, blasts, snares. Solid parts are lit like the ships;
// `VFX_*` shells draw unlit and additive so domes and whirlpools glow.
import 'dart:math' as math;
import 'dart:ui' as ui;

import '../sim/race_entities.dart';
import 'ship_model.dart';

enum PowerUpPart {
  capsule,
  core,
  bolt,
  missile,
  claw,
  tether,
  pulse,
  blast,
  shield,
  ripple,
  device,
  vortex,
  warp,
  ailment,
  net,
}

class PowerUpFx {
  PowerUpFx._();

  static const Map<PowerUp, List<PowerUpPart>> parts = {
    PowerUp.apexTrident: [PowerUpPart.capsule, PowerUpPart.core, PowerUpPart.bolt, PowerUpPart.blast],
    PowerUp.stingerSwarm: [PowerUpPart.capsule, PowerUpPart.core, PowerUpPart.missile, PowerUpPart.blast],
    PowerUp.helixNova: [PowerUpPart.capsule, PowerUpPart.core, PowerUpPart.blast],
    PowerUp.forceAegis: [PowerUpPart.capsule, PowerUpPart.core, PowerUpPart.shield, PowerUpPart.ripple],
    PowerUp.anchorVortex: [PowerUpPart.capsule, PowerUpPart.core, PowerUpPart.device, PowerUpPart.vortex],
    PowerUp.slipwarpSurge: [PowerUpPart.capsule, PowerUpPart.core, PowerUpPart.warp],
    PowerUp.sonarDisruptor: [PowerUpPart.capsule, PowerUpPart.core, PowerUpPart.pulse, PowerUpPart.ailment],
    PowerUp.pulsenetHook: [PowerUpPart.capsule, PowerUpPart.core, PowerUpPart.claw, PowerUpPart.net, PowerUpPart.tether],
  };

  static String asset(PowerUp p, PowerUpPart part) =>
      'assets/models/powerups_lod/${p.assetId.substring(4)}.${part.name}.glb';

  // Shared 3D devices, projectiles and ship specials.
  // Only the following projectile, trap and ship special meshes are used.
  static final raceAssets = [
    for(final p in PowerUp.values)
      if(p!=PowerUp.slipwarpSurge) asset(p,PowerUpPart.core),
    asset(PowerUp.pulsenetHook,PowerUpPart.tether),
    asset(PowerUp.stingerSwarm,PowerUpPart.blast),
    asset(PowerUp.apexTrident, PowerUpPart.bolt),
    asset(PowerUp.stingerSwarm, PowerUpPart.missile),
    asset(PowerUp.pulsenetHook, PowerUpPart.claw),
    asset(PowerUp.anchorVortex, PowerUpPart.device),
    asset(PowerUp.sonarDisruptor, PowerUpPart.pulse),
    asset(PowerUp.apexTrident, PowerUpPart.blast),
    asset(PowerUp.anchorVortex, PowerUpPart.vortex),
    asset(PowerUp.slipwarpSurge, PowerUpPart.warp),
  ];

  /// Full library retained for model previews.
  static Iterable<String> get allAssets sync* {
    for (final e in parts.entries) {
      for (final part in e.value) {
        yield asset(e.key, part);
      }
    }
  }

  static Future<void> preload() => Future.wait([for (final a in allAssets) ShipModel.loadAsset(a)]);

  static ShipModel? model(PowerUp p, PowerUpPart part) => ShipModel.cached(asset(p, part));

  /// Length of the baked braided tether along its axis (model units).
  static const double tetherLength = 1.0;

  /// Signature glow colour of each power-up's model (its emissive core).
  static ui.Color glow(PowerUp p) => switch (p) {
    PowerUp.apexTrident => const ui.Color(0xFF50C8FF),
    PowerUp.stingerSwarm => const ui.Color(0xFFFF6636),
    PowerUp.helixNova => const ui.Color(0xFFC6FF24),
    PowerUp.forceAegis => const ui.Color(0xFFFFCB48),
    PowerUp.anchorVortex => const ui.Color(0xFF22E8BC),
    PowerUp.slipwarpSurge => const ui.Color(0xFF3DF5FF),
    PowerUp.sonarDisruptor => const ui.Color(0xFFEB3DFF),
    PowerUp.pulsenetHook => const ui.Color(0xFFB592FF),
  };

  static final ShipPose _pose = ShipPose();
  static final ShipLook _look = ShipLook()..teamAccent = false;

  /// Draws [model] centred at (x, y, h) in track space with its bounding
  /// sphere [radius] world units. [yaw]/[pitch]/[roll] orient the model's
  /// nose (+Z) as for ships. Returns false if it could not be drawn.
  static bool draw(
    ui.Canvas canvas,
    TrackProjector cam,
    ShipModel model, {
    required double x,
    required double y,
    required double h,
    required double radius,
    double yaw = 0,
    double pitch = 0,
    double roll = 0,
    double alpha = 1,
    double glowAlpha = 1,
    double stretchZ = 1,
    double flash = 0,
    int fog = 0xFF0A2030,
    double fogT = 0,
    bool centred = true,
  }) {
    if (alpha <= 0.01 && glowAlpha <= 0.01) return false;
    final k = radius / model.radius;
    // Offset so the part's bounding centre (not its pivot) sits at (x, y, h).
    var ox = 0.0, oy = 0.0, oh = 0.0;
    if (centred) {
      final c = model.centre;
      final cy = math.cos(yaw), sy = math.sin(yaw);
      // Model X right, Y up, Z nose -> track (x, depth, h), yaw only (the
      // parts we centre are near-spherical; pitch/roll offsets are tiny).
      ox = (c[0] * cy + c[2] * stretchZ * sy) * k;
      oy = (-c[0] * sy + c[2] * stretchZ * cy) * k;
      oh = c[1] * k;
    }
    _pose
      ..x = x - ox
      ..y = y - oy
      ..h = h - oh
      ..yaw = yaw
      ..pitch = pitch
      ..roll = roll
      ..scale = k
      ..stretchZ = stretchZ
      ..time = 0
      ..boosting = false
      ..firing = false;
    _look
      ..alpha = alpha
      ..flash = flash
      ..fog = fog
      ..fogT = fogT
      ..pass = 1;
    var ok = true;
    if (alpha > 0.01) ok = model.draw(canvas, cam, _pose, _look);
    if (glowAlpha > 0.01) {
      _look
        ..alpha = glowAlpha
        ..pass = 2;
      ok = model.draw(canvas, cam, _pose, _look) && ok;
    }
    return ok;
  }

  /// Yaw / pitch that point a model's nose along a track-space velocity.
  static (double, double) aim(double vx, double vy, double vh) {
    final yaw = math.atan2(vx, vy);
    final pitch = math.atan2(vh, math.sqrt(vx * vx + vy * vy));
    return (yaw, pitch);
  }
}
