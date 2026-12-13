import 'dart:io' show GZipCodec;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/events.dart';
import 'package:flutter/animation.dart' show Curves;
import 'package:flame/game.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show KeyEventResult;
import 'package:google_fonts/google_fonts.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/features/descent/render/descent_art.dart';
import 'package:hadal/features/descent/render/descent_hud_model.dart';
import 'package:hadal/features/descent/render/descent_palette.dart';
import 'package:hadal/features/descent/render/fx_system.dart';
import 'package:hadal/features/descent/render/ocean_water.dart';
import 'package:hadal/features/descent/render/powerup_fx.dart';
import 'package:hadal/features/descent/render/ship_model.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/ocean_course.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/trench_track.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart' show ShipId, ShipSpecial, ShipSpecialInfo;
import 'package:hadal/features/descent/ui/ship_model_view.dart'
    show shipHullColor, shipModelAsset;

part 'course_mesh.dart';
part 'structure_mesh.dart';
part 'water_fx.dart';
part 'trench_3d.dart';

class RaceConfig {
  const RaceConfig({
    required this.seed,
    required this.setups,
    this.label = 'DESCENT',
    this.isDaily = false,
    this.mode = RaceMode.race,
    this.timeLimit = 0,
    this.eventId,
    this.ocean = OceanId.sunlitShelf,
  });

  final int seed;

  /// Which ocean world the race is held in (V3-4).
  final OceanId ocean;
  final List<RacerSetup> setups;
  final String label;
  final bool isDaily;
  final RaceMode mode;
  final double timeLimit;

  /// Career event id (null = quick race / daily).
  final String? eventId;

  bool get hasHuman => setups.any((s) => s.isHuman);
}

/// Additive glow sprites batched into a single draw call per frame.
class _GlowBatch {
  _GlowBatch(this.image, {this.capacity = 320})
    : _t = Float32List(capacity * 4),
      _r = Float32List(capacity * 4),
      _c = Int32List(capacity) {
    for (var i = 0; i < capacity; i++) {
      _r[i * 4 + 2] = image.width.toDouble();
      _r[i * 4 + 3] = image.height.toDouble();
    }
    _half = image.width / 2;
  }

  final ui.Image image;
  final int capacity;
  final Float32List _t;
  final Float32List _r;
  final Int32List _c;
  late final double _half;
  int _n = 0;
  final Paint _paint = Paint()..blendMode = BlendMode.plus;

  void add(double x, double y, double radius, Color color) {
    if (_n >= capacity) return;
    final s = radius / _half;
    final o = _n * 4;
    _t[o] = s;
    _t[o + 1] = 0;
    _t[o + 2] = x - _half * s;
    _t[o + 3] = y - _half * s;
    _c[_n] = color.toARGB32();
    _n++;
  }

  void flush(Canvas canvas) {
    if (_n == 0) return;
    canvas.drawRawAtlas(
      image,
      Float32List.sublistView(_t, 0, _n * 4),
      Float32List.sublistView(_r, 0, _n * 4),
      Int32List.sublistView(_c, 0, _n),
      BlendMode.modulate,
      null,
      _paint,
    );
    _n = 0;
  }
}

class _PodVisual {
  _PodVisual(
    this.image,
    this.width,
    this.height,
    this.color,
    this.tag, {
    this.tint = 0,
  });
  final int tint;
  late final Paint? tintPaint = tint == 0
      ? null
      : (Paint()
          ..filterQuality = FilterQuality.medium
          ..colorFilter = ColorFilter.mode(Color(tint), BlendMode.srcATop));
  final ui.Image image;
  final double width;
  final double height;
  final Color color;
  final TextPainter? tag;
  late final Rect src = Rect.fromLTWH(
    0,
    0,
    image.width.toDouble(),
    image.height.toDouble(),
  );
  late final Path cone = Path()
    ..moveTo(-6, height / 2 - 6)
    ..lineTo(6, height / 2 - 6)
    ..lineTo(78, height / 2 + 240)
    ..lineTo(-78, height / 2 + 240)
    ..close();
  late final Paint conePaint = Paint()
    ..blendMode = BlendMode.plus
    ..shader = ui.Gradient.linear(
      Offset(0, height / 2 - 6),
      Offset(0, height / 2 + 240),
      const [Color(0x30FFE6B0), Color(0x00FFE6B0)],
    );
}

class DescentGame extends FlameGame with KeyboardEvents {
  DescentGame({
    required RaceConfig config,
    this.onRaceComplete,
    HadalAudioEngine? audio,
  }) : _config = config,
       _audio = audio ?? HadalAudioEngine.instance;

  RaceConfig _config;
  RaceConfig get config => _config;
  final void Function(RaceOutcome outcome)? onRaceComplete;
  final HadalAudioEngine _audio;
  final DescentHudModel hud = DescentHudModel();

  late RaceSim sim;
  late DescentArt art;
  bool _artLoaded = false;
  late FxSystem fx;
  late _GlowBatch _glow;
  final List<_PodVisual> _pods = [];
  final Cam3D _cam = Cam3D();
  late _Trench3D _r3;
  CourseMeshes? _meshes;
  ui.Image? _caustics;
  static ui.Image? _causticsCache;
  late final _Bubbles _bubbles = _Bubbles();
  final List<_FishSchool> _schools = [];
  double _bubbleTick = 0;

  // Wing-tip trail history per racer: 12 samples × (left xyz, right xyz).
  static const int _trailN = 8;
  final List<Float32List> _trails = List.generate(8, (_) => Float32List(_trailN * 6));
  final List<int> _trailCount = List.filled(8, 0);
  double _trailClock = 0;
  bool _finalStretch = false;
  ui.Image? _detail;
  ui.Image? _sand;
  static final Map<OceanId, CourseCurve> _curves = {};
  static CourseMeshes? _meshCache;
  static ui.Image? _detailCache;
  static ui.Image? _sandCache;
  final List<_Creature3D> _creatures = [];
  final Paint _faunaPaint = Paint()..filterQuality = FilterQuality.low;

  double _acc = 0;
  double _trauma = 0;
  double _hitStop = 0;

  // Cinematic impact (your attack landed): slow motion, camera punch-in,
  // flash; the victim tumbles and burns (trench_3d spin + smoke here).
  double _slowmo = 0, _slowmoLen = 1;
  double _punch = 0;
  double _flash = 0;
  Color _flashColor = const Color(0xFFFFFFFF);
  final Map<int, double> _burnUntil = {};
  double _lastSwarmCine = -9;

  /// Your hit on racer [victim]: [big] for knockouts (hull breach).
  void _cinematicHit(int victim, Color color, {bool big = false}) {
    final r = sim.racers[victim];
    final h = r.h;
    _slowmoLen = big ? 0.75 : 0.42;
    _slowmo = _slowmoLen;
    _punch = big ? 1.0 : 0.7;
    _flash = big ? 0.55 : 0.3;
    _flashColor = Color.lerp(color, const Color(0xFFFFFFFF), 0.5)!;
    _burnUntil[victim] = _clock + (big ? 2.2 : 1.1);
    _r3.spin(victim, big ? 2 : 1);
    // The blast: dome + shock rings, a second ring, sparks and hull debris.
    _r3.spawnFx(PowerUp.apexTrident, PowerUpPart.blast, r.x, r.y, h, life: big ? 0.8 : 0.55, r0: 20, r1: big ? 240 : 150, follow: victim);
    _r3.spawnFx(PowerUp.stingerSwarm, PowerUpPart.blast, r.x, r.y, h, life: big ? 0.9 : 0.6, r0: 30, r1: big ? 300 : 190, follow: victim);
    fx.emit(r.x, r.y, count: big ? 70 : 44, color: color, speed: big ? 520 : 400, size: 9, life: 0.7);
    fx.emit(r.x, r.y, count: big ? 40 : 24, color: const Color(0xFFFFF1C8), speed: 300, size: 5, life: 0.5);
    fx.emit(r.x, r.y, count: big ? 30 : 16, color: const Color(0xFF39434C), speed: 260, size: 10, life: 1.1); // debris
    _sfx(HadalSfx.explosion, gap: 60);
    _shake(big ? 0.85 : 0.55);
    HapticFeedback.heavyImpact();
  }
  double _clock = 0;
  double _hudTimer = 0;
  int _bgBucket = -1;
  bool _reported = false;
  final math.Random _shakeRand = math.Random(3);

  final Paint _bgPaint = Paint();
  final Paint _vignette = Paint();
  final Paint _fill = Paint();
  final Paint _stroke = Paint()..style = PaintingStyle.stroke;
  final Path _scratch = Path();

  late final Paint _inkPaint = Paint()
    ..shader = ui.Gradient.radial(
      Offset.zero,
      1,
      [
        DescentColors.ink.withValues(alpha: 0.92),
        DescentColors.ink.withValues(alpha: 0.6),
        DescentColors.ink.withValues(alpha: 0),
      ],
      const [0.0, 0.55, 1.0],
    );
  late final Paint _inkOverlay = Paint()..shader = _inkPaint.shader;
  final Paint _urchinPaint = Paint()
    ..filterQuality = FilterQuality.medium
    ..colorFilter = const ColorFilter.mode(
      Color(0x8C3DDC97),
      BlendMode.srcATop,
    );

  bool get hasHuman => _config.hasHuman;

  /// (camX, camY, camH) — for snapshot debugging.
  (double, double, double) get debugCamera => (_cam.x, _cam.y, _cam.h);

  /// Render interpolation factor between the last two sim steps (debugging).
  double get debugAlpha => (_acc / RaceSim.dt).clamp(0.0, 1.0);

  /// The chase camera (tests and tooling).
  Cam3D get debugCam => _r3.cam;

  /// Ocean water preset at the camera (biome-blended) for the lens shader.
  /// Safe before the game has loaded (the lens asks from its first frame:
  /// reading `_r3` then threw and blanked the race on device).
  WaterPreset get waterPreset => _r3Ready ? _r3.waterPreset : WaterPreset.tiers.first;

  /// The 3D renderer exists (set at the end of loading; Flame's own
  /// isLoaded is not set when onLoad is driven directly, e.g. in tests).
  bool _r3Ready = false;

  /// 0 cruise .. 1 boost / surge / warp, smoothed (lens speed streaks).
  double lensSpeed = 0;
  Racer? get human => sim.human;

  // ------------------------------------------------------------- lifecycle

  @override
  Color backgroundColor() => const Color(0xFF04070B);

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    // 3D hulls load in parallel (cached after the first race); if one fails
    // that racer falls back to the legacy jet, then to the painted sprites.
    final modelF = Future.wait([
      ShipModel.load().then<void>((_) {}, onError: (Object _) {}),
      for (final id in ShipId.values)
        for (final far in const [false, true])
          ShipModel.loadAsset(shipModelAsset(id, far: far)).then<void>((_) {}, onError: (Object _) {}),
      for (final a in PowerUpFx.allAssets) ShipModel.loadAsset(a).then<void>((_) {}, onError: (Object _) {}),
      OceanWater.load().then<void>((_) {}, onError: (Object _) {}),
    ]);
    art = await DescentArt.load();
    try {
      final data = await rootBundle.load('assets/ocean_water/lens_caustics.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      _lensCaustics = (await codec.getNextFrame()).image;
    } catch (_) {}
    await modelF;
    // Baked set-piece meshes (every ocean's structures) + detail textures.
    final course = OceanCourse.instance;
    try {
      _meshCache ??= await CourseMeshes.load(course);
      _detailCache ??= await _loadImage('assets/ocean/detail.png');
      _sandCache ??= await _loadImage('assets/ocean/sand.png');
      _causticsCache ??= await _loadImage('assets/ocean/caustics.png');
    } catch (_) {
      // Missing assets: roads still render; set pieces fall back to nothing.
    }
    // Road structures (helixes...) of the ocean being raced.
    await StructureMesh.loadFor(OceanCourse.of(_config.ocean));
    _meshes = _meshCache;
    _detail = _detailCache;
    _sand = _sandCache;
    _caustics = _causticsCache;
    _artLoaded = true;
    fx = FxSystem(art.glow, capacity: 900);
    _glow = _GlowBatch(art.glow);
    _r3 = _Trench3D(this);
    _r3Ready = true;
    if (hasHuman) {
      await _audio.preloadV2();
      _audio.playMusic(HadalMusic.raceA);
    }
    _startRace(_config);
  }

  static Future<ui.Image> _loadImage(String asset) async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    return (await codec.getNextFrame()).image;
  }

  void _startRace(RaceConfig config) {
    _config = config;
    sim = RaceSim(
      seed: config.seed,
      setups: config.setups,
      mode: config.mode,
      timeLimit: config.timeLimit,
      ocean: config.ocean,
    );
    // Each ocean has its own course loop (curve), built once.
    final course = sim.track.course;
    _cam.curve = _curves[course.id] ??= CourseCurve(course);
    _spawnCreatures(config.seed);
    _pods.clear();
    for (final rc in sim.racers) {
      final img = art.pods[rc.loadout.ship.sprite]!;
      const w = 30.0;
      final h = w * img.height / img.width;
      TextPainter? tag;
      if (!rc.isHuman) {
        tag = TextPainter(
          text: TextSpan(
            text: rc.callsign,
            style: GoogleFonts.exo2(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.4,
              color: Color(rc.pilot.colorArgb).withValues(alpha: 0.9),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
      }
      _pods.add(
        _PodVisual(
          img,
          w,
          h,
          Color(rc.pilot.colorArgb),
          tag,
          tint: rc.loadout.ship.tintArgb,
        ),
      );
    }
    fx.clear();
    _acc = 0;
    _reported = false;
    _finalStretch = false;
    _trailCount.fillRange(0, _trailCount.length, 0);
    _bubbles.clear();
    _schools.clear();
    for (var y = 1500.0; y < course.length - 600; y += 1700) {
      final yy = y + hash01(y.toInt(), 5) * 600;
      _schools.add(_FishSchool(yy, sim.track.lineXAt(yy) + (hash01(yy.toInt(), 9) - 0.5) * 420, 90 + hash01(yy.toInt(), 13) * 170, yy.toInt()));
    }
    _hitStop = 0;
    _trauma = 0;
    hud.outcome.value = null;
    final focus = _focus();
    _cam.place(focus.x, focus.y - _cam.back, _cam.h);
    _cam.heading = _cam.curve.heading(_cam.y + 200);
    hud.sync(sim);
  }

  /// Sea giants that glide high over the trench (pass overhead as you dive).
  void _spawnCreatures(int seed) {
    _creatures.clear();
    final rng = math.Random(seed ^ 0xFA7A);
    final fin = sim.track.finishY;
    const poses = {
      'bg_sperm_whale': (-1.0, 0.72),
      'bg_sperm_whale_b': (-1.0, 0.72),
      'bg_hammerhead_shark': (1.0, -0.72),
    };
    for (var y = 2400.0; y < fin + 600; y += 1400 + rng.nextDouble() * 1400) {
      final p = y / fin;
      final pool = p < 0.38
          ? const ['bg_hammerhead_shark', 'bg_giant_oarfish', 'bg_sperm_whale']
          : p < 0.72
          ? const [
              'bg_sperm_whale_b',
              'bg_colossal_squid',
              'bg_giant_oarfish',
              'bg_hammerhead_shark',
            ]
          : const [
              'bg_abyssal_anglerfish',
              'bg_colossal_squid',
              'bg_giant_oarfish',
            ];
      final name = pool[rng.nextInt(pool.length)];
      final big = name.startsWith('bg_sperm') || name == 'bg_colossal_squid';
      final dir = rng.nextBool() ? 1.0 : -1.0;
      final pose = poses[name] ?? (0.0, 0.0);
      final flip = pose.$1 != 0 && pose.$1 != dir;
      _creatures.add(
        _Creature3D(
          name,
          y,
          340 + rng.nextDouble() * 220,
          dir > 0 ? -500 : 1100,
          dir,
          16 + rng.nextDouble() * 22,
          (big ? 360 : 190) * (0.8 + rng.nextDouble() * 0.4),
          flip ? -pose.$2 : pose.$2,
          flip,
        ),
      );
    }
  }

  /// Restart with a new config (e.g. "Race again").
  void restart(RaceConfig config) {
    if (config.hasHuman) _audio.playMusic(HadalMusic.raceA);
    _startRace(config);
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _cam.resize(size.x, size.y);
    _vignette.shader = ui.Gradient.radial(
      Offset(size.x / 2, size.y * 0.45),
      math.max(size.x, size.y) * 0.72,
      const [Color(0x00000000), Color(0x00000000), Color(0x99000000)],
      const [0.0, 0.55, 1.0],
    );
    _bgBucket = -1;
  }

  @override
  void onRemove() {
    _audio.setMuffled(false);
    // HUD notifiers are not disposed here: sibling HUD widgets may still be
    // detaching their listeners in this same frame. They are GC'd with the game.
    if (_artLoaded) art.dispose();
    super.onRemove();
  }

  // ------------------------------------------------------------------ input

  void setSteer(double v) {
    final h = sim.human;
    if (h != null) h.steer = v.clamp(-1.0, 1.0);
  }

  void setClimb(double v) {
    final h = sim.human;
    if (h != null) h.climb = v.clamp(-1.0, 1.0);
  }

  void pressRoll() => sim.human?.rollPressed = true;

  void setKnife(bool on) => sim.human?.knifeHeld = on;

  void pressBoost() => sim.human?.boostPressed = true;

  void pressItem() => sim.human?.itemPressed = true;

  void pressSpecial() => sim.human?.specialPressed = true;

  final Set<LogicalKeyboardKey> _keys = {};

  @override
  KeyEventResult onKeyEvent(
    KeyEvent event,
    Set<LogicalKeyboardKey> keysPressed,
  ) {
    _keys
      ..clear()
      ..addAll(keysPressed);
    final l =
        _keys.contains(LogicalKeyboardKey.arrowLeft) ||
        _keys.contains(LogicalKeyboardKey.keyA);
    final r =
        _keys.contains(LogicalKeyboardKey.arrowRight) ||
        _keys.contains(LogicalKeyboardKey.keyD);
    setSteer((r ? 1.0 : 0.0) - (l ? 1.0 : 0.0));
    final up = _keys.contains(LogicalKeyboardKey.arrowUp) || _keys.contains(LogicalKeyboardKey.keyW);
    final dn = _keys.contains(LogicalKeyboardKey.arrowDown) || _keys.contains(LogicalKeyboardKey.keyS);
    setClimb((up ? 1.0 : 0.0) - (dn ? 1.0 : 0.0));
    setKnife(_keys.contains(LogicalKeyboardKey.shiftLeft) || _keys.contains(LogicalKeyboardKey.shiftRight));
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.keyR) pressRoll();
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.space) pressBoost();
      if (event.logicalKey == LogicalKeyboardKey.keyX ||
          event.logicalKey == LogicalKeyboardKey.enter) {
        pressItem();
      }
    }
    return KeyEventResult.handled;
  }

  // ----------------------------------------------------------------- update

  Racer _focus() {
    final h = sim.human;
    if (h != null) return h;
    return sim.leader;
  }

  @override
  void update(double dt) {
    super.update(dt);
    final real = math.min(dt, 0.1);
    // Slow motion eases back to full speed over its length.
    var scale = 1.0;
    if (_slowmo > 0) {
      final k = (_slowmo / _slowmoLen).clamp(0.0, 1.0);
      scale = 1 - 0.72 * Curves.easeIn.transform(k);
      _slowmo -= real;
    }
    _punch = math.max(0, _punch - real * 2.2);
    _flash = math.max(0, _flash - real * 2.8);
    final frame = real * scale;
    _clock += frame;
    final me = sim.human;
    final fast = me != null && (me.boosting || me.surgeTimer > 0 || me.isUsing(ShipSpecial.zeroDragWarp)) ? 1.0 : 0.0;
    lensSpeed += (fast - lensSpeed) * math.min(1.0, frame * 5);

    if (_hitStop > 0) {
      _hitStop -= frame;
    } else {
      _acc += frame;
      var steps = 0;
      while (_acc >= RaceSim.dt && steps < 6) {
        sim.step();
        _handleEvents();
        _acc -= RaceSim.dt;
        steps++;
      }
      if (steps == 6) _acc = 0;
    }

    fx.update(frame);
    _emitContinuous(frame);
    _burnUntil.removeWhere((_, t) => t < _clock);
    for (final e in _burnUntil.entries) {
      final r = sim.racers[e.key];
      if (_shakeRand.nextDouble() < 0.7) {
        fx.emit(r.x, r.y - 30, count: 2, color: const Color(0x995A6670), speed: 60, size: 12, life: 0.9);
      }
      if (_shakeRand.nextDouble() < 0.35) {
        fx.emit(r.x, r.y - 20, count: 1, color: const Color(0xFFFFB054), speed: 140, size: 5, life: 0.4);
      }
    }
    _updateTrails(frame);
    _waterLife(frame);
    _trauma = math.max(0, _trauma - frame * 1.8);

    // Chase camera (cinematic swoop during the countdown).
    // Follow the same interpolated position the hull is drawn at: chasing
    // the raw 60 Hz sim position made the hull shake against the camera on
    // 90/120 Hz screens (worst at boost, where one sim step is ~25 units).
    final f = _focus();
    final a = (_acc / RaceSim.dt).clamp(0.0, 1.0);
    _r3.updateCamera(
      frame,
      f,
      sim.phase,
      sim.countdown,
      sim.postFinishTime,
      focusX: f.prevX + (f.x - f.prevX) * a,
      focusY: f.prevY + (f.y - f.prevY) * a,
      focusH: f.prevH + (f.h - f.prevH) * a,
    );

    final hh = sim.human;
    // Doc: music muffles underwater-style below 25 % hull and during a breach.
    _audio.setMuffled(
      hh != null && !hh.finished && sim.phase == RacePhase.racing && (hh.hullCritical || hh.breached),
    );
    if (hh != null && !_finalStretch && hh.y > sim.track.finishY - 4700) {
      _finalStretch = true;
      hud.showToast('FINAL STRETCH\nTHE LANTERN AWAITS', DescentColors.gold, big: true);
      _sfx(HadalSfx.current);
    }

    _hudTimer -= frame;
    if (_hudTimer <= 0) {
      _hudTimer = 0.1;
      hud.sync(sim);
      hud.zone.value = OceanCourse.biomeName(sim.track.course.sectionAt(f.y).biome);
      if (hasHuman &&
          sim.phase == RacePhase.racing &&
          sim.progressOf(f) > 0.66) {
        _audio.playMusic(HadalMusic.raceB);
      }
    }

    if (!hasHuman &&
        sim.racers.every((r) => r.finished) &&
        sim.postFinishTime > 2) {
      _startRace(RaceConfig(seed: _config.seed + 1, setups: _config.setups));
    }

    if (hasHuman &&
        !_reported &&
        sim.phase == RacePhase.finished &&
        sim.postFinishTime > 1.6) {
      _reported = true;
      final outcome = _buildOutcome();
      _audio.playSfx(
        outcome.place == 1 ? HadalSfx.stingerWin : HadalSfx.stingerLose,
      );
      _audio.playMusic(HadalMusic.menu);
      hud.outcome.value = outcome;
      onRaceComplete?.call(outcome);
    }
  }

  RaceOutcome _buildOutcome() {
    final standings = sim.finalStandings();
    final h = sim.human!;
    return RaceOutcome(
      place: standings.indexOf(h) + 1,
      time: h.finishTime ?? sim.projectedFinish(h),
      standings: [
        for (final r in standings)
          StandingEntry(
            callsign: r.isHuman ? 'YOU' : r.callsign,
            pilot: r.pilot,
            ship: r.loadout.ship,
            time: sim.projectedFinish(r),
            isHuman: r.isHuman,
            eliminated: r.eliminated,
          ),
      ],
      grazes: h.grazes,
      lumen: h.lumen,
      hitsLanded: h.hitsLanded,
      hitsTaken: h.hitsTaken,
      seed: _config.seed,
      mode: sim.mode,
      orbs: h.orbs,
      score: h.score,
      eliminated: h.eliminated,
      specials: h.specialsUsed,
      creatureGrazes: h.creatureGrazes,
      metres:
          ((h.y - DescentTuning.startY).clamp(0, sim.track.finishY) *
                  DescentTuning.metresPerPx)
              .round(),
    );
  }

  bool _onScreen(double y, [double pad = 120]) {
    final d = sim.track.gap(_cam.y, y);
    return d > -pad && d < Cam3D.drawDist * 0.7;
  }

  static String _shotLabel(WeaponType w) => switch (w) {
    WeaponType.cavitationTorpedo => 'TORPEDO',
    WeaponType.hydroShockNova => 'NOVA',
    WeaponType.trenchBouncerFlak => 'FLAK',
    WeaponType.vortexTowHarpoon => 'HOOK',
    WeaponType.bioluminescentSwarm => 'STINGERS',
    WeaponType.tridentBolt => 'TRIDENT',
  };

  void _shake(double amount) => _trauma = math.min(1.0, _trauma + amount);

  void _sfx(HadalSfx s, {int gap = 0}) {
    if (hasHuman) _audio.playSfx(s, minGapMs: gap);
  }

  String _name(int i) =>
      i >= 0 && i < sim.racers.length ? sim.racers[i].callsign : '';

  void _handleEvents() {
    final h = sim.human;
    final hi = h?.index ?? -99;
    for (var i = 0; i < sim.events.count; i++) {
      final e = sim.events[i];
      final mine = e.racer == hi;
      final byMe = e.other == hi && !mine;
      final visible = _onScreen(e.y);
      fx.emitH = e.h >= 0
          ? e.h
          : (e.racer >= 0 && e.racer < sim.racers.length ? sim.racers[e.racer].h : 60);
      switch (e.type) {
        case RaceEventType.barrelRoll:
          if (visible) {
            fx.ring(e.x, e.y, const Color(0x997DF9FF), grow: 160, life: 0.35);
            fx.emit(e.x, e.y - 30, count: 14, color: const Color(0xFFBFF8FF), speed: 200, life: 0.4, size: 5);
          }
          if (mine) _sfx(HadalSfx.boost, gap: 200);
        case RaceEventType.knifeThread:
          if (visible) {
            fx.ring(e.x, e.y, const Color(0xFF3CF5B6), grow: 260, life: 0.5);
            fx.emit(e.x, e.y, count: 30, color: const Color(0xFF9FFFE0), speed: 320, life: 0.6, size: 6);
          }
          if (mine) {
            _sfx(HadalSfx.current);
            _shake(0.15);
            hud.showToast('KNIFE EDGE!  +BOOST', const Color(0xFF3CF5B6), big: true);
          }
        case RaceEventType.ringPass:
          if (visible) {
            fx.ring(e.x, e.y, DescentColors.gold, grow: 220, life: 0.45);
            fx.emit(e.x, e.y, count: 18, color: const Color(0xFFFFE3A0), speed: 260, life: 0.45, size: 6);
          }
          if (mine) {
            _sfx(HadalSfx.graze, gap: 80);
            hud.showToast('RING  +BOOST', DescentColors.gold);
          }
        case RaceEventType.wingClip:
          if (visible && OceanWater.instance == null) _bubbles.burst(e.x, e.y, fx.emitH, 10, size: 3);
          if (visible) {
            fx.emit(e.x, e.y, count: 18, color: const Color(0xFFFFD27A), speed: 340, life: 0.45, size: 4, drag: 3);
          }
          if (mine) {
            _sfx(HadalSfx.scrape, gap: 160);
            _shake(0.28);
          }
        case RaceEventType.lap:
          break;
        case RaceEventType.hullCritical:
          if (mine) {
            hud.showToast('HULL CRITICAL', const Color(0xFFFF5A4E));
            _sfx(HadalSfx.hullCriticalAlarm, gap: 1500);
          }
        case RaceEventType.hullBreach:
          if (e.other == hi && !mine) {
            // You knocked them out.
            _cinematicHit(e.racer, const Color(0xFFFF7A3C), big: true);
            _r3.hitMarker(e.racer, 'KNOCKOUT', const Color(0xFFFF7A3C));
          }
          if (visible || mine) {
            fx.ring(e.x, e.y, const Color(0xFFFF7A3C), grow: 260, life: 0.5);
            fx.emit(e.x, e.y, count: 46, color: const Color(0xFFFFB054), speed: 380, life: 0.8, size: 8);
            fx.emit(e.x, e.y, count: 22, color: const Color(0xFFBFF8FF), speed: 200, life: 1.2, size: 5);
            _sfx(HadalSfx.explosion);
          }
          if (mine) {
            _shake(0.8);
            hud.showToast('HULL BREACH\nREBOOTING…', const Color(0xFFFF5A4E), big: true);
          } else if (visible) {
            hud.showToast('${_name(e.racer)} BREACHED', const Color(0xFFFFB054));
          }
        case RaceEventType.hullRebooted:
          if (mine) {
            hud.showToast('SYSTEMS ONLINE', const Color(0xFF9FFFE0));
            _sfx(HadalSfx.uiConfirm);
          }
        case RaceEventType.countdownTick:
          _sfx(HadalSfx.countdownBeep);
        case RaceEventType.dive:
          _sfx(HadalSfx.countdownGo);
          for (final r in sim.racers) {
            fx.ring(r.x, r.y, const Color(0x88BFF8FF), grow: 200);
          }
        case RaceEventType.launchBoost:
          fx.emit(
            e.x,
            e.y - 30,
            count: 26,
            color: DescentColors.gold,
            speed: 220,
            angle: -math.pi / 2,
            spread: 1.4,
          );
          if (mine) {
            hud.showToast('PERFECT LAUNCH', DescentColors.gold, big: true);
          }
        case RaceEventType.launchFoul:
          if (mine) {
            hud.showToast('TOO EARLY — ENGINE FLOODED', DescentColors.danger);
          }
        case RaceEventType.boost:
          final c = _pods[e.racer].color;
          fx.ring(e.x, e.y - 30, c, grow: 180);
          fx.emit(
            e.x,
            e.y - 34,
            count: 18,
            color: c,
            speed: 240,
            angle: -math.pi / 2,
            spread: 0.9,
          );
          if (mine) {
            _sfx(HadalSfx.boost);
            _shake(0.18);
          }
        case RaceEventType.graze:
          if (visible) {
            fx.emit(
              e.x,
              e.y,
              count: 12,
              color: DescentColors.gold,
              speed: 200,
              life: 0.5,
              size: 5,
            );
            fx.emit(
              e.x,
              e.y,
              count: 6,
              color: DescentColors.lumen,
              speed: 120,
              life: 0.7,
              size: 7,
            );
          }
          if (mine) _sfx(HadalSfx.graze, gap: 60);
        case RaceEventType.nearMiss:
          if (visible) {
            fx.emit(
              e.x,
              e.y,
              count: 6,
              color: const Color(0xFFEAF6FF),
              speed: 120,
              size: 4,
            );
          }
          if (mine) hud.showToast('NEAR MISS', const Color(0xFFEAF6FF));
        case RaceEventType.scrape:
          if (visible) {
            fx.emit(
              e.x,
              e.y,
              count: 12,
              color: const Color(0xFFFFB054),
              speed: 260,
              life: 0.4,
              size: 4,
              drag: 4,
            );
          }
          if (mine) {
            _sfx(HadalSfx.scrape, gap: 120);
            _shake(0.22);
          }
        case RaceEventType.headOn:
          if (visible && OceanWater.instance == null) _bubbles.burst(e.x, e.y, fx.emitH, 26, speed: 180, size: 4);
          if (visible) {
            fx.emit(
              e.x,
              e.y,
              count: 26,
              color: const Color(0xFFFFC27A),
              speed: 300,
              life: 0.55,
              size: 6,
            );
            fx.emit(e.x, e.y, count: 16, color: const Color(0xFF9FB4BE), speed: 220, life: 0.7, size: 7, drag: 2);
          }
          if (mine) {
            _sfx(HadalSfx.impact);
            _shake(0.6);
            _hitStop = 0.06;
            hud.showToast('IMPACT', DescentColors.danger);
          }
        case RaceEventType.bump:
          if (visible) {
            fx.emit(
              e.x,
              e.y,
              count: 10,
              color: const Color(0xFF9FF3FF),
              speed: 220,
              life: 0.35,
              size: 5,
            );
          }
          if (mine || e.other == hi) {
            _sfx(HadalSfx.bump, gap: 120);
            _shake(0.25);
          }
        case RaceEventType.pickup:
          if (visible) {
            // The pod bursts open: its device flashes outward and fades.
            final ph = e.h >= 0 ? e.h : sim.racers[e.racer].h;
            _r3.spawnFx(PowerUp.values[e.kind], PowerUpPart.core, e.x, e.y, ph, life: 0.3, r0: 22, r1: 60);
            fx.emit(e.x, e.y, count: 14, color: PowerUpFx.glow(PowerUp.values[e.kind]), speed: 240, size: 5, life: 0.4);
          }
          if (mine) {
            _sfx(HadalSfx.pickup);
            // No popup over the course: the HUD slot pops the 3D capsule of
            // exactly this power-up, in its colour.
            HapticFeedback.selectionClick();
          }
        case RaceEventType.weaponFire:
          final w = WeaponType.values[e.kind];
          if (mine || visible) {
            final snd = switch (w) {
              WeaponType.cavitationTorpedo => HadalSfx.torpedoFire,
              WeaponType.hydroShockNova => HadalSfx.nova,
              WeaponType.trenchBouncerFlak => HadalSfx.flakFire,
              WeaponType.vortexTowHarpoon => HadalSfx.harpoonFire,
              WeaponType.bioluminescentSwarm => HadalSfx.swarmFire,
              WeaponType.tridentBolt => HadalSfx.pwrTridentFire,
            };
            _sfx(snd, gap: 80);
          }
        case RaceEventType.itemUse:
          final pu = PowerUp.values[e.kind];
          if (mine) {
            // Unmistakable "fired": the device bursts out of your hull in its
            // colour, with a kick.
            _r3.spawnFx(pu, PowerUpPart.core, e.x, e.y, e.h >= 0 ? e.h : sim.racers[e.racer].h,
                life: 0.35, r0: 30, r1: 90, follow: e.racer);
            fx.emit(e.x, e.y + 40, count: 22, color: PowerUpFx.glow(pu), speed: 340, size: 6, life: 0.45);
            _shake(0.22);
          }
          if (mine || visible) {
            _sfx(switch (pu) {
              PowerUp.apexTrident => HadalSfx.pwrTridentFire,
              PowerUp.stingerSwarm => HadalSfx.pwrSwarmLaunch,
              PowerUp.helixNova => HadalSfx.pwrNovaLaunch,
              PowerUp.forceAegis => HadalSfx.pwrAegisOn,
              PowerUp.anchorVortex => HadalSfx.pwrAnchorDeploy,
              PowerUp.slipwarpSurge => HadalSfx.pwrSlipwarp,
              PowerUp.sonarDisruptor => HadalSfx.pwrDisruptorFire,
              PowerUp.pulsenetHook => HadalSfx.pwrHookFire,
            }, gap: 80);
          }
          if (visible) {
            switch (pu) {
              case PowerUp.slipwarpSurge:
                // Tear-out flash where the ship left; the warp bubble rides
                // the hull (trench_3d) while the surge lasts.
                _r3.spawnFx(PowerUp.slipwarpSurge, PowerUpPart.warp, e.x, e.y - PowerUpTuning.slipBlink, e.h,
                    life: 0.35, r0: 70, r1: 30);
                fx.emit(e.x, e.y, count: 18, color: const Color(0xFF9FF6FF), speed: 300, size: 5, life: 0.45);
              case PowerUp.forceAegis:
                fx.emit(e.x, e.y, count: 14, color: const Color(0xFFFFD27A), speed: 220, size: 4, life: 0.4);
              case PowerUp.anchorVortex:
                fx.emit(e.x, e.y - PowerUpTuning.anchorDropBehind, count: 16, color: const Color(0xFF7FF6FF), speed: 200, size: 5, life: 0.5);
              default:
                break;
            }
          }
          if (mine && pu == PowerUp.slipwarpSurge) _shake(0.3);
        case RaceEventType.aegisBlock:
          if (visible || mine) {
            // Kinetic ripple on the dome + the dome bursting outward.
            _r3.spawnFx(PowerUp.forceAegis, PowerUpPart.ripple, e.x, e.y, e.h, life: 0.4, r0: 30, r1: 80, follow: e.racer);
            _r3.spawnFx(PowerUp.forceAegis, PowerUpPart.shield, e.x, e.y, e.h, life: 0.45, r0: 66, r1: 120, follow: e.racer);
            fx.emit(e.x, e.y, count: 20, color: const Color(0xFFFFE6A8), speed: 260, size: 5, life: 0.4);
            _sfx(HadalSfx.pwrAegisDeflect, gap: 80);
          }
          if (mine) hud.showToast('AEGIS BLOCKED IT', const Color(0xFF9FFFE0));
          if (byMe) _r3.hitMarker(e.racer, 'BLOCKED', PowerUpFx.glow(PowerUp.forceAegis));
        case RaceEventType.anchored:
          if (mine) {
            hud.showToast('SNARED — BOOST OUT', const Color(0xFF8E7CFF));
            _sfx(HadalSfx.shock, gap: 400);
          }
          if (byMe) _r3.hitMarker(e.racer, 'SNARED', PowerUpFx.glow(PowerUp.anchorVortex));
        case RaceEventType.disrupted:
          if (mine || visible) _sfx(HadalSfx.pwrDisruptorHit, gap: 120);
          if (e.other >= 0) {
            _r3.spawnFx(PowerUp.sonarDisruptor, PowerUpPart.pulse, e.x, e.y, e.h,
                life: 0.3, r0: 22, r1: 34, from: e.other, to: e.racer);
          }
          if (mine) {
            _shake(0.35);
            hud.showToast('SONAR SCRAMBLED', const Color(0xFFFF5A4E), big: true);
          }
          if (byMe) _r3.hitMarker(e.racer, 'SCRAMBLED', PowerUpFx.glow(PowerUp.sonarDisruptor));
        case RaceEventType.shotHit:
        case RaceEventType.swarmHit:
        case RaceEventType.novaHit:
        case RaceEventType.towHit:
          if (e.type == RaceEventType.towHit && _r3.isNetHit(e.racer)) {
            _r3._netUntil[e.racer] = _clock + PowerUpTuning.hookStun;
          }
          if (visible) {
            final c = switch (e.type) {
              RaceEventType.swarmHit => const Color(0xFFFF9A3C),
              RaceEventType.novaHit => const Color(0xFFC6FF24),
              RaceEventType.towHit => const Color(0xFFA58BFF),
              _ => const Color(0xFF8FF8FF),
            };
            fx.emit(
              e.x,
              e.y,
              count: e.type == RaceEventType.swarmHit ? 8 : 22,
              color: c,
              speed: 260,
              size: 6,
            );
            final h = e.racer >= 0 ? sim.racers[e.racer].h : DescentTuning.cruiseAltitude;
            final kind = e.kind >= 0 && e.kind < WeaponType.values.length ? WeaponType.values[e.kind] : null;
            if (e.type == RaceEventType.swarmHit) {
              _r3.spawnFx(PowerUp.stingerSwarm, PowerUpPart.blast, e.x, e.y, h, life: 0.35, r0: 8, r1: 42);
            } else if (e.type == RaceEventType.shotHit &&
                (kind == WeaponType.tridentBolt || kind == WeaponType.cavitationTorpedo)) {
              _r3.spawnFx(PowerUp.apexTrident, PowerUpPart.blast, e.x, e.y, h, life: 0.45, r0: 12, r1: 64);
            } else if (e.type == RaceEventType.shotHit) {
              fx.ring(e.x, e.y, c, grow: 240);
            }
          }
          final label = switch (e.type) {
            RaceEventType.swarmHit => 'SWARM',
            RaceEventType.novaHit => 'NOVA',
            RaceEventType.towHit => 'HOOKED',
            _ => e.kind >= 0 ? _shotLabel(WeaponType.values[e.kind]) : 'HIT',
          };
          // Designer Cat 5 impact sounds (also heard when you land the hit).
          final hitKind = e.kind >= 0 && e.kind < WeaponType.values.length ? WeaponType.values[e.kind] : null;
          final impact = switch (e.type) {
            RaceEventType.swarmHit => HadalSfx.pwrSwarmHit,
            RaceEventType.towHit when _r3.isNetHit(e.racer) => HadalSfx.pwrHookStun,
            RaceEventType.shotHit when hitKind == WeaponType.tridentBolt => HadalSfx.pwrTridentHit,
            _ => null,
          };
          if (impact != null && (mine || byMe || visible)) _sfx(impact, gap: 90);
          if (mine) {
            final light = e.type == RaceEventType.swarmHit;
            _sfx(
              light
                  ? HadalSfx.shock
                  : (e.type == RaceEventType.towHit
                        ? HadalSfx.harpoonHit
                        : HadalSfx.hitTaken),
              gap: light ? 90 : 0,
            );
            _shake(light ? 0.2 : 0.65);
            if (!light) _hitStop = 0.06;
            if (e.other == hi) {
              hud.showToast(
                'CAUGHT IN YOUR OWN BLAST',
                DescentColors.danger,
                big: true,
              );
            } else {
              hud.showToast(
                e.type == RaceEventType.towHit
                    ? 'HARPOONED — YANKED BACK'
                    : '$label — HIT',
                DescentColors.danger,
                big: !light,
              );
            }
          } else if (byMe) {
            _sfx(
              e.type == RaceEventType.towHit
                  ? HadalSfx.harpoonHit
                  : HadalSfx.impact,
              gap: 90,
            );
            // On the rival, not over the course: crosshair + damage.
            final dmg = switch (e.type) {
              RaceEventType.swarmHit => PowerUpTuning.swarmDamage,
              RaceEventType.novaHit => PowerUpTuning.novaDamage,
              RaceEventType.towHit => 0.0, // 'HOOKED' reads better than -6
              _ => hitKind == WeaponType.tridentBolt ? PowerUpTuning.tridentDamage : 0.0,
            };
            final col = switch (e.type) {
              RaceEventType.swarmHit => PowerUpFx.glow(PowerUp.stingerSwarm),
              RaceEventType.novaHit => PowerUpFx.glow(PowerUp.helixNova),
              RaceEventType.towHit => PowerUpFx.glow(PowerUp.pulsenetHook),
              _ => PowerUpFx.glow(PowerUp.apexTrident),
            };
            _r3.hitMarker(e.racer, dmg > 0 ? '-${dmg.round()}' : label, col);
            // Cinematic for the blows that land hard (not each swarm missile).
            final heavy = e.type != RaceEventType.swarmHit || sim.time - _lastSwarmCine > 1.2;
            if (heavy) {
              if (e.type == RaceEventType.swarmHit) _lastSwarmCine = sim.time;
              _cinematicHit(e.racer, col);
            }
          }
        case RaceEventType.shotImpact:
          if (visible) {
            fx.emit(
              e.x,
              e.y,
              count: 10,
              color: const Color(0xFFFFE2A8),
              speed: 180,
              size: 5,
            );
          }
        case RaceEventType.flakBounce:
          if (visible) {
            fx.emit(
              e.x,
              e.y,
              count: 6,
              color: const Color(0xFF7DF9FF),
              speed: 160,
              size: 4,
            );
            _sfx(HadalSfx.ricochet, gap: 80);
          }
        case RaceEventType.jellyCleared:
          if (visible) {
            fx.emit(
              e.x,
              e.y,
              count: 18,
              color: const Color(0xFFC08BFF),
              speed: 200,
              size: 6,
              life: 0.8,
            );
            fx.ring(e.x, e.y, const Color(0xAAC08BFF), grow: 160);
          }
          if (visible) _sfx(HadalSfx.jellyZap, gap: 100);
          if (mine) hud.showToast('JELLY CLEARED', const Color(0xFFC08BFF));
        case RaceEventType.jellyShock:
          if (visible) {
            fx.emit(
              e.x,
              e.y,
              count: 20,
              color: DescentColors.jellyCore,
              speed: 240,
              size: 5,
            );
            fx.emit(
              e.x,
              e.y,
              count: 10,
              color: DescentColors.jellyRim,
              speed: 180,
              size: 4,
            );
          }
          if (mine) {
            _sfx(HadalSfx.jellyZap);
            _shake(0.3);
          }
        case RaceEventType.creatureShock:
          if (visible) {
            fx.emit(
              e.x,
              e.y,
              count: 26,
              color: const Color(0xFF9FE8FF),
              speed: 320,
              size: 5,
              life: 0.4,
            );
            fx.ring(e.x, e.y, const Color(0xCC9FE8FF), grow: 260);
          }
          if (mine) {
            _sfx(HadalSfx.shock);
            _shake(0.55);
            _hitStop = 0.05;
            hud.showToast(
              e.kind == 0
                  ? 'EEL SHOCK — BOOST DRAINED'
                  : 'STINGRAY SHOCK — BOOST DRAINED',
              DescentColors.danger,
              big: true,
            );
          }
        case RaceEventType.creatureGraze:
          if (visible) {
            fx.emit(
              e.x,
              e.y,
              count: 10,
              color: const Color(0xFF9FE8FF),
              speed: 160,
              size: 4,
            );
          }
          if (mine) {
            _sfx(HadalSfx.graze);
            hud.showToast(
              e.kind == 0 ? 'EEL GRAZE +BOOST' : 'RAY GRAZE +BOOST',
              const Color(0xFF9FE8FF),
            );
          }
        case RaceEventType.urchinBurst:
          if (visible) {
            fx.emit(
              e.x,
              e.y,
              count: 26,
              color: const Color(0xFF7CFFB2),
              speed: 220,
              size: 7,
              life: 0.9,
            );
            _sfx(HadalSfx.urchinPop, gap: 150);
          }
        case RaceEventType.sporeHit:
          if (mine) {
            hud.showToast('SPORE CLOUD — BLINDED', const Color(0xFF7CFFB2));
          }
        case RaceEventType.kelpEnter:
          if (visible) {
            fx.emit(
              e.x,
              e.y,
              count: 8,
              color: const Color(0xFF6CFFE6),
              speed: 80,
              size: 5,
              life: 1.0,
              drag: 1.2,
            );
          }
          if (mine) {
            hud.showToast(
              'IN THE KELP — LOCKS BROKEN',
              const Color(0xFF6CFFE6),
            );
          }
        case RaceEventType.currentEnter:
          if (mine) {
            hud.showToast('RIDING THE CURRENT', const Color(0xFF9FF3FF));
            _sfx(HadalSfx.current);
            HapticFeedback.selectionClick();
          }
        case RaceEventType.ventBlast:
          if (visible) {
            fx.emit(
              e.x,
              e.y,
              count: 14,
              color: DescentColors.vent,
              speed: 220,
              size: 6,
            );
          }
          if (mine) {
            _shake(0.3);
            _sfx(HadalSfx.vent, gap: 300);
          }
        case RaceEventType.draftStart:
          if (mine) hud.showToast('DRAFTING', const Color(0xFF9FF3FF));
        case RaceEventType.specialFire:
          final sp = ShipSpecial.values[e.kind];
          final c = _pods[e.racer].color;
          final eh = e.h >= 0 ? e.h : sim.racers[e.racer].h;
          // Area specials as 3D model effects (no flat 2D rings).
          switch (sp) {
            case ShipSpecial.sonarConcussion:
              // Acoustic dishes punching down the forward cone.
              for (var k = 0; k < 3; k++) {
                _r3.spawnFx(PowerUp.sonarDisruptor, PowerUpPart.pulse, e.x, e.y + 160.0 + k * 170, eh,
                    life: 0.32 + k * 0.08, r0: 30, r1: 70 + k * 35, yaw: 0);
              }
            case ShipSpecial.empMaelstrom:
              _r3.spawnFx(PowerUp.apexTrident, PowerUpPart.blast, e.x, e.y, eh,
                  life: 0.5, r0: 40, r1: AbilityTuning.empRadius, follow: e.racer);
            case ShipSpecial.vortexCharge:
              _r3.spawnFx(PowerUp.anchorVortex, PowerUpPart.vortex, e.x, e.y, eh,
                  life: ShipSpecial.vortexCharge.duration, r0: 70, r1: 80, follow: e.racer);
            case ShipSpecial.zeroDragWarp:
              _r3.spawnFx(PowerUp.slipwarpSurge, PowerUpPart.warp, e.x, e.y, eh,
                  life: ShipSpecial.zeroDragWarp.duration, r0: 88, r1: 92, follow: e.racer);
            default:
              break;
          }
          fx.emit(e.x, e.y, count: 34, color: c, speed: 320, size: 8, life: 0.7);
          if (mine || visible) {
            _sfx(switch (sp) {
              ShipSpecial.magWinch => HadalSfx.abilityMagWinch,
              ShipSpecial.acousticGhost => HadalSfx.abilityGhost,
              ShipSpecial.flakCurtain => HadalSfx.abilityFlak,
              ShipSpecial.sonarConcussion => HadalSfx.abilitySonar,
              ShipSpecial.shkvalSalvo => HadalSfx.abilitySalvo,
              ShipSpecial.zeroDragWarp => HadalSfx.abilityWarp,
              ShipSpecial.empMaelstrom => HadalSfx.abilityEmp,
              ShipSpecial.vortexCharge => HadalSfx.abilityVortex,
            });
          }
          if (mine) {
            _shake(0.35);
            hud.showToast(sp.name, c, big: true);
          } else if (visible) {
            hud.showToast('${_name(e.racer)}: ${sp.name}', c);
          }
        case RaceEventType.specialReady:
          if (mine) {
            _sfx(HadalSfx.uiConfirm);
            hud.showToast('SPECIAL READY', _pods[e.racer].color);
          }
        case RaceEventType.eliminationWarn:
          if (mine) {
            hud.showToast(
              'YOU\'RE LAST — COLLAPSE IN 3!',
              DescentColors.danger,
              big: true,
            );
            _sfx(HadalSfx.countdownBeep);
          }
        case RaceEventType.eliminated:
          fx.ring(e.x, e.y, DescentColors.danger, grow: 420, life: 0.7);
          fx.emit(
            e.x,
            e.y,
            count: 50,
            color: const Color(0xFFFF7A2F),
            speed: 360,
            size: 9,
            life: 0.8,
          );
          _sfx(HadalSfx.explosion);
          if (mine) {
            _shake(0.9);
            hud.showToast(
              'CRUSHED — ELIMINATED',
              DescentColors.danger,
              big: true,
            );
          } else {
            hud.showToast('${_name(e.racer)} ELIMINATED', DescentColors.danger);
          }
        case RaceEventType.orbCollect:
          fx.emit(
            e.x,
            e.y,
            count: 10,
            color: DescentColors.lumen,
            speed: 160,
            size: 6,
            life: 0.5,
          );
          if (mine) _sfx(HadalSfx.graze, gap: 50);
        case RaceEventType.droneHit:
          fx.ring(e.x, e.y, DescentColors.danger, grow: 260, life: 0.45);
          fx.emit(
            e.x,
            e.y,
            count: 26,
            color: const Color(0xFFFF7A2F),
            speed: 300,
            size: 7,
          );
          _sfx(HadalSfx.explosion, gap: 70);
          if (mine) hud.showToast('+100', DescentColors.gold);
        case RaceEventType.droneCrash:
          fx.emit(
            e.x,
            e.y,
            count: 30,
            color: DescentColors.danger,
            speed: 300,
            size: 7,
          );
          if (mine) {
            _sfx(HadalSfx.hitTaken);
            _shake(0.6);
            hud.showToast('DRONE CRASH  −50', DescentColors.danger, big: true);
          }
        case RaceEventType.finish:
          fx.ring(e.x, e.y, DescentColors.gold, grow: 380, life: 0.8);
          fx.emit(
            e.x,
            e.y,
            count: 40,
            color: DescentColors.gold,
            speed: 320,
            size: 8,
            life: 1.0,
          );
          if (mine) {
            _sfx(HadalSfx.lanternTouch);
            hud.showToast(
              h!.place == 1
                  ? 'YOU TOUCHED THE LANTERN'
                  : 'FINISHED ${_ordinal(h.place)}',
              DescentColors.gold,
              big: true,
            );
          }
      }
    }
  }

  static String _ordinal(int n) => switch (n) {
    1 => '1ST',
    2 => '2ND',
    3 => '3RD',
    _ => '${n}TH',
  };

  double _bubbleClock = 0;

  /// Bubbles from engines, wing tips, seabed vents and arches; fish schools
  /// scatter from passing jets.
  void _waterLife(double dt) {
    _bubbles.update(dt, _clock);
    for (final sc in _schools) {
      var near = 0.0;
      for (final r in sim.racers) {
        final d = sim.track.gap(sc.y, r.y).abs() + (r.x - sc.x).abs() * 0.5;
        if (d < 320) near = math.max(near, 1 - d / 320);
      }
      sc.scatter += (near - sc.scatter) * math.min(1.0, dt * (near > sc.scatter ? 6 : 0.6));
    }
    // The v3 ocean water carries its own bubble streams and snow: no more
    // painted bubble spray from engines, wing tips, vents and arches.
    if (OceanWater.instance != null) return;
    _bubbleTick += dt;
    if (_bubbleTick < 1 / 30) return;
    _bubbleTick = 0;
    final b = _bubbles;
    for (final r in sim.racers) {
      if (r.eliminated || !_onScreen(r.y)) continue;
      final n = r.boosting ? 3 : 1;
      for (var e = 0; e < 2; e++) {
        final side = e == 0 ? -1.0 : 1.0;
        for (var k = 0; k < n; k++) {
          b.spawn(r.x + side * 9 + (b.rand() - 0.5) * 6, r.y - 40 - b.rand() * 20, r.h + 2 + (b.rand() - 0.5) * 6,
              vx: (b.rand() - 0.5) * 30, vy: -60 - b.rand() * 60, vh: 10 + b.rand() * 30, size: 2 + b.rand() * 3, life: 0.9 + b.rand() * 1.1);
        }
      }
      // Wing-tip vortices shed bubbles when the jet banks or pulls.
      if (r.bank.abs() > 0.25 || r.pitch.abs() > 0.15 || r.boosting) {
        final a = r.rollAngle;
        for (final sd in const [-1.0, 1.0]) {
          b.spawn(r.x + sd * 37 * math.cos(a), r.y - 8, r.h - sd * 37 * math.sin(a),
              vh: 15, size: 1.4 + b.rand() * 1.6, life: 0.7 + b.rand() * 0.6);
        }
      }
    }
    // Seabed bubble vents along the roads, and the current through arches.
    final t = sim.track;
    final base = _cam.y - t.local(_cam.y);
    for (var k = 0; k < 6; k++) {
      final ly = t.local(_cam.y) + 250 + k * 280;
      final cell = (ly / 280).floor();
      if (hash01(cell, 77) > 0.55) continue;
      final y = base + cell * 280.0 + 140;
      if (t.course.pieceAt(y) != null) continue;
      final side = hash01(cell, 78) < 0.5 ? -1.0 : 1.0;
      final x = (side < 0 ? t.leftAt(y) : t.rightAt(y)) - side * (30 + hash01(cell, 79) * 90);
      b.spawn(x + (b.rand() - 0.5) * 10, y + (b.rand() - 0.5) * 10, 2, vh: 60 + b.rand() * 50, size: 2.5 + b.rand() * 4, life: 2.2 + b.rand());
    }
    for (final g in t.rings) {
      final y = _cam.y + t.gap(_cam.y, g.y);
      if (y < _cam.y + 100 || y > _cam.y + 1600) continue;
      b.spawn(g.x + (b.rand() - 0.5) * g.radius * 1.4, y + 30, b.rand() * g.h, vy: -160, vh: 30, size: 2 + b.rand() * 2.5, life: 1.4);
    }
  }

  void _updateTrails(double dt) {
    _trailClock += dt;
    if (_trailClock < 1 / 30) return;
    _trailClock = 0;
    for (var i = 0; i < sim.racers.length && i < _trails.length; i++) {
      final r = sim.racers[i];
      final t = _trails[i];
      // Shift history back one sample.
      for (var k = _trailN - 1; k > 0; k--) {
        for (var c = 0; c < 6; c++) {
          t[k * 6 + c] = t[(k - 1) * 6 + c];
        }
      }
      final a = r.rollAngle;
      const span = 37.0;
      final ca = math.cos(a), sa = math.sin(a);
      t[0] = r.x - span * ca;
      t[1] = r.y - 8;
      t[2] = r.h + span * sa;
      t[3] = r.x + span * ca;
      t[4] = r.y - 8;
      t[5] = r.h - span * sa;
      if (_trailCount[i] < _trailN) _trailCount[i]++;
    }
  }

  void _emitContinuous(double dt) {
    _bubbleClock += dt;
    if (_bubbleClock < 1 / 40) return;
    _bubbleClock = 0;
    for (var i = 0; i < sim.racers.length; i++) {
      final r = sim.racers[i];
      if (!_onScreen(r.y)) continue;
      final pv = _pods[i];
      // Sparks dragged along a scraping contact.
      if (r.contactTimer > 0) {
        fx.emitH = r.contactH;
        fx.emit(r.contactX, r.contactY, count: 3, color: const Color(0xFFFFC27A), speed: 260, life: 0.35, size: 4, drag: 3);
      }
      fx.emitH = r.h;
      final tailY = r.y - pv.height / 2;
      // Damage you can read at a glance: a breached hull trails sparks and
      // dark smoke; a critical one sparks now and then.
      if (r.breached) {
        fx.emit(r.x, r.y, count: 3, color: const Color(0xFFFFB054), speed: 220, life: 0.45, size: 4, drag: 2);
        fx.emit(r.x, tailY, count: 2, color: const Color(0x88202830), speed: 40, life: 1.4, size: 9, drag: 1, vy: -60);
      } else if (r.hullCritical && (_clock * 7 + i).floor() % 3 == 0) {
        fx.emit(r.x, r.y, count: 1, color: const Color(0xFFFFC27A), speed: 180, life: 0.35, size: 3, drag: 2);
      }
      fx.emit(
        r.x,
        tailY,
        count: 1,
        color: const Color(0x66BDEFFF),
        speed: 30,
        life: 0.9,
        size: 4,
        drag: 1,
        vy: -40,
      );
      if (r.boosting) {
        fx.emit(
          r.x,
          tailY,
          count: 2,
          color: pv.color,
          speed: 90,
          angle: -math.pi / 2,
          spread: 0.6,
          life: 0.45,
          size: 9,
        );
      }
      if (r.stunned && _shakeRand.nextDouble() < 0.5) {
        fx.emit(
          r.x,
          r.y,
          count: 2,
          color: const Color(0xFFB9F2FF),
          speed: 160,
          life: 0.25,
          size: 3,
        );
      }
    }
    for (final sh in sim.shots) {
      if (!sh.active || !_onScreen(sh.y)) continue;
      final c = switch (sh.type) {
        WeaponType.tridentBolt => const Color(0xFFFFE6A0),
        WeaponType.bioluminescentSwarm => const Color(0xFFC08BFF),
        WeaponType.trenchBouncerFlak => const Color(0xFF7DF9FF),
        _ => const Color(0xFFBFEFFF),
      };
      fx.emit(sh.x, sh.y, count: 1, color: c, speed: 20, life: 0.3, size: 5);
    }
    for (var i = 0; i < sim.track.reefs.length; i++) {
      final reef = sim.track.reefs[i];
      if (!_onScreen(reef.y) || _shakeRand.nextDouble() > 0.06) continue;
      fx.emit(
        reef.x - reef.side * reef.reach * 0.6,
        reef.y,
        count: 1,
        color: const Color(0x886CFFE6),
        speed: 25,
        life: 1.6,
        size: 3,
        drag: 0.5,
        vy: -20,
      );
    }
    for (final v in sim.track.vents) {
      if (!_onScreen(v.y) || !v.isJetting(sim.time)) continue;
      final wall = v.side < 0 ? sim.track.leftAt(v.y) : sim.track.rightAt(v.y);
      final ang = v.side < 0 ? 0.0 : math.pi;
      fx.emit(
        wall,
        v.y,
        count: 2,
        color: DescentColors.vent,
        speed: 380,
        angle: ang,
        spread: 0.35,
        life: 0.45,
        size: 8,
        drag: 1.5,
      );
    }
  }

  // ----------------------------------------------------------------- render

  @override
  void render(Canvas canvas) {
    final f = _focus();
    final progress = sim.progressOf(f);
    final shake = _trauma * _trauma * 10;
    _cam.shakeX = shake == 0
        ? 0.0
        : (_shakeRand.nextDouble() - 0.5) * 2 * shake;
    _cam.shakeY = shake == 0
        ? 0.0
        : (_shakeRand.nextDouble() - 0.5) * 2 * shake;
    _paintBackground(canvas, progress);
    final alpha = (_acc / RaceSim.dt).clamp(0.0, 1.0);
    canvas.save();
    canvas.translate(_cam.cx, _cam.horizon);
    canvas.rotate(_cam.roll);
    // 1.06 hides the corners the roll would expose; the punch-in zooms the
    // shot on a cinematic hit.
    canvas.scale(1.06 * (1 + 0.14 * Curves.easeOut.transform(_punch.clamp(0.0, 1.0))));
    canvas.translate(-_cam.cx, -_cam.horizon);
    _r3.render(canvas, alpha);
    canvas.restore();
    if (_flash > 0) {
      canvas.drawRect(
        Offset.zero & Size(size.x, size.y),
        Paint()
          ..blendMode = BlendMode.plus
          ..color = _flashColor.withValues(alpha: _flash * 0.5),
      );
    }
    _paintGodRays(canvas, progress);
    _paintBehindIndicators(canvas);
    _paintSpeedLines(canvas);
    _paintScreenOverlays(canvas);
    super.render(canvas);
  }

  /// Water column: brighter toward the surface, fading to the depth fog at the horizon.
  void _paintBackground(Canvas canvas, double progress) {
    final bucket = (_cam.y / 120).floor();
    if (bucket != _bgBucket) {
      _bgBucket = bucket;
      final pal = ZonePalette.course(sim.track.course, _cam.y + 300);
      final hz = (_cam.horizon / size.y).clamp(0.1, 0.9);
      _bgPaint.shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, size.y),
        [pal.waterTop, Color.lerp(pal.waterTop, pal.fog, 0.6)!, pal.fog, pal.fog],
        [0.0, hz * 0.6, hz, 1.0],
      );
    }
    canvas.drawRect(Rect.fromLTWH(0, 0, size.x, size.y), _bgPaint);
  }

  /// Sun shafts from the surface: strong in the shallows, gone in the deep.
  void _paintGodRays(Canvas canvas, double progress) {
    // Replaced by the v3 water volume's own god rays.
    if (OceanWater.instance != null) return;
    final (a, b, t) = sim.track.course.biomeAt(_cam.y + 300);
    double k(Biome x) => switch (x) {
      Biome.sunlit => 1.0,
      Biome.chasm => 0.85,
      Biome.kelp => 0.7,
      Biome.ruins => 0.45,
      Biome.mining => 0.12,
      Biome.spires => 0.9,
      Biome.frost => 0.8,
      Biome.graveyard => 0.6,
      Biome.volcanic => 0.35,
      Biome.tanglewood => 0.3,
      Biome.magma => 0.12,
      Biome.midnight => 0.0,
    };
    final strength = k(a) + (k(b) - k(a)) * t;
    if (strength <= 0.02) return;
    final w = size.x;
    final horizon = _cam.horizon;
    for (var i = 0; i < 7; i++) {
      final sway = math.sin(_clock * 0.25 + i * 1.7) * w * 0.03;
      final x = w * (0.02 + i * 0.16) + sway;
      _scratch
        ..reset()
        ..moveTo(x, 0)
        ..lineTo(x + w * 0.07, 0)
        ..lineTo(w * 0.5 + (x - w * 0.5) * 0.4 + w * 0.025, horizon * 1.2)
        ..lineTo(w * 0.5 + (x - w * 0.5) * 0.4, horizon * 1.2)
        ..close();
      final a = 0.10 * strength * (1 + 0.45 * math.sin(_clock * 0.6 + i * 1.3));
      _fill
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.linear(
          Offset(x, 0),
          Offset(x, horizon * 1.25),
          [Color.fromRGBO(190, 250, 255, a), Color.fromRGBO(190, 250, 255, 0)],
        );
      canvas.drawPath(_scratch, _fill);
      _fill.shader = null;
    }
    _fill.blendMode = BlendMode.srcOver;
  }

  final Paint _murk = Paint();
  final Paint _mote = Paint()..blendMode = BlendMode.plus;
  int _murkBucket = -1;

  /// The water itself: a haze that thickens toward the screen edges and the
  /// floor, in the biome's water colour, plus big soft plankton motes
  /// drifting close to the lens (parallax depth you can feel).
  // v3 lens, phone edition: the designer shader's Beer-Lambert absorption,
  // deep vignette and screen-space caustic wash, painted straight into the
  // frame (the full ImageFilter.shader version copied and re-sampled the
  // whole screen every frame and made the race stutter).
  ui.Image? _lensCaustics;
  final Paint _lensMul = Paint()..blendMode = BlendMode.multiply;
  final Paint _lensVig = Paint();
  final Paint _lensWash = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;
  int _lensKey = -1;

  void _paintLens(Canvas canvas, Rect rect) {
    final p = waterPreset;
    // 1. Absorption: the water swallows red first, more with depth.
    final k = 0.22 + 0.26 * p.depth;
    double mixc(double a, double b) => (a + (b - a) * k).clamp(0.0, 1.0);
    _lensMul.color = Color.fromRGBO(
      (mixc(0.96, p.r * 1.15) * 255).round(),
      (mixc(1.00, p.g * 1.15) * 255).round(),
      (mixc(1.00, p.b * 1.15) * 255).round(),
      1,
    );
    canvas.drawRect(rect, _lensMul);
    // 2. Deep vignette (backscatter), rebuilt only when the biome blend moves.
    final key = (p.r * 50).round() * 10000 + (p.g * 50).round() * 100 + (p.depth * 50).round();
    if (key != _lensKey) {
      _lensKey = key;
      final c = Color.fromRGBO((p.r * 0.22 * 255).round(), (p.g * 0.22 * 255).round(), (p.b * 0.22 * 255).round(), 1);
      _lensVig.shader = ui.Gradient.radial(
        Offset(size.x / 2, size.y / 2),
        math.sqrt(size.x * size.x + size.y * size.y) / 2,
        [c.withValues(alpha: 0), c.withValues(alpha: 0), c.withValues(alpha: 0.28 + 0.20 * p.depth)],
        const [0.0, 0.45, 1.0],
      );
    }
    canvas.drawRect(rect, _lensVig);
    // 3. Caustic wash: two scrolling layers of the pack's caustic texture
    //    over the upper screen, strongest in the shallows.
    final img = _lensCaustics;
    // Half the designer strength: at full it read as a net over dark scenes.
    final strength = 0.07 * (1 - p.depth * 0.78);
    if (img != null && strength > 0.01) {
      final t = _clock;
      final band = Rect.fromLTWH(0, 0, size.x, size.y * 0.72);
      for (final (sx, sy, vx, vy, w) in const [(1.8, 1.1, 0.032, 0.021, 0.55), (2.3, 1.4, -0.026, 0.035, 0.45)]) {
        final scaleX = size.x / (img.width * sx), scaleY = size.y / (img.height * sy);
        final m = Float64List.fromList([
          scaleX, 0, 0, 0, //
          0, scaleY, 0, 0,
          0, 0, 1, 0,
          -t * vx * size.x, -t * vy * size.y, 0, 1,
        ]);
        _lensWash
          ..shader = ImageShader(img, TileMode.repeated, TileMode.repeated, m)
          ..colorFilter = ColorFilter.mode(
              Color.fromRGBO((p.r * 255).round(), (p.g * 255).round(), (p.b * 255).round(), strength * w * 2), BlendMode.modulate);
        canvas.drawRect(band, _lensWash);
      }
    }
  }

  void _paintWaterVolume(Canvas canvas, Rect rect) {
    if (OceanWater.instance != null) {
      _paintLens(canvas, rect);
      return;
    }
    final bucket = (_cam.y / 150).floor();
    if (bucket != _murkBucket) {
      _murkBucket = bucket;
      final pal = ZonePalette.course(sim.track.course, _cam.y + 300);
      final c = Color.lerp(pal.fog, pal.waterBottom, 0.3)!;
      _murk.shader = ui.Gradient.radial(
        Offset(size.x / 2, size.y * 0.42),
        math.max(size.x, size.y) * 0.62,
        [c.withValues(alpha: 0), c.withValues(alpha: 0.10), c.withValues(alpha: 0.34)],
        const [0.35, 0.7, 1.0],
      );
    }
    canvas.drawRect(rect, _murk);
    // Close plankton: slow drift, counter to the camera's motion.
    final t = _clock;
    for (var i = 0; i < 26; i++) {
      final sx = hash01(i, 41), sy = hash01(i, 43);
      final depth = 0.3 + hash01(i, 47) * 0.7;
      final x = ((sx * size.x - _cam.x * 1.4 * depth + math.sin(t * 0.4 + i) * 30) % size.x + size.x) % size.x;
      final y = ((sy * size.y + t * 12 * depth - _cam.h * 0.6 * depth) % size.y + size.y) % size.y;
      final r = 1.5 + 4.5 * depth;
      _mote.color = Color.fromRGBO(210, 250, 255, 0.10 + 0.16 * depth);
      canvas.drawCircle(Offset(x, y), r, _mote);
    }
  }

  /// Rivals right behind you (off-camera) show as chevrons at the bottom edge.
  void _paintBehindIndicators(Canvas canvas) {
    if (!hasHuman) return;
    for (var i = 0; i < sim.racers.length; i++) {
      final r = sim.racers[i];
      if (r.isHuman || r.eliminated || r.finished) continue;
      final gap = r.y - _cam.y;
      if (gap > Cam3D.nearPlane + 10 || gap < -500) continue;
      final x = (size.x / 2 + (r.x - _cam.x) * 2.2).clamp(30.0, size.x - 30);
      final y = size.y - 14;
      final s = 13.0 - (-gap / 500).clamp(0.0, 1.0) * 5;
      _scratch
        ..reset()
        ..moveTo(x - s, y - s * 0.4)
        ..lineTo(x, y + s * 0.5)
        ..lineTo(x + s, y - s * 0.4);
      _stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = _pods[i].color;
      canvas.drawPath(_scratch, _stroke);
    }
  }

  void _paintSpeedLines(Canvas canvas) {
    final h = sim.human;
    if (h == null ||
        !(h.boosting ||
            h.isUsing(ShipSpecial.zeroDragWarp) ||
            h.isUsing(ShipSpecial.magWinch))) {
      return;
    }
    final cx = size.x / 2;
    final cy = _cam.horizon;
    _stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x55E8FBFF);
    for (var i = 0; i < 22; i++) {
      final a = hash01(i, 3) * math.pi * 2;
      final speed = 1.6 + hash01(i, 5) * 1.6;
      final t = (_clock * speed + hash01(i, 7)) % 1.0;
      final r0 = size.x * (0.12 + t * 0.7);
      final r1 = r0 + size.x * 0.10;
      canvas.drawLine(
        Offset(cx + math.cos(a) * r0, cy + math.sin(a) * r0 * 0.6),
        Offset(cx + math.cos(a) * r1, cy + math.sin(a) * r1 * 0.6),
        _stroke,
      );
    }
  }

  void _paintScreenOverlays(Canvas canvas) {
    final rect = Rect.fromLTWH(0, 0, size.x, size.y);
    _paintWaterVolume(canvas, rect);
    canvas.drawRect(rect, _vignette);
    final h = sim.human;
    if (h == null) return;
    if (h.viewInk > 0) {
      final k = (h.viewInk / DescentTuning.sporeViewSeconds).clamp(0.0, 1.0);
      for (var i = 0; i < 4; i++) {
        canvas.save();
        canvas.translate(
          size.x * (0.2 + 0.6 * hash01(i, 1)),
          size.y * (0.3 + 0.5 * hash01(i, 2)),
        );
        canvas.scale(size.x * (0.35 + 0.15 * k));
        _inkOverlay.color = Color.fromRGBO(0, 0, 0, k);
        canvas.drawCircle(Offset.zero, 1, _inkOverlay);
        canvas.restore();
      }
    }
    if (h.stunned) {
      _fill
        ..shader = null
        ..color = Color.fromRGBO(
          255,
          60,
          80,
          0.04 + 0.03 * math.sin(_clock * 30),
        );
      canvas.drawRect(rect, _fill);
    }
  }
}
