import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/events.dart';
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
import 'package:hadal/features/descent/render/ocean_life.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/trench_track.dart';

class RaceConfig {
  const RaceConfig({
    required this.seed,
    required this.setups,
    this.label = 'DESCENT',
    this.isDaily = false,
    this.mode = RaceMode.race,
    this.timeLimit = 0,
    this.allowedWeapons,
    this.eventId,
  });

  final int seed;
  final List<RacerSetup> setups;
  final String label;
  final bool isDaily;
  final RaceMode mode;
  final double timeLimit;
  final Set<WeaponType>? allowedWeapons;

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
  _PodVisual(this.image, this.width, this.height, this.color, this.tag, {this.tint = 0});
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
  final Map<int, ui.Picture> _wallChunks = {};
  KelpField? _kelp;
  FaunaSystem? _fauna;
  final Paint _backdropPaint = Paint()..filterQuality = FilterQuality.low;
  final Paint _sprite = Paint()..filterQuality = FilterQuality.medium;
  final Paint _flamePaint = Paint()
    ..filterQuality = FilterQuality.medium
    ..blendMode = BlendMode.plus;

  double _acc = 0;
  double _camY = 0;
  double _scale = 1;
  double _viewH = 844;
  double _trauma = 0;
  double _hitStop = 0;
  double _clock = 0;
  double _hudTimer = 0;
  int _bgBucket = -1;
  bool _reported = false;
  final math.Random _shakeRand = math.Random(3);

  final Paint _bgPaint = Paint();
  final Paint _vignette = Paint();
  final Paint _spritePaint = Paint()..filterQuality = FilterQuality.medium;
  final Paint _flashPaint = Paint()
    ..filterQuality = FilterQuality.medium
    ..blendMode = BlendMode.plus;
  final Paint _haloPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;
  final Paint _fill = Paint();
  final Paint _stroke = Paint()..style = PaintingStyle.stroke;
  final Path _scratch = Path();

  // Marine snow (screen space, parallax depth z).
  static const int _snowCount = 80;
  final Float32List _snowBase = Float32List(_snowCount * 2);
  final Float32List _snowZ = Float32List(_snowCount);
  final Float32List _snowSmall = Float32List(_snowCount * 2);
  final Float32List _snowLarge = Float32List(_snowCount * 2);
  final Paint _snowPaintSmall = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.6
    ..color = const Color(0x55CFF6FF);
  final Paint _snowPaintLarge = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 2.8
    ..color = const Color(0x33E8FBFF);

  late final Paint _inkPaint = Paint()
    ..shader = ui.Gradient.radial(Offset.zero, 1, [
      DescentColors.ink.withValues(alpha: 0.92),
      DescentColors.ink.withValues(alpha: 0.6),
      DescentColors.ink.withValues(alpha: 0),
    ], const [0.0, 0.55, 1.0]);
  late final Paint _inkOverlay = Paint()..shader = _inkPaint.shader;
  late final Paint _sporePaint = Paint()
    ..shader = ui.Gradient.radial(Offset.zero, 1, [
      const Color(0xE6103A2C),
      const Color(0x99145A40),
      const Color(0x00145A40),
    ], const [0.0, 0.55, 1.0]);
  final Paint _urchinPaint = Paint()
    ..filterQuality = FilterQuality.medium
    ..colorFilter = const ColorFilter.mode(Color(0x8C3DDC97), BlendMode.srcATop);
  late final Paint _lanternPaint = Paint()..blendMode = BlendMode.plus;

  bool get hasHuman => _config.hasHuman;
  Racer? get human => sim.human;

  // ------------------------------------------------------------- lifecycle

  @override
  Color backgroundColor() => const Color(0xFF04070B);

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    art = await DescentArt.load();
    _artLoaded = true;
    fx = FxSystem(art.glow, capacity: 900);
    _glow = _GlowBatch(art.glow);
    final r = math.Random(11);
    for (var i = 0; i < _snowCount; i++) {
      _snowBase[i * 2] = r.nextDouble() * 390;
      _snowBase[i * 2 + 1] = r.nextDouble() * 2000;
      _snowZ[i] = 0.12 + r.nextDouble() * 0.5;
    }
    if (hasHuman) {
      await _audio.preloadV2();
      _audio.playMusic(HadalMusic.raceA);
    }
    _startRace(_config);
  }

  void _startRace(RaceConfig config) {
    _config = config;
    sim = RaceSim(seed: config.seed, setups: config.setups, mode: config.mode, timeLimit: config.timeLimit)
      ..allowedWeapons = config.allowedWeapons;
    _wallChunks.clear();
    _kelp = KelpField(sim.track, art.kelp);
    _fauna = FaunaSystem(art.fauna, config.seed, sim.track.finishY);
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
            style: GoogleFonts.rajdhani(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.4,
              color: Color(rc.pilot.colorArgb).withValues(alpha: 0.9),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
      }
      _pods.add(_PodVisual(img, w, h, Color(rc.pilot.colorArgb), tag, tint: rc.loadout.ship.tintArgb));
    }
    fx.clear();
    _acc = 0;
    _reported = false;
    _hitStop = 0;
    _trauma = 0;
    hud.outcome.value = null;
    final focus = _focus();
    _camY = focus.y - _viewH * 0.30;
    hud.sync(sim);
  }

  /// Restart with a new config (e.g. "Race again").
  void restart(RaceConfig config) {
    if (config.hasHuman) _audio.playMusic(HadalMusic.raceA);
    _startRace(config);
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _scale = size.x / DescentTuning.trackWidth;
    _viewH = size.y / _scale;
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
    // HUD notifiers are not disposed here: sibling HUD widgets may still be
    // detaching their listeners in this same frame. They are GC'd with the game.
    for (final p in _wallChunks.values) {
      p.dispose();
    }
    if (_artLoaded) art.dispose();
    super.onRemove();
  }

  // ------------------------------------------------------------------ input

  void setSteer(double v) {
    final h = sim.human;
    if (h != null) h.steer = v.clamp(-1.0, 1.0);
  }

  void pressBoost() => sim.human?.boostPressed = true;

  void pressItem() => sim.human?.itemPressed = true;

  void pressSpecial() => sim.human?.specialPressed = true;

  final Set<LogicalKeyboardKey> _keys = {};

  @override
  KeyEventResult onKeyEvent(KeyEvent event, Set<LogicalKeyboardKey> keysPressed) {
    _keys
      ..clear()
      ..addAll(keysPressed);
    final l = _keys.contains(LogicalKeyboardKey.arrowLeft) ||
        _keys.contains(LogicalKeyboardKey.keyA);
    final r = _keys.contains(LogicalKeyboardKey.arrowRight) ||
        _keys.contains(LogicalKeyboardKey.keyD);
    setSteer((r ? 1.0 : 0.0) - (l ? 1.0 : 0.0));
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
    final frame = math.min(dt, 0.1);
    _clock += frame;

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
    _kelp?.update(frame, sim.racers, _camY, _viewH);
    _emitContinuous(frame);
    _trauma = math.max(0, _trauma - frame * 1.8);

    // Camera.
    final f = _focus();
    final look = (f.vy - DescentTuning.cruiseSpeed) * 0.22;
    final target = f.y - _viewH * 0.30 + look;
    _camY += (target - _camY) * math.min(1.0, frame * 7);

    _hudTimer -= frame;
    if (_hudTimer <= 0) {
      _hudTimer = 0.1;
      hud.sync(sim);
      hud.zone.value = ZonePalette.zoneName(sim.progressOf(f));
      if (hasHuman && sim.phase == RacePhase.racing && sim.progressOf(f) > 0.66) {
        _audio.playMusic(HadalMusic.raceB);
      }
    }

    if (!hasHuman && sim.racers.every((r) => r.finished) && sim.postFinishTime > 2) {
      _startRace(RaceConfig(seed: _config.seed + 1, setups: _config.setups));
    }

    if (hasHuman && !_reported && sim.phase == RacePhase.finished && sim.postFinishTime > 1.6) {
      _reported = true;
      final outcome = _buildOutcome();
      _audio.playSfx(outcome.place == 1 ? HadalSfx.stingerWin : HadalSfx.stingerLose);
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
      metres: ((h.y - DescentTuning.startY).clamp(0, sim.track.finishY) * DescentTuning.metresPerPx).round(),
    );
  }

  bool _onScreen(double y, [double pad = 120]) =>
      y > _camY - pad && y < _camY + _viewH + pad;

  void _shake(double amount) => _trauma = math.min(1.0, _trauma + amount);

  void _sfx(HadalSfx s, {int gap = 0}) {
    if (hasHuman) _audio.playSfx(s, minGapMs: gap);
  }

  String _name(int i) => i >= 0 && i < sim.racers.length ? sim.racers[i].callsign : '';

  void _handleEvents() {
    final h = sim.human;
    final hi = h?.index ?? -99;
    for (var i = 0; i < sim.events.count; i++) {
      final e = sim.events[i];
      final mine = e.racer == hi;
      final byMe = e.other == hi && !mine;
      final visible = _onScreen(e.y);
      switch (e.type) {
        case RaceEventType.countdownTick:
          _sfx(HadalSfx.countdownBeep);
        case RaceEventType.dive:
          _sfx(HadalSfx.countdownGo);
          for (final r in sim.racers) {
            fx.ring(r.x, r.y, const Color(0x88BFF8FF), grow: 200);
          }
        case RaceEventType.launchBoost:
          fx.emit(e.x, e.y - 30, count: 26, color: DescentColors.gold, speed: 220, angle: -math.pi / 2, spread: 1.4);
          if (mine) hud.showToast('PERFECT LAUNCH', DescentColors.gold, big: true);
        case RaceEventType.launchFoul:
          if (mine) hud.showToast('TOO EARLY — ENGINE FLOODED', DescentColors.danger);
        case RaceEventType.boost:
          final c = _pods[e.racer].color;
          fx.ring(e.x, e.y - 30, c, grow: 180);
          fx.emit(e.x, e.y - 34, count: 18, color: c, speed: 240, angle: -math.pi / 2, spread: 0.9);
          if (mine) {
            _sfx(HadalSfx.boost);
            _shake(0.18);
          }
        case RaceEventType.graze:
          if (visible) {
            fx.emit(e.x, e.y, count: 12, color: DescentColors.gold, speed: 200, life: 0.5, size: 5);
            fx.emit(e.x, e.y, count: 6, color: DescentColors.lumen, speed: 120, life: 0.7, size: 7);
          }
          if (mine) _sfx(HadalSfx.graze, gap: 60);
        case RaceEventType.nearMiss:
          if (visible) fx.emit(e.x, e.y, count: 6, color: const Color(0xFFEAF6FF), speed: 120, size: 4);
          if (mine) hud.showToast('NEAR MISS', const Color(0xFFEAF6FF));
        case RaceEventType.scrape:
          if (visible) fx.emit(e.x, e.y, count: 12, color: const Color(0xFFFFB054), speed: 260, life: 0.4, size: 4, drag: 4);
          if (mine) {
            _sfx(HadalSfx.scrape, gap: 120);
            _shake(0.22);
          }
        case RaceEventType.headOn:
          if (visible) {
            fx.emit(e.x, e.y, count: 26, color: const Color(0xFFFFC27A), speed: 300, life: 0.55, size: 6);
            fx.ring(e.x, e.y, const Color(0xCCFFE0B0), grow: 240);
          }
          if (mine) {
            _sfx(HadalSfx.impact);
            _shake(0.6);
            _hitStop = 0.06;
            hud.showToast('IMPACT', DescentColors.danger);
          }
        case RaceEventType.bump:
          if (visible) fx.emit(e.x, e.y, count: 10, color: const Color(0xFF9FF3FF), speed: 220, life: 0.35, size: 5);
          if (mine || e.other == hi) {
            _sfx(HadalSfx.bump, gap: 120);
            _shake(0.25);
          }
        case RaceEventType.pickup:
          if (visible) fx.ring(e.x, e.y, DescentColors.gold, grow: 150);
          if (mine) {
            _sfx(HadalSfx.pickup);
            final w = WeaponType.values[e.kind];
            hud.showToast('${w.label}\n${w.hint}', DescentColors.gold);
          }
        case RaceEventType.weaponFire:
          final w = WeaponType.values[e.kind];
          if (mine || visible) {
            final snd = switch (w) {
              WeaponType.cavitationTorpedo => HadalSfx.torpedoFire,
              WeaponType.hydroShockNova => HadalSfx.nova,
              WeaponType.abyssalRailLance => null,
              WeaponType.depthChargeFusion => HadalSfx.fusionFire,
              WeaponType.trenchBouncerFlak => HadalSfx.flakFire,
              WeaponType.vortexTowHarpoon => HadalSfx.harpoonFire,
              WeaponType.bioluminescentSwarm => HadalSfx.swarmFire,
              WeaponType.cryoWakeCutter => HadalSfx.cryo,
            };
            if (snd != null) _sfx(snd, gap: 80);
          }
          if (visible && w == WeaponType.hydroShockNova) {
            fx.ring(e.x, e.y, const Color(0xFF7DF9FF), grow: 520, life: 0.5);
          }
        case RaceEventType.shotHit:
        case RaceEventType.swarmHit:
        case RaceEventType.novaHit:
        case RaceEventType.lanceHit:
        case RaceEventType.cutterHit:
        case RaceEventType.towHit:
          if (visible) {
            final c = switch (e.type) {
              RaceEventType.swarmHit => const Color(0xFFC08BFF),
              RaceEventType.lanceHit || RaceEventType.novaHit => const Color(0xFF7DF9FF),
              RaceEventType.cutterHit => const Color(0xFFE6F7FF),
              _ => DescentColors.gold,
            };
            fx.emit(e.x, e.y, count: e.type == RaceEventType.swarmHit ? 8 : 22, color: c, speed: 260, size: 6);
            if (e.type != RaceEventType.swarmHit) fx.ring(e.x, e.y, c, grow: 240);
          }
          final label = switch (e.type) {
            RaceEventType.swarmHit => 'SWARM',
            RaceEventType.novaHit => 'NOVA',
            RaceEventType.lanceHit => 'RAIL-LANCE',
            RaceEventType.cutterHit => 'CRYO CUT',
            RaceEventType.towHit => 'TOWED',
            _ => e.kind >= 0 ? WeaponType.values[e.kind].label : 'HIT',
          };
          if (mine) {
            final light = e.type == RaceEventType.swarmHit;
            _sfx(
              light
                  ? HadalSfx.shock
                  : (e.type == RaceEventType.towHit ? HadalSfx.harpoonHit : HadalSfx.hitTaken),
              gap: light ? 90 : 0,
            );
            _shake(light ? 0.2 : 0.65);
            if (!light) _hitStop = 0.06;
            if (e.other == hi) {
              hud.showToast('CAUGHT IN YOUR OWN BLAST', DescentColors.danger, big: true);
            } else {
              hud.showToast(
                e.type == RaceEventType.towHit ? 'HARPOONED — YANKED BACK' : '$label — HIT',
                DescentColors.danger,
                big: !light,
              );
            }
          } else if (byMe) {
            _sfx(e.type == RaceEventType.towHit ? HadalSfx.harpoonHit : HadalSfx.impact, gap: 90);
            hud.showToast(
              '$label ▸ ${_name(e.racer)}',
              DescentColors.lumen,
              big: e.type == RaceEventType.lanceHit || e.type == RaceEventType.towHit,
            );
          }
        case RaceEventType.shotImpact:
          if (visible) fx.emit(e.x, e.y, count: 10, color: const Color(0xFFFFE2A8), speed: 180, size: 5);
        case RaceEventType.lanceCharge:
          if (mine || visible) _sfx(HadalSfx.lanceCharge);
          if (mine) hud.showToast('RAIL-LANCE CHARGING — HOLD THE LINE', const Color(0xFF7DF9FF));
        case RaceEventType.lanceFire:
          if (visible || mine) _sfx(HadalSfx.lanceFire);
          if (visible) _shake(0.3);
        case RaceEventType.fusionBlast:
          if (visible) {
            fx.ring(e.x, e.y, const Color(0xFFFF9A3C), grow: 520, life: 0.6);
            fx.emit(e.x, e.y, count: 44, color: const Color(0xFFFF7A2F), speed: 360, size: 9, life: 0.7);
            fx.emit(e.x, e.y, count: 20, color: const Color(0xFFFFE2A8), speed: 200, size: 6);
            _shake(0.5);
            _sfx(HadalSfx.explosion);
          }
        case RaceEventType.flakBounce:
          if (visible) {
            fx.emit(e.x, e.y, count: 6, color: const Color(0xFF7DF9FF), speed: 160, size: 4);
            _sfx(HadalSfx.ricochet, gap: 80);
          }
        case RaceEventType.jellyCleared:
          if (visible) {
            fx.emit(e.x, e.y, count: 18, color: const Color(0xFFC08BFF), speed: 200, size: 6, life: 0.8);
            fx.ring(e.x, e.y, const Color(0xAAC08BFF), grow: 160);
          }
          if (visible) _sfx(HadalSfx.jellyZap, gap: 100);
          if (mine) hud.showToast('JELLY CLEARED', const Color(0xFFC08BFF));
        case RaceEventType.jellyShock:
          if (visible) {
            fx.emit(e.x, e.y, count: 20, color: DescentColors.jellyCore, speed: 240, size: 5);
            fx.emit(e.x, e.y, count: 10, color: DescentColors.jellyRim, speed: 180, size: 4);
          }
          if (mine) {
            _sfx(HadalSfx.jellyZap);
            _shake(0.3);
          }
        case RaceEventType.creatureShock:
          if (visible) {
            fx.emit(e.x, e.y, count: 26, color: const Color(0xFF9FE8FF), speed: 320, size: 5, life: 0.4);
            fx.ring(e.x, e.y, const Color(0xCC9FE8FF), grow: 260);
          }
          if (mine) {
            _sfx(HadalSfx.shock);
            _shake(0.55);
            _hitStop = 0.05;
            hud.showToast(
              e.kind == 0 ? 'EEL SHOCK — BOOST DRAINED' : 'STINGRAY SHOCK — BOOST DRAINED',
              DescentColors.danger,
              big: true,
            );
          }
        case RaceEventType.creatureGraze:
          if (visible) fx.emit(e.x, e.y, count: 10, color: const Color(0xFF9FE8FF), speed: 160, size: 4);
          if (mine) {
            _sfx(HadalSfx.graze);
            hud.showToast(e.kind == 0 ? 'EEL GRAZE +BOOST' : 'RAY GRAZE +BOOST', const Color(0xFF9FE8FF));
          }
        case RaceEventType.urchinBurst:
          if (visible) {
            fx.emit(e.x, e.y, count: 26, color: const Color(0xFF7CFFB2), speed: 220, size: 7, life: 0.9);
            _sfx(HadalSfx.urchinPop, gap: 150);
          }
        case RaceEventType.sporeHit:
          if (mine) hud.showToast('SPORE CLOUD — BLINDED', const Color(0xFF7CFFB2));
        case RaceEventType.kelpEnter:
          if (visible) fx.emit(e.x, e.y, count: 8, color: const Color(0xFF6CFFE6), speed: 80, size: 5, life: 1.0, drag: 1.2);
          if (mine) hud.showToast('IN THE KELP — LOCKS BROKEN', const Color(0xFF6CFFE6));
        case RaceEventType.currentEnter:
          if (mine) {
            hud.showToast('RIDING THE CURRENT', const Color(0xFF9FF3FF));
            _sfx(HadalSfx.current);
            HapticFeedback.selectionClick();
          }
        case RaceEventType.ventBlast:
          if (visible) fx.emit(e.x, e.y, count: 14, color: DescentColors.vent, speed: 220, size: 6);
          if (mine) {
            _shake(0.3);
            _sfx(HadalSfx.vent, gap: 300);
          }
        case RaceEventType.draftStart:
          if (mine) hud.showToast('DRAFTING', const Color(0xFF9FF3FF));
        case RaceEventType.specialFire:
          final sp = SpecialType.values[e.kind];
          final c = _pods[e.racer].color;
          fx.ring(e.x, e.y, c, grow: sp == SpecialType.resonance ? 620 : 360, life: 0.6);
          fx.emit(e.x, e.y, count: 34, color: c, speed: 320, size: 8, life: 0.7);
          if (sp == SpecialType.afterglow) fx.ring(e.x, e.y, DescentColors.gold, grow: 900, life: 0.7);
          if (mine || visible) _sfx(sp == SpecialType.resonance ? HadalSfx.nova : HadalSfx.boost);
          if (mine) {
            _shake(0.35);
            hud.showToast(sp.name, c, big: true);
          } else if (visible && sp == SpecialType.afterglow) {
            hud.showToast('${_name(e.racer)}: AFTERGLOW!', DescentColors.gold);
          }
        case RaceEventType.specialReady:
          if (mine) {
            _sfx(HadalSfx.uiConfirm);
            hud.showToast('SPECIAL READY', _pods[e.racer].color);
          }
        case RaceEventType.eliminationWarn:
          if (mine) {
            hud.showToast('YOU\'RE LAST — COLLAPSE IN 3!', DescentColors.danger, big: true);
            _sfx(HadalSfx.countdownBeep);
          }
        case RaceEventType.eliminated:
          fx.ring(e.x, e.y, DescentColors.danger, grow: 420, life: 0.7);
          fx.emit(e.x, e.y, count: 50, color: const Color(0xFFFF7A2F), speed: 360, size: 9, life: 0.8);
          _sfx(HadalSfx.explosion);
          if (mine) {
            _shake(0.9);
            hud.showToast('CRUSHED — ELIMINATED', DescentColors.danger, big: true);
          } else {
            hud.showToast('${_name(e.racer)} ELIMINATED', DescentColors.danger);
          }
        case RaceEventType.orbCollect:
          fx.emit(e.x, e.y, count: 10, color: DescentColors.lumen, speed: 160, size: 6, life: 0.5);
          if (mine) _sfx(HadalSfx.graze, gap: 50);
        case RaceEventType.droneHit:
          fx.ring(e.x, e.y, DescentColors.danger, grow: 260, life: 0.45);
          fx.emit(e.x, e.y, count: 26, color: const Color(0xFFFF7A2F), speed: 300, size: 7);
          _sfx(HadalSfx.explosion, gap: 70);
          if (mine) hud.showToast('+100', DescentColors.gold);
        case RaceEventType.droneCrash:
          fx.emit(e.x, e.y, count: 30, color: DescentColors.danger, speed: 300, size: 7);
          if (mine) {
            _sfx(HadalSfx.hitTaken);
            _shake(0.6);
            hud.showToast('DRONE CRASH  −50', DescentColors.danger, big: true);
          }
        case RaceEventType.finish:
          fx.ring(e.x, e.y, DescentColors.gold, grow: 380, life: 0.8);
          fx.emit(e.x, e.y, count: 40, color: DescentColors.gold, speed: 320, size: 8, life: 1.0);
          if (mine) {
            _sfx(HadalSfx.lanternTouch);
            hud.showToast(
              h!.place == 1 ? 'YOU TOUCHED THE LANTERN' : 'FINISHED ${_ordinal(h.place)}',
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

  void _emitContinuous(double dt) {
    _bubbleClock += dt;
    if (_bubbleClock < 1 / 40) return;
    _bubbleClock = 0;
    for (var i = 0; i < sim.racers.length; i++) {
      final r = sim.racers[i];
      if (!_onScreen(r.y)) continue;
      final pv = _pods[i];
      final tailY = r.y - pv.height / 2;
      fx.emit(r.x, tailY, count: 1, color: const Color(0x66BDEFFF), speed: 30, life: 0.9, size: 4, drag: 1, vy: -40);
      if (r.boosting) {
        fx.emit(r.x, tailY, count: 2, color: pv.color, speed: 90, angle: -math.pi / 2, spread: 0.6, life: 0.45, size: 9);
      }
      if (r.stunned && _shakeRand.nextDouble() < 0.5) {
        fx.emit(r.x, r.y, count: 2, color: const Color(0xFFB9F2FF), speed: 160, life: 0.25, size: 3);
      }
    }
    for (final sh in sim.shots) {
      if (!sh.active || !_onScreen(sh.y)) continue;
      final c = switch (sh.type) {
        WeaponType.depthChargeFusion => const Color(0xFFFF7A2F),
        WeaponType.bioluminescentSwarm => const Color(0xFFC08BFF),
        WeaponType.trenchBouncerFlak => const Color(0xFF7DF9FF),
        _ => const Color(0xFFBFEFFF),
      };
      fx.emit(sh.x, sh.y, count: 1, color: c, speed: 20, life: 0.3, size: 5);
    }
    for (var i = 0; i < sim.track.reefs.length; i++) {
      final reef = sim.track.reefs[i];
      if (!_onScreen(reef.y) || _shakeRand.nextDouble() > 0.06) continue;
      fx.emit(reef.x - reef.side * reef.reach * 0.6, reef.y, count: 1, color: const Color(0x886CFFE6), speed: 25, life: 1.6, size: 3, drag: 0.5, vy: -20);
    }
    for (final v in sim.track.vents) {
      if (!_onScreen(v.y) || !v.isJetting(sim.time)) continue;
      final wall = v.side < 0 ? sim.track.leftAt(v.y) : sim.track.rightAt(v.y);
      final ang = v.side < 0 ? 0.0 : math.pi;
      fx.emit(wall, v.y, count: 2, color: DescentColors.vent, speed: 380, angle: ang, spread: 0.35, life: 0.45, size: 8, drag: 1.5);
    }
  }

  // ----------------------------------------------------------------- render

  @override
  void render(Canvas canvas) {
    final f = _focus();
    final progress = sim.progressOf(f);
    _paintBackground(canvas, progress);

    final alpha = (_acc / RaceSim.dt).clamp(0.0, 1.0);
    final shake = _trauma * _trauma * 9;
    final sx = shake == 0 ? 0.0 : (_shakeRand.nextDouble() - 0.5) * 2 * shake;
    final sy = shake == 0 ? 0.0 : (_shakeRand.nextDouble() - 0.5) * 2 * shake;

    canvas.save();
    canvas.scale(_scale);
    _paintGodRays(canvas, progress);
    _paintBackdrop(canvas, progress);
    _fauna?.renderBackground(canvas, _camY, _viewH, _clock, ZonePalette.at(progress));
    _paintSnow(canvas);

    canvas.save();
    canvas.translate(sx, -_camY + sy);
    _paintLantern(canvas);
    _paintWalls(canvas);
    _kelp?.render(canvas, _camY, _viewH, _clock);
    _paintEntities(canvas);
    _paintPods(canvas, alpha);
    fx.render(canvas);
    _fauna?.renderShadows(canvas, _camY, _viewH, _clock);
    canvas.restore();

    _paintIndicators(canvas, alpha);
    _paintSpeedLines(canvas);
    canvas.restore();

    _paintScreenOverlays(canvas);
    super.render(canvas);
  }

  void _paintBackground(Canvas canvas, double progress) {
    final bucket = (progress * 60).floor();
    if (bucket != _bgBucket) {
      _bgBucket = bucket;
      final pal = ZonePalette.at(progress);
      var top = pal.waterTop;
      var bottom = pal.waterBottom;
      final near = ((progress - 0.9) / 0.1).clamp(0.0, 1.0);
      if (near > 0) {
        bottom = Color.lerp(bottom, const Color(0xFF5A3A12), near * 0.7)!;
        top = Color.lerp(top, const Color(0xFF2A1638), near * 0.4)!;
      }
      _bgPaint.shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, size.y),
        [top, bottom],
      );
    }
    canvas.drawRect(Rect.fromLTWH(0, 0, size.x, size.y), _bgPaint);
  }

  void _paintGodRays(Canvas canvas, double progress) {
    final strength = (1 - progress / 0.4).clamp(0.0, 1.0);
    if (strength <= 0) return;
    for (var i = 0; i < 4; i++) {
      final sway = math.sin(_clock * 0.25 + i * 1.7) * 18;
      final x = 40 + i * 95.0 + sway;
      _scratch
        ..reset()
        ..moveTo(x, -20)
        ..lineTo(x + 34, -20)
        ..lineTo(x + 150, _viewH * 0.95)
        ..lineTo(x + 40, _viewH * 0.95)
        ..close();
      _fill
        ..blendMode = BlendMode.plus
        ..shader = null
        ..color = Color.fromRGBO(140, 240, 255, 0.035 * strength * (1 + 0.4 * math.sin(_clock * 0.6 + i)));
      canvas.drawPath(_scratch, _fill);
    }
    _fill.blendMode = BlendMode.srcOver;
  }

  /// The painted trench backdrop, far behind everything, tinted by depth.
  void _paintBackdrop(Canvas canvas, double progress) {
    final img = art.backdrop;
    const w = 390.0;
    final h = w * img.height / img.width;
    final ly = _camY * 0.08;
    final first = (ly / h).floor();
    final pal = ZonePalette.at(progress);
    _backdropPaint.colorFilter = ColorFilter.mode(
      pal.waterTop.withValues(alpha: 0.55),
      BlendMode.srcATop,
    );
    _backdropPaint.color = const Color(0x8C000000);
    final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    for (var k = first; (k * h - ly) < _viewH; k++) {
      final top = k * h - ly;
      canvas.save();
      if (k.isOdd) {
        // Mirror alternate tiles so the seam is invisible.
        canvas.translate(0, top + h);
        canvas.scale(1, -1);
        canvas.drawImageRect(img, src, Rect.fromLTWH(0, 0, w, h), _backdropPaint);
      } else {
        canvas.drawImageRect(img, src, Rect.fromLTWH(0, top, w, h), _backdropPaint);
      }
      canvas.restore();
    }
  }

  void _paintSnow(Canvas canvas) {
    var ns = 0;
    var nl = 0;
    final span = _viewH + 40;
    for (var i = 0; i < _snowCount; i++) {
      final z = _snowZ[i];
      final x = _snowBase[i * 2] + math.sin(_clock * 0.4 + i) * 6;
      var y = (_snowBase[i * 2 + 1] - _camY * z) % span;
      if (y < 0) y += span;
      y -= 20;
      if (z > 0.42) {
        _snowLarge[nl * 2] = x;
        _snowLarge[nl * 2 + 1] = y;
        nl++;
      } else {
        _snowSmall[ns * 2] = x;
        _snowSmall[ns * 2 + 1] = y;
        ns++;
      }
    }
    canvas.drawRawPoints(ui.PointMode.points, Float32List.sublistView(_snowSmall, 0, ns * 2), _snowPaintSmall);
    canvas.drawRawPoints(ui.PointMode.points, Float32List.sublistView(_snowLarge, 0, nl * 2), _snowPaintLarge);
  }

  void _paintWalls(Canvas canvas) {
    final first = (_camY / DescentArt.chunkHeight).floor() - 0;
    final last = ((_camY + _viewH) / DescentArt.chunkHeight).floor();
    for (var ci = math.max(0, first); ci <= last; ci++) {
      final pic = _wallChunks[ci] ??= art.buildWallChunk(sim.track, ci);
      canvas.drawPicture(pic);
    }
    // Pre-bake the next chunk so it never hitches on entry.
    _wallChunks[last + 1] ??= art.buildWallChunk(sim.track, last + 1);
    _wallChunks.removeWhere((k, p) {
      final drop = k < first - 1 || k > last + 2;
      if (drop) p.dispose();
      return drop;
    });
  }

  void _paintLantern(Canvas canvas) {
    final fy = sim.track.finishY;
    final dist = fy - (_camY + _viewH);
    if (dist > 2600) return;
    final k = (1 - dist / 2600).clamp(0.0, 1.0);
    const cx = TrenchTrack.center;
    final cy = fy + 380;
    _lanternPaint.shader = ui.Gradient.radial(
      Offset(cx, cy),
      700,
      [
        Color.fromRGBO(255, 214, 120, 0.55 * k),
        Color.fromRGBO(255, 170, 60, 0.18 * k),
        const Color(0x00FF9A30),
      ],
      const [0.0, 0.35, 1.0],
    );
    canvas.drawCircle(Offset(cx, cy), 700, _lanternPaint);
    // Rotating rings around the Lantern core.
    _stroke
      ..strokeWidth = 2
      ..blendMode = BlendMode.plus;
    for (var i = 0; i < 3; i++) {
      final r = 120.0 + i * 70 + math.sin(_clock * 1.2 + i) * 6;
      _stroke.color = Color.fromRGBO(255, 220, 150, 0.35 * k / (i + 1));
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: r),
        _clock * (0.6 - i * 0.25),
        math.pi * 1.3,
        false,
        _stroke,
      );
    }
    // Finish line.
    _fill
      ..shader = null
      ..blendMode = BlendMode.plus
      ..color = Color.fromRGBO(255, 225, 150, 0.5 + 0.3 * math.sin(_clock * 6));
    canvas.drawRect(Rect.fromLTRB(0, fy - 2, 390, fy + 2), _fill);
    _fill.color = const Color(0x22FFD98A);
    canvas.drawRect(Rect.fromLTRB(0, fy - 14, 390, fy + 14), _fill);
    _fill.blendMode = BlendMode.srcOver;
    _stroke.blendMode = BlendMode.srcOver;
  }

  void _paintEntities(Canvas canvas) {
    final t = sim.time;
    final track = sim.track;
    final hb = 1 << (sim.human?.index ?? 7);

    // Lumen crystals (painted sprite, pointing out of the rock).
    final crySrc = Rect.fromLTWH(0, 0, art.crystal.width.toDouble(), art.crystal.height.toDouble());
    final cs = track.firstCrystalFrom(_camY - 40);
    for (var i = cs; i < track.crystals.length; i++) {
      final c = track.crystals[i];
      if (c.y > _camY + _viewH + 40) break;
      final spent = c.grazedMask & hb != 0;
      final pulse = 0.75 + 0.25 * math.sin(_clock * 3 + i);
      final size = c.size * 2.5;
      _glow.add(
        c.x + c.dir * size * 0.3,
        c.y,
        size * 1.1,
        spent ? const Color(0x22FFD166) : DescentColors.lumen.withValues(alpha: 0.45 * pulse),
      );
      canvas.save();
      canvas.translate(c.x, c.y);
      canvas.rotate(c.dir * math.pi / 2 + (hash01(c.shapeSeed & 0xFFFF, 3) - 0.5) * 0.6);
      _sprite.color = Color.fromRGBO(0, 0, 0, spent ? 0.45 : 1);
      canvas.drawImageRect(
        art.crystal,
        crySrc,
        Rect.fromLTWH(-size / 2, -size * 0.92, size, size * art.crystal.height / art.crystal.width),
        _sprite,
      );
      canvas.restore();
    }
    _sprite.color = const Color(0xFF000000);

    // Thermal vents: rock fissure always visible, fire jet when active.
    final vw = art.vent.width.toDouble();
    final vh = art.vent.height.toDouble();
    const rockFrac = 0.30; // right part of the painting is the rock mouth
    for (final v in track.vents) {
      if (!_onScreen(v.y)) continue;
      final wall = v.side < 0 ? track.leftAt(v.y) : track.rightAt(v.y);
      const drawW = DescentTuning.ventReach + 40;
      final drawH = drawW * vh / vw;
      canvas.save();
      canvas.translate(wall, v.y);
      // Painting jets toward -x from a rock on the right: mirror for left walls.
      if (v.side < 0) canvas.scale(-1, 1);
      final rockDst = Rect.fromLTWH(-drawW * rockFrac, -drawH / 2, drawW * rockFrac, drawH);
      canvas.drawImageRect(art.vent, Rect.fromLTWH(vw * (1 - rockFrac), 0, vw * rockFrac, vh), rockDst, _sprite);
      if (v.isJetting(t)) {
        final flicker = 0.9 + 0.1 * math.sin(_clock * 40);
        _sprite.color = const Color(0xFF000000);
        canvas.save();
        canvas.scale(flicker, 1);
        canvas.drawImageRect(
          art.vent,
          Rect.fromLTWH(0, 0, vw * (1 - rockFrac), vh),
          Rect.fromLTWH(-drawW, -drawH / 2, drawW * (1 - rockFrac), drawH),
          _flamePaint,
        );
        canvas.restore();
      }
      canvas.restore();
      if (v.isWarning(t)) {
        final k = v.cycle(t) / DescentTuning.ventWarn;
        _glow.add(wall - v.side * 10, v.y, 18 + 34 * k, DescentColors.vent.withValues(alpha: 0.25 + 0.55 * k));
      } else if (v.isJetting(t)) {
        _glow.add(wall - v.side * 50, v.y, 80, DescentColors.vent.withValues(alpha: 0.55));
      }
    }

    // Supply caches (painted Tidewarden capsule, bobbing and turning).
    final cacheSrc = Rect.fromLTWH(0, 0, art.cache.width.toDouble(), art.cache.height.toDouble());
    for (final c in track.caches) {
      if (!_onScreen(c.y)) continue;
      final ready = c.cooldown <= 0;
      if (ready) _glow.add(c.x, c.y, 40, const Color(0x99FFC14D));
      canvas.save();
      canvas.translate(c.x, c.y + math.sin(_clock * 2.4 + c.x) * 3);
      canvas.rotate(math.sin(_clock * 1.1 + c.x * 0.03) * 0.35);
      _sprite.color = Color.fromRGBO(0, 0, 0, ready ? 1 : 0.18);
      const s = 38.0;
      canvas.drawImageRect(art.cache, cacheSrc, const Rect.fromLTWH(-s / 2, -s / 2, s, s), _sprite);
      canvas.restore();
    }
    _sprite.color = const Color(0xFF000000);

    // Glass jellies (painted, breathing pulse).
    final jSrc = Rect.fromLTWH(0, 0, art.jelly.width.toDouble(), art.jelly.height.toDouble());
    for (var ji = 0; ji < track.jellies.length; ji++) {
      final j = track.jellies[ji];
      if (!_onScreen(j.y) || !sim.jellyActive(ji)) continue;
      final x = j.xAt(t);
      final y = j.yAt(t);
      final pulse = math.sin(_clock * 3.2 + j.phase);
      _glow.add(x, y - 4, 44, const Color(0x66B06BFF));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(math.sin(_clock * 0.9 + j.phase) * 0.12);
      canvas.scale(1 + 0.07 * pulse, 1 - 0.06 * pulse);
      const s = 50.0;
      canvas.drawImageRect(art.jelly, jSrc, Rect.fromLTWH(-s / 2, -s * 0.45, s, s * art.jelly.height / art.jelly.width), _sprite);
      canvas.restore();
    }

    // Echo Trail orbs.
    final orbSrc = Rect.fromLTWH(0, 0, art.crystal.width.toDouble(), art.crystal.height.toDouble());
    for (final o in sim.orbs) {
      if (!o.active || !_onScreen(o.y)) continue;
      final pulse = 0.8 + 0.2 * math.sin(_clock * 6 + o.x);
      _glow.add(o.x, o.y, 30 * pulse, DescentColors.lumen.withValues(alpha: 0.8));
      canvas.save();
      canvas.translate(o.x, o.y);
      canvas.rotate(_clock * 2 + o.x);
      canvas.drawImageRect(art.crystal, orbSrc, const Rect.fromLTWH(-10, -12, 20, 24), _sprite);
      canvas.restore();
    }

    // Target Range drone-mines.
    final droneSrc = Rect.fromLTWH(0, 0, art.mine.width.toDouble(), art.mine.height.toDouble());
    for (final d in sim.drones) {
      if (!d.alive || !_onScreen(d.y)) continue;
      final x = d.xAt(t);
      final blink = math.sin(_clock * 10 + d.y) > 0 ? 1.0 : 0.5;
      _glow.add(x, d.y, 46, DescentColors.danger.withValues(alpha: 0.55 * blink));
      canvas.save();
      canvas.translate(x, d.y);
      canvas.rotate(_clock * 1.5 + d.phase);
      canvas.drawImageRect(art.mine, droneSrc, const Rect.fromLTWH(-18, -18, 36, 36), _sprite);
      canvas.restore();
    }

    // Siphonophore current ribbons (glowing slipstream organisms).
    for (final cr in track.currents) {
      final ya = math.max(cr.y0, _camY - 40);
      final yb = math.min(cr.y1, _camY + _viewH + 40);
      if (ya >= yb) continue;
      _scratch.reset();
      var first = true;
      for (var y = ya; y <= yb; y += 14) {
        final x = cr.xAt(y) + math.sin(_clock * 3 + y * 0.03) * 3;
        if (first) {
          _scratch.moveTo(x, y);
          first = false;
        } else {
          _scratch.lineTo(x, y);
        }
      }
      for (final (w, a) in const [(46.0, 0.05), (20.0, 0.10), (4.0, 0.45)]) {
        _stroke
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round
          ..blendMode = BlendMode.plus
          ..color = Color.fromRGBO(120, 240, 255, a);
        canvas.drawPath(_scratch, _stroke);
      }
      _stroke.blendMode = BlendMode.srcOver;
      final len = cr.y1 - cr.y0;
      for (var k = 0; k < 10; k++) {
        final y = cr.y0 + ((_clock * 260 + k * len / 10) % len);
        if (y < ya || y > yb) continue;
        _glow.add(cr.xAt(y), y, 14, const Color(0xCC9FF3FF));
      }
    }

    // Spore-urchins (reactive wall flora).
    final urchinSrc = Rect.fromLTWH(0, 0, art.mine.width.toDouble(), art.mine.height.toDouble());
    for (var i = 0; i < track.urchins.length; i++) {
      final u = track.urchins[i];
      if (!_onScreen(u.y)) continue;
      final ready = sim.urchinReady(i);
      final pulse = 0.7 + 0.3 * math.sin(_clock * 4 + i);
      if (ready) _glow.add(u.x - u.side * 4, u.y, 30, Color.fromRGBO(124, 255, 178, 0.45 * pulse));
      canvas.save();
      canvas.translate(u.x - u.side * 4, u.y);
      canvas.rotate(_clock * 0.3 + i);
      _urchinPaint.color = Color.fromRGBO(0, 0, 0, ready ? 1 : 0.3);
      const s = 30.0;
      canvas.drawImageRect(art.mine, urchinSrc, const Rect.fromLTWH(-s / 2, -s / 2, s, s), _urchinPaint);
      canvas.restore();
    }

    // Spore clouds.
    for (final c in sim.spores) {
      if (!c.active || !_onScreen(c.y)) continue;
      final r = c.radius;
      for (var k = 0; k < 5; k++) {
        final a = k / 5 * math.pi * 2 + c.age * 0.5;
        canvas.save();
        canvas.translate(c.x + math.cos(a) * r * 0.35, c.y + math.sin(a) * r * 0.3);
        canvas.scale(r * 0.75);
        canvas.drawCircle(Offset.zero, 1, _sporePaint);
        canvas.restore();
      }
      for (var k = 0; k < 6; k++) {
        final a = k * 1.1 + c.age * 0.8;
        _glow.add(c.x + math.cos(a) * r * 0.5, c.y + math.sin(a * 1.3) * r * 0.4, 10, const Color(0xAA7CFFB2));
      }
    }

    // Electric eels & stingrays.
    for (final p in track.patrols) {
      final py = p.yAt(t);
      if (!_onScreen(py)) continue;
      final px = p.xAt(t);
      final dir = p.dirAt(t);
      final flicker = math.sin(_clock * 23 + p.y) > 0.2 ? 1.0 : 0.6;
      _glow.add(px, py, p.kind == PatrolKind.eel ? 54 : 80, Color.fromRGBO(120, 220, 255, 0.35 * flicker));
      canvas.save();
      canvas.translate(px, py);
      if (p.kind == PatrolKind.eel) {
        // Painted eel swims toward +y (head at the bottom); turn it to lead.
        canvas.rotate(dir > 0 ? -math.pi / 2 : math.pi / 2);
        canvas.rotate(math.sin(_clock * 6 + p.y) * 0.08);
        const len = 104.0;
        final w = len * art.eel.width / art.eel.height;
        canvas.drawImageRect(
          art.eel,
          Rect.fromLTWH(0, 0, art.eel.width.toDouble(), art.eel.height.toDouble()),
          Rect.fromLTWH(-w / 2, -len / 2, w, len),
          _sprite,
        );
      } else {
        // Painted ray faces up-right; mirror for leftward sweeps.
        if (dir < 0) canvas.scale(-1, 1);
        canvas.rotate(math.pi / 4 + math.sin(_clock * 2 + p.y) * 0.06);
        canvas.scale(1, 1 + 0.06 * math.sin(_clock * 4 + p.y));
        const w = 128.0;
        final h = w * art.stingray.height / art.stingray.width;
        canvas.drawImageRect(
          art.stingray,
          Rect.fromLTWH(0, 0, art.stingray.width.toDouble(), art.stingray.height.toDouble()),
          Rect.fromLTWH(-w / 2, -h / 2, w, h),
          _sprite,
        );
      }
      canvas.restore();
    }

    // Tow cables (harpoon in flight + during the yank).
    _stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xCCFFD98A);
    for (final sh in sim.shots) {
      if (!sh.active || sh.type != WeaponType.vortexTowHarpoon) continue;
      final o = sim.racers[sh.owner];
      canvas.drawLine(Offset(o.x, o.y + 30), Offset(sh.x, sh.y - 14), _stroke);
    }
    for (final tt in sim.tethers) {
      if (!tt.active) continue;
      final o = sim.racers[tt.owner];
      final tg = sim.racers[tt.target];
      canvas.drawLine(Offset(o.x, o.y + 30), Offset(tg.x, tg.y - 30), _stroke);
      _glow.add(tg.x, tg.y - 30, 24, const Color(0xAAFFD98A));
    }

    // Projectiles, oriented along their flight.
    for (final sh in sim.shots) {
      if (!sh.active || !_onScreen(sh.y)) continue;
      final img = art.weapons[sh.type]!;
      final (w, h, glowC) = switch (sh.type) {
        WeaponType.cavitationTorpedo => (16.0, 44.0, const Color(0xAA9FE8FF)),
        WeaponType.depthChargeFusion => (22.0, 44.0, const Color(0xCCFF8A3D)),
        WeaponType.vortexTowHarpoon => (22.0, 36.0, const Color(0x99FFD98A)),
        WeaponType.trenchBouncerFlak => (8.0, 42.0, const Color(0xAA7DF9FF)),
        WeaponType.bioluminescentSwarm => (8.0, 40.0, const Color(0xAAC08BFF)),
        _ => (12.0, 30.0, const Color(0x88FFFFFF)),
      };
      _glow.add(sh.x, sh.y, h * 0.7, glowC);
      canvas.save();
      canvas.translate(sh.x, sh.y);
      canvas.rotate(math.atan2(-sh.vx, sh.vy));
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(-w / 2, -h * 0.75, w, h),
        sh.type == WeaponType.vortexTowHarpoon ? _sprite : _flamePaint,
      );
      canvas.restore();
    }

    // Hydro-Shock Nova rings.
    final nova = art.weapons[WeaponType.hydroShockNova]!;
    for (final p in sim.pulses) {
      if (!p.active) continue;
      final r = math.max(10.0, p.radius);
      final fade = (1 - (p.age - DescentTuning.novaGrow).clamp(0.0, 0.25) / 0.25);
      _flamePaint.color = Color.fromRGBO(0, 0, 0, fade);
      canvas.drawImageRect(
        nova,
        Rect.fromLTWH(0, 0, nova.width.toDouble(), nova.height.toDouble()),
        Rect.fromCircle(center: Offset(p.x, p.y), radius: r * 1.15),
        _flamePaint,
      );
      _flamePaint.color = const Color(0xFF000000);
    }

    // Rail-Lance (charge telegraph → piercing beam) and Cryo side beams.
    final beamImg = art.weapons[WeaponType.abyssalRailLance]!;
    final iceImg = art.weapons[WeaponType.cryoWakeCutter]!;
    for (final b in sim.beams) {
      if (!b.active) continue;
      if (b.type == WeaponType.abyssalRailLance) {
        if (!b.fired) {
          final k = (b.age / DescentTuning.lanceCharge).clamp(0.0, 1.0);
          _stroke
            ..strokeWidth = 1 + 2 * k
            ..color = Color.fromRGBO(125, 249, 255, 0.15 + 0.5 * k * (0.6 + 0.4 * math.sin(_clock * 40)));
          canvas.drawLine(Offset(b.x, b.y0), Offset(b.x, b.y0 + DescentTuning.lanceLength), _stroke);
          _glow.add(b.x, b.y0, 18 + 30 * k, Color.fromRGBO(125, 249, 255, 0.4 + 0.5 * k));
        } else {
          final fade = 1 - (b.age / DescentTuning.lanceShow).clamp(0.0, 1.0);
          _flamePaint.color = Color.fromRGBO(0, 0, 0, fade);
          canvas.save();
          canvas.translate(b.x, (b.y0 + b.y1) / 2);
          canvas.rotate(math.pi / 2);
          final len = b.y1 - b.y0;
          canvas.drawImageRect(
            beamImg,
            Rect.fromLTWH(0, 0, beamImg.width.toDouble(), beamImg.height.toDouble()),
            Rect.fromCenter(center: Offset.zero, width: len, height: 54),
            _flamePaint,
          );
          canvas.restore();
          _flamePaint.color = const Color(0xFF000000);
        }
      } else {
        final fade = 1 - (b.age / DescentTuning.cutterShow).clamp(0.0, 1.0);
        _flamePaint.color = Color.fromRGBO(0, 0, 0, fade);
        canvas.drawImageRect(
          iceImg,
          Rect.fromLTWH(0, 0, iceImg.width.toDouble(), iceImg.height.toDouble()),
          Rect.fromLTRB(b.xl, b.y0 - 26, b.xr, b.y0 + 26),
          _flamePaint,
        );
        _flamePaint.color = const Color(0xFF000000);
      }
    }

    _glow.flush(canvas);
  }

  void _paintPods(Canvas canvas, double alpha) {
    final hIndex = sim.human?.index ?? -1;
    // Headlight cones first (under every hull).
    for (var i = 0; i < sim.racers.length; i++) {
      final r = sim.racers[i];
      if (r.eliminated) continue;
      final x = r.prevX + (r.x - r.prevX) * alpha;
      final y = r.prevY + (r.y - r.prevY) * alpha;
      if (!_onScreen(y)) continue;
      final pv = _pods[i];
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(-r.bank);
      canvas.drawPath(pv.cone, pv.conePaint);
      canvas.restore();
      _glow.add(x, y - pv.height / 2, r.boosting ? 46 : 24, pv.color.withValues(alpha: r.boosting ? 0.9 : 0.55));
      _glow.add(x, y + pv.height / 2 - 4, 16, const Color(0xCCFFE6B0));
    }
    _glow.flush(canvas);

    for (var i = 0; i < sim.racers.length; i++) {
      final r = sim.racers[i];
      if (r.eliminated) continue;
      final x = r.prevX + (r.x - r.prevX) * alpha;
      final y = r.prevY + (r.y - r.prevY) * alpha;
      if (!_onScreen(y)) continue;
      final pv = _pods[i];

      // Pilot special auras.
      if (r.specialActive) {
        switch (r.pilot.special) {
          case SpecialType.riptide:
            _glow.add(x, y, 70, pv.color.withValues(alpha: 0.6));
            _glow.add(x, y - 40, 50, pv.color.withValues(alpha: 0.4));
          case SpecialType.breakwater:
            _stroke
              ..strokeWidth = 4
              ..color = const Color(0xCCFFB054);
            canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: pv.width + 40, height: pv.height + 34), _stroke);
            _glow.add(x, y, 74, const Color(0x55FF9F43));
          case SpecialType.resonance:
          case SpecialType.afterglow:
            _glow.add(x, y, 90, pv.color.withValues(alpha: 0.5));
        }
        _glow.flush(canvas);
      }

      // Draft wake highlight behind the pod you are drafting.
      final h = sim.human;
      if (h != null && h.drafting && i != hIndex) {
        final gap = r.y - h.y;
        if (gap > 30 && gap < 240 && (r.x - h.x).abs() < 34) {
          // Soft bubbling wake column behind the pod being drafted.
          for (var k = 0; k < 6; k++) {
            final wy = y - pv.height / 2 - 20 - k * 30 - (_clock * 90 % 30);
            _glow.add(x + math.sin(_clock * 5 + k) * 4, wy, 22 - k * 2.0, Color.fromRGBO(159, 243, 255, 0.28 - k * 0.04));
          }
          _glow.flush(canvas);
        }
      }

      // Name tag.
      final tag = pv.tag;
      if (tag != null) {
        tag.paint(canvas, Offset(x - tag.width / 2, y - pv.height / 2 - 22));
      }

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(-r.bank);
      // Identity halo.
      _haloPaint.color = pv.color.withValues(alpha: i == hIndex ? 0.75 : 0.35);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: pv.width + 16, height: pv.height + 10),
        _haloPaint,
      );
      final dst = Rect.fromCenter(center: Offset.zero, width: pv.width, height: pv.height);
      canvas.drawImageRect(pv.image, pv.src, dst, pv.tintPaint ?? _spritePaint);
      if (r.hitFlash > 0) {
        _flashPaint.colorFilter = ColorFilter.mode(
          Color.fromRGBO(255, 255, 255, (r.hitFlash / 0.45).clamp(0.0, 1.0) * 0.5),
          BlendMode.srcATop,
        );
        canvas.drawImageRect(pv.image, pv.src, dst, _flashPaint);
      }
      canvas.restore();

      if (i == hIndex) {
        // "YOU" marker chevron.
        _scratch
          ..reset()
          ..moveTo(x - 6, y - pv.height / 2 - 16)
          ..lineTo(x + 6, y - pv.height / 2 - 16)
          ..lineTo(x, y - pv.height / 2 - 8)
          ..close();
        _fill.color = DescentColors.gold;
        canvas.drawPath(_scratch, _fill);
      }
    }
  }

  void _paintIndicators(Canvas canvas, double alpha) {
    if (!hasHuman) return;
    for (var i = 0; i < sim.racers.length; i++) {
      final r = sim.racers[i];
      if (r.isHuman || r.eliminated) continue;
      final sy = r.y - _camY;
      final pv = _pods[i];
      if (sy > _viewH + 10) {
        _chevron(canvas, r.x.clamp(16, 374), _viewH - 70, true, pv.color, ((sy - _viewH) / 600).clamp(0.0, 1.0));
      } else if (sy < -10) {
        _chevron(canvas, r.x.clamp(16, 374), 58, false, pv.color, (-sy / 600).clamp(0.0, 1.0));
      }
    }
  }

  void _chevron(Canvas canvas, double x, double y, bool down, Color c, double far) {
    final s = 9 - far * 4;
    final d = down ? 1.0 : -1.0;
    _scratch
      ..reset()
      ..moveTo(x - s, y - d * s * 0.5)
      ..lineTo(x, y + d * s * 0.7)
      ..lineTo(x + s, y - d * s * 0.5);
    _stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = c.withValues(alpha: 0.9 - far * 0.5);
    canvas.drawPath(_scratch, _stroke);
  }

  void _paintSpeedLines(Canvas canvas) {
    final h = sim.human;
    if (h == null || !h.boosting) return;
    _stroke
      ..strokeWidth = 1.4
      ..color = const Color(0x40E8FBFF);
    for (var i = 0; i < 14; i++) {
      final x = hash01(i, 3) * 390;
      final speed = 900 + hash01(i, 5) * 900;
      final len = 60 + hash01(i, 9) * 80;
      final y = _viewH - ((_clock * speed + hash01(i, 7) * 2000) % (_viewH + len));
      canvas.drawLine(Offset(x, y), Offset(x, y + len), _stroke);
    }
  }

  void _paintScreenOverlays(Canvas canvas) {
    final rect = Rect.fromLTWH(0, 0, size.x, size.y);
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
        canvas.scale(size.x * (0.45 + 0.2 * k));
        _inkOverlay.color = Color.fromRGBO(0, 0, 0, k);
        canvas.drawCircle(Offset.zero, 1, _inkOverlay);
        canvas.restore();
      }
    }
    if (h.stunned) {
      _fill
        ..shader = null
        ..color = Color.fromRGBO(255, 60, 80, 0.04 + 0.03 * math.sin(_clock * 30));
      canvas.drawRect(rect, _fill);
    }
  }
}
