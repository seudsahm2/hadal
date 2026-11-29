import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/core/utils/deterministic_rng.dart';
import 'package:hadal/features/game/domain/sabotage_module.dart';
import 'package:hadal/features/game/flame/components/bathysphere_pod.dart';
import 'package:hadal/features/game/flame/components/emp_depth_charge.dart';
import 'package:hadal/features/game/flame/components/fake_echo_hazard.dart';
import 'package:hadal/features/game/flame/components/sonar_ping_wave.dart';
import 'package:hadal/features/game/flame/components/spark_layer.dart';
import 'package:hadal/features/game/flame/components/trench_darkness_layer.dart';
import 'package:hadal/features/game/flame/generators/seeded_trench_generator.dart';
import 'package:hadal/features/game/flame/pooling/trench_component_pool.dart';
import 'package:hadal/features/game/flame/shaders/hadal_shader_cache.dart';
import 'package:hadal/features/game/flame/shaders/silt_cloud_overlay.dart';
import 'package:hadal/features/game/flame/sprites/hadal_sprite_cache.dart';

typedef OreCollectedCallback = void Function({required bool isGraze});
typedef ThermalDrainCallback = void Function(double damagePsi);
typedef JellyHitCallback = void Function();
typedef EmpImpactCallback = void Function(double damagePsi);

/// Trench shaft world with 3-layer parallax basalt walls and depth markers.
///
/// Colors strictly follow `VISUAL_DESIGN_BIBLE.md` §2:
/// - Distant Ridge (`#05090E`, `0.25x` parallax)
/// - Midground Canyon (`#070D14`, `0.55x` parallax)
/// - Foreground Basalt (`#0A1118` with `1.5px` `#1E2E3E` rim-light)
class TrenchWorld extends World implements SabotageTargetContext {
  TrenchWorld({
    required this.seed,
    required this.pod,
    this.shaderCache,
    this.spriteCache,
    this.onOreCollected,
    this.onThermalDrain,
    this.onJellyHit,
    this.onEmpImpact,
  }) : _rng = DeterministicRng(seed);

  final int seed;
  final BathyspherePod pod;
  final HadalShaderCache? shaderCache;
  final HadalSpriteCache? spriteCache;
  final OreCollectedCallback? onOreCollected;
  final ThermalDrainCallback? onThermalDrain;
  final JellyHitCallback? onJellyHit;
  final EmpImpactCallback? onEmpImpact;
  final DeterministicRng _rng;
  late final SeededTrenchGenerator _generator;
  final TrenchComponentPool spirePool = TrenchComponentPool(
    initialCapacity: 24,
  );
  final SparkLayer sparkLayer = SparkLayer();
  final SonarPingWave sonarPingWave = SonarPingWave();
  late final TrenchDarknessLayer darknessLayer;
  late final SiltCloudOverlay siltCloudOverlay = SiltCloudOverlay(pod: pod);
  bool isTakingThermalDamage = false;

  // Sabotage state timers & pooled fake echoes / EMP mines
  double pressureShearTimer = 0.0;
  double phantomEchoTimer = 0.0;
  bool isSuddenDeathChasm = false;
  double _currentShearInsetPx = 0.0;
  final List<FakeEchoHazard> _fakeEchoPool = List<FakeEchoHazard>.generate(
    8,
    (_) => FakeEchoHazard(),
  );
  late final List<EmpDepthCharge> _empPool;

  List<EmpDepthCharge> get activeEmpMines => _empPool;

  bool get isPressureSheared => pressureShearTimer > 0.0;
  bool get isPhantomEchoActive => phantomEchoTimer > 0.0;
  bool get isSiltActive => siltCloudOverlay.isObscuring;

  static const double wallWidth = 24.0;
  static const double _markerSpacingPx = 300.0; // Every 25m of depth
  static const int _parallaxSegmentCount = 14;
  static const double _segmentHeight = 120.0;
  static const int _marineSnowCount = 28;

  // Pre-allocated Paints & Paths (Zero hot-loop allocations)
  final Paint _distantPaint = Paint()..color = HadalColors.distantTrenchRidge;
  final Paint _midgroundPaint = Paint()..color = HadalColors.midgroundCanyon;
  final Paint _fgWallPaint = Paint()..color = HadalColors.foregroundBasalt;
  final Paint _rimPaint = Paint()
    ..color = HadalColors.basaltRimLight
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  final Paint _depthTickPaint = Paint()
    ..color = HadalColors.cockpitBezel
    ..strokeWidth = 1.0;
  final Paint _snowPaint = Paint();

  final List<double> _leftOffsets = <double>[];
  final List<double> _rightOffsets = <double>[];
  final List<_MarineSnowFlake> _marineSnow = <_MarineSnowFlake>[];
  final Path _wallPath = Path();

  // Pre-baked depth marker text painters (reused across frames)
  final List<TextPainter> _markerPainters = <TextPainter>[];
  int _lastBakedBaseIndex = -999999;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    for (var i = 0; i < _parallaxSegmentCount; i++) {
      _leftOffsets.add(_rng.rangeDouble(4.0, 18.0));
      _rightOffsets.add(_rng.rangeDouble(4.0, 18.0));
    }
    for (var i = 0; i < _marineSnowCount; i++) {
      _marineSnow.add(
        _MarineSnowFlake(
          x: _rng.rangeDouble(
            wallWidth + 8.0,
            GameConstants.logicalViewportWidth - wallWidth - 8.0,
          ),
          offsetY: _rng.rangeDouble(-420.0, 560.0),
          radius: _rng.rangeDouble(0.8, 2.0),
          alpha: _rng.rangeDouble(0.14, 0.36),
          driftSpeedY: _rng.rangeDouble(18.0, 42.0),
        ),
      );
    }
    for (var i = 0; i < 6; i++) {
      _markerPainters.add(TextPainter(textDirection: ui.TextDirection.ltr));
    }
    _generator = SeededTrenchGenerator(
      seed: seed,
      leftWallX: wallWidth,
      rightWallX: GameConstants.logicalViewportWidth - wallWidth,
    );
    sonarPingWave.attachProgram(shaderCache?.sonarRippleProgram);
    darknessLayer = TrenchDarknessLayer(
      pod: pod,
      pool: spirePool,
      sonarPingWave: sonarPingWave,
      spotlightProgram: shaderCache?.spotlightProgram,
    );
    siltCloudOverlay.attachProgram(shaderCache?.siltCloudProgram);
    _empPool = List<EmpDepthCharge>.generate(
      4,
      (_) => EmpDepthCharge(
        targetPodXProvider: () => pod.position.x,
        targetPodYProvider: () => pod.position.y,
      ),
    );
    add(pod);
    add(darknessLayer);
    add(sonarPingWave);
    add(sparkLayer);
    add(siltCloudOverlay);
    _spawnAheadIfNeeded();
  }

  /// Applies a Tactical Countermeasure polymorphically via `SabotageModuleSpec`.
  void applySabotage(SabotageModuleId moduleId, {double? targetXOverride}) {
    final spec = SabotageRegistry.of(moduleId);
    spec.applyEffect(this, spec, targetXOverride: targetXOverride);
  }

  @override
  void triggerSiltCloud(double durationSec) {
    siltCloudOverlay.trigger(durationSec: durationSec);
  }

  @override
  void triggerGyroScramble(double durationSec) {
    pod.applyGyroScramble(durationSec: durationSec);
  }

  @override
  void triggerPressureShear(double durationSec) {
    pressureShearTimer = durationSec;
  }

  @override
  void triggerPhantomEcho(double durationSec) {
    phantomEchoTimer = durationSec;
    _spawnPhantomEchoes(durationSec: durationSec);
  }

  @override
  void spawnEmpDepthCharge({double? targetXOverride}) {
    _spawnEmpMine(xOverride: targetXOverride);
  }

  void _spawnPhantomEchoes({required double durationSec}) {
    final baseY = pod.position.y;
    for (var i = 0; i < 4; i++) {
      for (final slot in _fakeEchoPool) {
        if (!slot.inUse) {
          slot.inUse = true;
          final isThermal = i == 3;
          final fx = isThermal
              ? wallWidth
              : _rng.rangeDouble(
                  wallWidth + 24.0,
                  GameConstants.logicalViewportWidth - wallWidth - 74.0,
                );
          slot.configure(
            x: fx,
            y: baseY + 180.0 + i * 85.0,
            width: isThermal ? 130.0 : 48.0,
            height: isThermal ? 24.0 : 84.0,
            isThermal: isThermal,
            durationSec: durationSec,
          );
          add(slot);
          break;
        }
      }
    }
  }

  void _spawnEmpMine({double? xOverride}) {
    for (final mine in _empPool) {
      if (!mine.inUse) {
        mine.inUse = true;
        mine.configure(
          x: xOverride ?? pod.position.x,
          y: pod.position.y + EmpDepthCharge.spawnAheadDistancePx,
          sprite: spriteCache?.empMine,
          callback: (didHitPod, mx, my) {
            sparkLayer.emitDamageBurst(mx, my);
            if (didHitPod) {
              pod.applyEmpDisable();
              onEmpImpact?.call(
                GameConstants.empDetonationDamagePsi *
                    pod.hullStats.damageTakenMultiplier,
              );
            }
          },
        );
        add(mine);
        break;
      }
    }
  }

  /// Triggers an active Sonar Ping from the pod's current position:
  /// - Expands golden waveform ring to 320px
  /// - Reveals rocks, ore, and vents for 3.0s
  /// - Disperses Jelly-Swarms in radius and clears pod slow
  /// - Clears active Silt Cloud for 2.0s
  void fireSonarPing() {
    final px = pod.position.x;
    final py = pod.position.y;
    sonarPingWave.trigger(px, py);
    pod.clearJellySlow();
    siltCloudOverlay.clearBySonar(durationSec: 2.0);

    const maxRadiusSq =
        GameConstants.sonarMaxRadiusPx * GameConstants.sonarMaxRadiusPx;

    final spires = spirePool.activeSpires;
    for (var i = 0; i < spires.length; i++) {
      final s = spires[i];
      final dx = (s.position.x + s.size.x * 0.5) - px;
      final dy = (s.position.y + s.size.y * 0.5) - py;
      if (dx * dx + dy * dy <= maxRadiusSq) {
        s.sonarRevealTimer = GameConstants.sonarRevealDurationSeconds;
      }
    }

    final ores = spirePool.activeOres;
    for (var i = 0; i < ores.length; i++) {
      final o = ores[i];
      final dx = o.position.x - px;
      final dy = o.position.y - py;
      if (dx * dx + dy * dy <= maxRadiusSq) {
        o.sonarRevealTimer = GameConstants.sonarRevealDurationSeconds;
      }
    }

    final vents = spirePool.activeVents;
    for (var i = 0; i < vents.length; i++) {
      final v = vents[i];
      final dx = (v.position.x + v.size.x * 0.5) - px;
      final dy = (v.position.y + v.size.y * 0.5) - py;
      if (dx * dx + dy * dy <= maxRadiusSq) {
        v.sonarRevealTimer = GameConstants.sonarRevealDurationSeconds;
      }
    }

    final jellies = spirePool.activeJellies;
    for (var i = 0; i < jellies.length; i++) {
      final j = jellies[i];
      if (j.dispersed) continue;
      final dx = j.position.x - px;
      final dy = j.position.y - py;
      if (dx * dx + dy * dy <= maxRadiusSq) {
        j.disperseBySonar();
        sparkLayer.emitBurst(
          x: j.position.x,
          y: j.position.y,
          color: HadalColors.sonarSpecular,
          count: 8,
        );
      }
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    final clampedDt = dt.clamp(0.0, GameConstants.maxPhysicsDtSeconds);
    if (pressureShearTimer > 0.0) {
      pressureShearTimer = (pressureShearTimer - clampedDt).clamp(0.0, 10.0);
    }
    if (phantomEchoTimer > 0.0) {
      phantomEchoTimer = (phantomEchoTimer - clampedDt).clamp(0.0, 10.0);
    }

    // Smoothly animate Pressure Shear wall crush (30% total playable width shrink)
    // or Sudden Death 180px narrow chasm convergence.
    final playable = GameConstants.logicalViewportWidth - wallWidth * 2;
    final double targetInset;
    if (isSuddenDeathChasm) {
      targetInset = ((playable - GameConstants.suddenDeathChasmWidthPx) * 0.5)
          .clamp(0.0, playable * 0.45);
    } else if (pressureShearTimer > 0.0) {
      final shrinkFraction = 0.30 * (1.0 - pod.hullStats.pressureShearReduction);
      targetInset = playable * shrinkFraction * 0.5;
    } else {
      targetInset = 0.0;
    }
    _currentShearInsetPx +=
        (targetInset - _currentShearInsetPx) *
        (clampedDt * 8.0).clamp(0.0, 1.0);
    pod.leftWallX = wallWidth + _currentShearInsetPx;
    pod.rightWallX =
        GameConstants.logicalViewportWidth - wallWidth - _currentShearInsetPx;

    for (var i = 0; i < _marineSnow.length; i++) {
      final flake = _marineSnow[i];
      flake.offsetY -= flake.driftSpeedY * clampedDt;
      if (flake.offsetY < -440.0) {
        flake.offsetY = 580.0;
      }
    }
    _spawnAheadIfNeeded();
    // Recycle obstacles > 200px above camera top edge (pod sits at ~34% height)
    spirePool.recycleAbove(pod.position.y - 520.0);

    _evaluateProximityInteractions(clampedDt);
  }

  void _evaluateProximityInteractions(double dt) {
    const podHalfW = GameConstants.podHitboxWidthPx * 0.5;
    const podHalfH = GameConstants.podHitboxHeightPx * 0.5;
    final px = pod.position.x;
    final py = pod.position.y;

    // 1. Aether-Ore Direct & Graze Bonus
    final ores = spirePool.activeOres;
    for (var i = 0; i < ores.length; i++) {
      final ore = ores[i];
      final outcome = ore.evaluatePodProximity(px, py, podHalfW);
      if (outcome == 1) {
        sparkLayer.emitBurst(
          x: ore.position.x,
          y: ore.position.y,
          color: HadalColors.aetherOreHalo,
        );
        onOreCollected?.call(isGraze: false);
      } else if (outcome == 2) {
        sparkLayer.emitGrazeBurst(ore.position.x, ore.position.y);
        onOreCollected?.call(isGraze: true);
      }
    }

    // 2. Thermal Vent continuous plume drain
    var thermalHit = false;
    final vents = spirePool.activeVents;
    for (var i = 0; i < vents.length; i++) {
      if (vents[i].overlapsActivePlume(px, py, podHalfW, podHalfH)) {
        thermalHit = true;
        break;
      }
    }
    isTakingThermalDamage = thermalHit;
    if (thermalHit) {
      final drain =
          GameConstants.thermalVentDamagePsiPerSec *
          pod.hullStats.damageTakenMultiplier *
          dt;
      onThermalDrain?.call(drain);
    }

    // 3. Bioluminescent Jelly-Swarm contact
    final jellies = spirePool.activeJellies;
    for (var i = 0; i < jellies.length; i++) {
      final jelly = jellies[i];
      if (jelly.checkPodContact(px, py, podHalfW)) {
        pod.applyJellySlow();
        sparkLayer.emitBurst(
          x: jelly.position.x,
          y: jelly.position.y,
          color: const Color(0xFF22D3EE),
          count: 10,
        );
        onJellyHit?.call();
      }
    }
  }

  void spawnDebugHazardCluster() {
    final baseY = pod.position.y;
    final spire = spirePool.acquire()
      ..configure(
        x: wallWidth,
        y: baseY + 200.0,
        width: 96.0,
        height: 92.0,
        tipBias: 0.5,
        isLeftAttached: true,
      );
    add(spire);

    final ore = spirePool.acquireOre()
      ..configure(
        x: GameConstants.logicalViewportWidth * 0.5 + 36.0,
        y: baseY + 240.0,
        grazeRadiusMultiplier: pod.hullStats.grazeRadiusMultiplier,
        oreSprite: spriteCache?.aetherOre,
      );
    add(ore);

    final vent = spirePool.acquireVent()
      ..configure(
        x: GameConstants.logicalViewportWidth - wallWidth - 155.0,
        y: baseY + 310.0,
        isLeftWall: false,
        initialPhaseOffset: 2.9, // Starts immediately active
      );
    add(vent);

    final jelly = spirePool.acquireJelly()
      ..configure(
        x: GameConstants.logicalViewportWidth * 0.5 - 24.0,
        y: baseY + 260.0,
        phaseOffset: 0.0,
      );
    add(jelly);
  }

  void _spawnAheadIfNeeded() {
    final spawnHorizonY = pod.position.y + 960.0;
    while (_generator.nextChunkStartY < spawnHorizonY) {
      final bundle = _generator.generateNextChunkBundle();
      for (var i = 0; i < bundle.spires.length; i++) {
        final spec = bundle.spires[i];
        final spire = spirePool.acquire()
          ..configure(
            x: spec.x,
            y: spec.y,
            width: spec.width,
            height: spec.height,
            tipBias: spec.tipBias,
            isLeftAttached: spec.isLeftAttached,
          );
        add(spire);
      }
      for (var i = 0; i < bundle.ores.length; i++) {
        final spec = bundle.ores[i];
        final ore = spirePool.acquireOre()
          ..configure(
            x: spec.x,
            y: spec.y,
            grazeRadiusMultiplier: pod.hullStats.grazeRadiusMultiplier,
            oreSprite: spriteCache?.aetherOre,
          );
        add(ore);
      }
      for (var i = 0; i < bundle.vents.length; i++) {
        final spec = bundle.vents[i];
        final vent = spirePool.acquireVent()
          ..configure(
            x: spec.x,
            y: spec.y,
            isLeftWall: spec.isLeftWall,
            initialPhaseOffset: spec.phaseOffset,
          );
        add(vent);
      }
      for (var i = 0; i < bundle.jellies.length; i++) {
        final spec = bundle.jellies[i];
        final jelly = spirePool.acquireJelly()
          ..configure(x: spec.x, y: spec.y, phaseOffset: spec.phaseOffset);
        add(jelly);
      }
    }
  }

  @override
  void render(Canvas canvas) {
    final camY = pod.position.y;
    const viewTop = -500.0;
    const viewBottom = 600.0;
    const w = GameConstants.logicalViewportWidth;

    // 1. Distant Trench Ridge Layer (0.25x parallax)
    _drawParallaxWall(
      canvas: canvas,
      camY: camY,
      parallax: 0.25,
      baseWidth: 52.0,
      isLeft: true,
      paint: _distantPaint,
    );
    _drawParallaxWall(
      canvas: canvas,
      camY: camY,
      parallax: 0.25,
      baseWidth: 52.0,
      isLeft: false,
      paint: _distantPaint,
      totalWidth: w,
    );

    // 2. Midground Canyon Layer (0.55x parallax)
    _drawParallaxWall(
      canvas: canvas,
      camY: camY,
      parallax: 0.55,
      baseWidth: 36.0,
      isLeft: true,
      paint: _midgroundPaint,
    );
    _drawParallaxWall(
      canvas: canvas,
      camY: camY,
      parallax: 0.55,
      baseWidth: 36.0,
      isLeft: false,
      paint: _midgroundPaint,
      totalWidth: w,
    );

    // 3. Foreground Basalt Walls + 1.5px Rim-Light (narrows inward on Pressure Shear)
    final fgTop = camY + viewTop;
    final fgHeight = viewBottom - viewTop;
    final effectiveWallWidth = wallWidth + _currentShearInsetPx;

    canvas.drawRect(
      Rect.fromLTWH(0, fgTop, effectiveWallWidth, fgHeight),
      _fgWallPaint,
    );
    canvas.drawLine(
      Offset(effectiveWallWidth, fgTop),
      Offset(effectiveWallWidth, fgTop + fgHeight),
      _rimPaint,
    );

    canvas.drawRect(
      Rect.fromLTWH(
        w - effectiveWallWidth,
        fgTop,
        effectiveWallWidth,
        fgHeight,
      ),
      _fgWallPaint,
    );
    canvas.drawLine(
      Offset(w - effectiveWallWidth, fgTop),
      Offset(w - effectiveWallWidth, fgTop + fgHeight),
      _rimPaint,
    );

    // 4. Scrolling Depth Markers along the shaft edge
    _drawDepthMarkers(canvas, camY, w);

    // 5. Ambient Marine-Snow depth particles inside the shaft
    for (var i = 0; i < _marineSnow.length; i++) {
      final flake = _marineSnow[i];
      final y = camY + flake.offsetY;
      _snowPaint.color = HadalColors.textSecondary.withValues(
        alpha: flake.alpha,
      );
      canvas.drawCircle(Offset(flake.x, y), flake.radius, _snowPaint);
    }

    super.render(canvas);
  }

  void _drawParallaxWall({
    required Canvas canvas,
    required double camY,
    required double parallax,
    required double baseWidth,
    required bool isLeft,
    required Paint paint,
    double totalWidth = GameConstants.logicalViewportWidth,
  }) {
    final loopHeight = _parallaxSegmentCount * _segmentHeight;
    final scrolled = camY * (1.0 - parallax);
    final startY = camY - 520.0;
    final baseTile = (startY - scrolled) ~/ loopHeight;
    final originY = scrolled + baseTile * loopHeight;

    _wallPath.reset();
    if (isLeft) {
      _wallPath.moveTo(0, originY);
      for (var rep = 0; rep < 2; rep++) {
        for (var i = 0; i < _parallaxSegmentCount; i++) {
          final y = originY + (rep * loopHeight) + (i * _segmentHeight);
          final x = baseWidth + _leftOffsets[i];
          _wallPath.lineTo(x, y);
        }
      }
      _wallPath
        ..lineTo(0, originY + loopHeight * 2)
        ..close();
    } else {
      _wallPath.moveTo(totalWidth, originY);
      for (var rep = 0; rep < 2; rep++) {
        for (var i = 0; i < _parallaxSegmentCount; i++) {
          final y = originY + (rep * loopHeight) + (i * _segmentHeight);
          final x = totalWidth - (baseWidth + _rightOffsets[i]);
          _wallPath.lineTo(x, y);
        }
      }
      _wallPath
        ..lineTo(totalWidth, originY + loopHeight * 2)
        ..close();
    }

    canvas.drawPath(_wallPath, paint);
  }

  void _drawDepthMarkers(Canvas canvas, double camY, double width) {
    final firstIndex = ((camY - 450.0) / _markerSpacingPx).floor();
    if (firstIndex != _lastBakedBaseIndex) {
      _lastBakedBaseIndex = firstIndex;
      for (var i = 0; i < _markerPainters.length; i++) {
        final idx = firstIndex + i;
        final meters = 1000 + (idx * 25);
        _markerPainters[i]
          ..text = TextSpan(
            text: '-${meters}M',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: HadalColors.textMuted,
            ),
          )
          ..layout();
      }
    }

    for (var i = 0; i < _markerPainters.length; i++) {
      final y = (firstIndex + i) * _markerSpacingPx;
      canvas.drawLine(
        Offset(wallWidth, y),
        Offset(wallWidth + 10, y),
        _depthTickPaint,
      );
      _markerPainters[i].paint(canvas, Offset(wallWidth + 14, y - 5));
    }
  }
}

class _MarineSnowFlake {
  _MarineSnowFlake({
    required this.x,
    required this.offsetY,
    required this.radius,
    required this.alpha,
    required this.driftSpeedY,
  });

  final double x;
  double offsetY;
  final double radius;
  final double alpha;
  final double driftSpeedY;
}
