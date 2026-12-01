import 'dart:math' as math;
import 'dart:typed_data';

import 'package:hadal/features/descent/sim/descent_rng.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';

class Pillar {
  Pillar(this.x, this.y, this.r, this.shapeSeed);
  final double x;
  final double y;
  final double r;
  final int shapeSeed;
  int nearMissMask = 0;
}

class Crystal {
  Crystal(this.x, this.y, this.dir, this.size, this.shapeSeed);
  final double x;
  final double y;

  /// `+1` grows toward +x (from a left wall), `-1` toward −x.
  final double dir;
  final double size;
  final int shapeSeed;
  int grazedMask = 0;

  double get tipX => x + dir * size * 0.6;
}

class CacheSpot {
  CacheSpot(this.x, this.y);
  final double x;
  final double y;
  double cooldown = 0;
}

class JellySpawn {
  JellySpawn(this.x, this.y, this.amp, this.freq, this.phase);
  final double x;
  final double y;
  final double amp;
  final double freq;
  final double phase;

  double xAt(double t) => x + amp * math.sin(t * freq + phase);
  double yAt(double t) => y + 10 * math.sin(t * freq * 1.7 + phase);
}

class Vent {
  Vent(this.y, this.side, this.phase);
  final double y;

  /// `-1` = mounted on the left wall (jets toward +x), `+1` = right wall.
  final int side;
  final double phase;

  double cycle(double t) =>
      ((t + phase) % DescentTuning.ventPeriod + DescentTuning.ventPeriod) %
      DescentTuning.ventPeriod;

  bool isWarning(double t) => cycle(t) < DescentTuning.ventWarn;

  bool isJetting(double t) {
    final c = cycle(t);
    return c >= DescentTuning.ventWarn &&
        c < DescentTuning.ventWarn + DescentTuning.ventJet;
  }
}

class IslandSpan {
  IslandSpan(this.y0, this.y1, this.cx, this.maxHalf);
  final double y0;
  final double y1;
  final double cx;
  final double maxHalf;
}

enum PatrolKind { eel, stingray }

/// Electric eel / stingray sweeping across the lane (ecosystem rulebook).
class Patrol {
  Patrol(this.kind, this.y, this.xMin, this.xMax, this.speed, this.phase);
  final PatrolKind kind;
  final double y;
  final double xMin;
  final double xMax;
  final double speed;
  final double phase;
  int grazeMask = 0;

  double xAt(double t) => xMin + (xMax - xMin) * (0.5 + 0.5 * math.sin(t * speed + phase));
  double yAt(double t) =>
      y + (kind == PatrolKind.stingray ? 30.0 : 8.0) * math.sin(t * speed * 1.7 + phase);

  /// +1 while swimming toward +x.
  double dirAt(double t) => math.cos(t * speed + phase) >= 0 ? 1 : -1;

  /// Body modelled as a horizontal capsule.
  double get halfLength => kind == PatrolKind.eel ? 42 : 30;
  double get radius => kind == PatrolKind.eel ? 11 : 24;
}

/// Reactive wall flora: bursts into a vision-blocking spore cloud when hit.
class Urchin {
  Urchin(this.x, this.y, this.side);
  final double x;
  final double y;
  final int side;
}

/// Siphonophore current ribbon: riding it acts as a slipstream.
class CurrentRibbon {
  CurrentRibbon(this.y0, this.y1, this.cx, this.amp, this.waves, this.phase);
  final double y0;
  final double y1;
  final double cx;
  final double amp;
  final double waves;
  final double phase;

  double xAt(double y) =>
      cx + amp * math.sin((y - y0) / (y1 - y0) * math.pi * 2 * waves + phase);
}

/// Bioluminescent kelp reef rooted on a wall.
class Reef {
  Reef(this.x, this.y, this.side, this.scale, this.phase);
  final double x;
  final double y;
  final int side;
  final double scale;
  final double phase;

  /// How far the fronds reach into the lane, and their half-height.
  double get reach => 62 * scale;
  double get halfHeight => 38 * scale;
}

enum _Feature { island, pillars, jellies, vents, crystalRun, eel, stingray, current }

class _Planned {
  _Planned(this.type, this.y0, this.y1);
  final _Feature type;
  final double y0;
  final double y1;
}

/// Seeded trench layout. Identical for every client given the same seed.
class TrenchTrack {
  TrenchTrack._(this.seed, int rows)
    : left = Float64List(rows),
      right = Float64List(rows),
      islandCx = Float64List(rows),
      islandHalf = Float64List(rows);

  static const double rowStep = 20.0;
  static const double extraBelowFinish = 1800.0;
  static const double center = DescentTuning.trackWidth * 0.5;

  final int seed;
  final Float64List left;
  final Float64List right;
  final Float64List islandCx;
  final Float64List islandHalf;
  final List<Pillar> pillars = [];
  final List<Crystal> crystals = [];
  final List<CacheSpot> caches = [];
  final List<JellySpawn> jellies = [];
  final List<Vent> vents = [];
  final List<IslandSpan> islands = [];
  final List<Patrol> patrols = [];
  final List<Urchin> urchins = [];
  final List<CurrentRibbon> currents = [];
  final List<Reef> reefs = [];

  double get finishY => DescentTuning.finishY;
  double get totalLength => (left.length - 1) * rowStep;

  // ---------------------------------------------------------------- lookups

  double _sample(Float64List arr, double y) {
    final f = y / rowStep;
    if (f <= 0) return arr[0];
    final i = f.floor();
    if (i >= arr.length - 1) return arr[arr.length - 1];
    final t = f - i;
    return arr[i] + (arr[i + 1] - arr[i]) * t;
  }

  double leftAt(double y) => _sample(left, y);
  double rightAt(double y) => _sample(right, y);
  double islandHalfAt(double y) => _sample(islandHalf, y);
  double islandCxAt(double y) => _sample(islandCx, y);

  /// Index of the first element with `y >= minY` (lists are y-sorted).
  static int lowerBound<T>(List<T> list, double minY, double Function(T) yOf) {
    var lo = 0;
    var hi = list.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (yOf(list[mid]) < minY) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  int firstPillarFrom(double y) => lowerBound(pillars, y, (p) => p.y);
  int firstCrystalFrom(double y) => lowerBound(crystals, y, (c) => c.y);

  void resetRuntimeState() {
    for (final p in pillars) {
      p.nearMissMask = 0;
    }
    for (final c in crystals) {
      c.grazedMask = 0;
    }
    for (final c in caches) {
      c.cooldown = 0;
    }
    for (final p in patrols) {
      p.grazeMask = 0;
    }
  }

  // ------------------------------------------------------------- generation

  static double _smooth(double e0, double e1, double x) {
    final t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  static TrenchTrack generate(int seed) {
    final rng = DescentRng(seed);
    const finish = DescentTuning.finishY;
    final rows = ((finish + extraBelowFinish) / rowStep).ceil() + 1;
    final track = TrenchTrack._(seed, rows);

    final p1 = rng.range(0, 6.28);
    final p2 = rng.range(0, 6.28);
    final p3 = rng.range(0, 6.28);
    final p4 = rng.range(0, 6.28);

    // 1. Plan features down the trench.
    final plan = <_Planned>[];
    var cursor = 1500.0;
    _Feature? last;
    while (true) {
      final roll = rng.next();
      final deep = cursor / finish;
      var type = roll < 0.20
          ? _Feature.island
          : roll < 0.38
          ? _Feature.pillars
          : roll < 0.50
          ? _Feature.jellies
          : roll < 0.62
          ? _Feature.vents
          : roll < 0.72
          ? _Feature.crystalRun
          : roll < 0.84
          ? (deep > 0.35 ? _Feature.eel : _Feature.stingray)
          : roll < 0.92
          ? (deep < 0.7 ? _Feature.stingray : _Feature.eel)
          : _Feature.current;
      if (type == last && type == _Feature.island) type = _Feature.pillars;
      final len = switch (type) {
        _Feature.island => rng.range(760, 1000),
        _Feature.pillars => 560.0,
        _Feature.jellies => 600.0,
        _Feature.vents => 640.0,
        _Feature.crystalRun => 520.0,
        _Feature.eel => 420.0,
        _Feature.stingray => 460.0,
        _Feature.current => rng.range(650, 900),
      };
      if (cursor + len > finish - 1300) break;
      plan.add(_Planned(type, cursor, cursor + len));
      last = type;
      cursor += len + rng.range(280, 440);
    }

    for (final f in plan) {
      if (f.type == _Feature.island) {
        final side = rng.sign();
        final cx = center + side * rng.range(20, 34);
        track.islands.add(IslandSpan(f.y0, f.y1, cx, rng.range(56, 70)));
      }
    }

    // 2. Wall profile.
    for (var i = 0; i < rows; i++) {
      final y = i * rowStep;
      var c =
          center + 44 * math.sin(y / 860 + p1) + 18 * math.sin(y / 330 + p2);
      var w = 262 + 34 * math.sin(y / 640 + p3) + 14 * math.sin(y / 210 + p4);

      final s = _smooth(700, 1300, y);
      c = center + (c - center) * s;
      w = 320 + (w - 320) * s;

      for (final f in plan) {
        if (f.type == _Feature.vents) {
          final e =
              _smooth(f.y0 - 200, f.y0, y) * (1 - _smooth(f.y1, f.y1 + 200, y));
          w -= 18 * e;
        }
      }
      for (final isl in track.islands) {
        final e =
            _smooth(isl.y0 - 320, isl.y0 - 40, y) *
            (1 - _smooth(isl.y1 + 40, isl.y1 + 320, y));
        w = w + (368 - w) * e;
        c = c + (center - c) * e;
      }

      final f = _smooth(finish - 1100, finish - 300, y);
      w = w + (356 - w) * f;
      c = c + (center - c) * f;

      track.left[i] = c - w / 2;
      track.right[i] = c + w / 2;
    }

    // Jagged rock noise (value noise, control point every 3 rows).
    final ctrl = rows ~/ 3 + 2;
    final nl = Float64List(ctrl);
    final nr = Float64List(ctrl);
    for (var k = 0; k < ctrl; k++) {
      nl[k] = rng.range(-1, 1);
      nr[k] = rng.range(-1, 1);
    }
    for (var i = 0; i < rows; i++) {
      final k = i ~/ 3;
      final t = (i % 3) / 3.0;
      final a = nl[k] + (nl[k + 1] - nl[k]) * t;
      final b = nr[k] + (nr[k + 1] - nr[k]) * t;
      track.left[i] = (track.left[i] + 7 * a).clamp(6.0, 200.0);
      track.right[i] = (track.right[i] - 7 * b).clamp(190.0, 384.0);
    }

    // Island bodies.
    for (final isl in track.islands) {
      final i0 = (isl.y0 / rowStep).ceil();
      final i1 = (isl.y1 / rowStep).floor();
      for (var i = i0; i <= i1 && i < rows; i++) {
        final t = (i * rowStep - isl.y0) / (isl.y1 - isl.y0);
        final half =
            isl.maxHalf * math.pow(math.sin(math.pi * t), 0.55).toDouble() +
            rng.range(-3, 3);
        track.islandCx[i] = isl.cx;
        track.islandHalf[i] = half < 0 ? 0 : half;
      }
    }

    // 3. Populate features.
    for (final f in plan) {
      switch (f.type) {
        case _Feature.island:
          _populateIsland(track, rng, f);
        case _Feature.pillars:
          _populatePillars(track, rng, f);
        case _Feature.jellies:
          _populateJellies(track, rng, f);
        case _Feature.vents:
          _populateVents(track, rng, f);
        case _Feature.crystalRun:
          _populateCrystalRun(track, rng, f);
        case _Feature.eel:
          _populatePatrol(track, rng, f, PatrolKind.eel);
        case _Feature.stingray:
          _populatePatrol(track, rng, f, PatrolKind.stingray);
        case _Feature.current:
          _populateCurrent(track, rng, f);
      }
    }

    // Spore-urchins: some guard vent mouths (jets set them off), some on walls.
    for (final v in track.vents) {
      if (rng.chance(0.5)) {
        final y = v.y + rng.sign() * 38;
        final x = v.side < 0 ? track.leftAt(y) : track.rightAt(y);
        track.urchins.add(Urchin(x, y, v.side));
      }
    }
    for (var y = 1400.0; y < finish - 900; y += rng.range(500, 800)) {
      if (!rng.chance(0.4) || _insideAny(plan, y, 40)) continue;
      final side = rng.sign();
      final x = side < 0 ? track.leftAt(y) : track.rightAt(y);
      track.urchins.add(Urchin(x, y, side));
    }

    // Kelp reefs (gameplay: drag + masks homing locks).
    final krng = DescentRng(seed ^ 0x4B31);
    for (var y = 900.0; y < finish - 500; y += 150 + krng.next() * 140) {
      for (final side in const [-1, 1]) {
        if (krng.next() > 0.34) continue;
        if (track.islandHalfAt(y) > 0.5 || track.islandHalfAt(y - 120) > 0.5) continue;
        if (track.vents.any((v) => (v.y - y).abs() < 110 && v.side == side)) continue;
        if (track.urchins.any((u) => (u.y - y).abs() < 80 && u.side == side)) continue;
        if (track.caches.any((c) => (c.y - y).abs() < 90)) continue;
        if (track.crystals.any((c) => (c.y - y).abs() < 50 && (c.dir < 0) == (side > 0))) continue;
        final x = side < 0 ? track.leftAt(y) : track.rightAt(y);
        track.reefs.add(Reef(x, y, side, 0.7 + krng.next() * 0.45, krng.next() * 6.28));
      }
    }

    // Sparse wall crystals between features.
    for (var y = 1100.0; y < finish - 600; y += rng.range(240, 420)) {
      if (_insideAny(plan, y, 60)) continue;
      if (rng.chance(0.55)) {
        final side = rng.sign();
        _addWallCrystal(track, rng, y, side);
      }
    }

    // Supply cache rows.
    var cy = 1900.0;
    while (cy < finish - 1500) {
      var y = cy;
      for (final f in plan) {
        if (f.type == _Feature.island && y > f.y0 - 260 && y < f.y1 + 260) {
          y = f.y1 + 320;
        }
      }
      for (final p in track.pillars) {
        if ((p.y - y).abs() < 70) y = p.y + 140;
      }
      final l = track.leftAt(y);
      final r = track.rightAt(y);
      for (var k = 1; k <= 3; k++) {
        track.caches.add(CacheSpot(l + (r - l) * k / 4.0, y));
      }
      cy = y + rng.range(2500, 3100);
    }

    track.pillars.sort((a, b) => a.y.compareTo(b.y));
    track.crystals.sort((a, b) => a.y.compareTo(b.y));
    track.caches.sort((a, b) => a.y.compareTo(b.y));
    track.jellies.sort((a, b) => a.y.compareTo(b.y));
    track.vents.sort((a, b) => a.y.compareTo(b.y));
    track.urchins.sort((a, b) => a.y.compareTo(b.y));
    track.reefs.sort((a, b) => a.y.compareTo(b.y));
    return track;
  }

  static bool _insideAny(List<_Planned> plan, double y, double pad) {
    for (final f in plan) {
      if (y > f.y0 - pad && y < f.y1 + pad) return true;
    }
    return false;
  }

  static void _addWallCrystal(
    TrenchTrack t,
    DescentRng rng,
    double y,
    int side,
  ) {
    final size = rng.range(14, 22);
    if (side < 0) {
      t.crystals.add(Crystal(t.leftAt(y) - 2, y, 1, size, rng.nextU32()));
    } else {
      t.crystals.add(Crystal(t.rightAt(y) + 2, y, -1, size, rng.nextU32()));
    }
  }

  static void _populateIsland(TrenchTrack t, DescentRng rng, _Planned f) {
    // Crystals line the narrow channel: risk = reward.
    final isl = t.islands.firstWhere((i) => i.y0 == f.y0);
    final narrowSide = isl.cx > center ? 1 : -1;
    var toggle = false;
    for (var y = f.y0 + 140; y < f.y1 - 120; y += rng.range(95, 125)) {
      final half = t.islandHalfAt(y);
      final size = rng.range(13, 19);
      if (toggle) {
        final x = isl.cx + narrowSide * half;
        t.crystals.add(
          Crystal(x - narrowSide * 2, y, narrowSide.toDouble(), size, rng.nextU32()),
        );
      } else {
        _addWallCrystal(t, rng, y, narrowSide);
      }
      toggle = !toggle;
    }
    // A cap rock on the island's tip makes a head-on hit possible.
    t.pillars.add(Pillar(isl.cx, isl.y0 + 34, 22, rng.nextU32()));
  }

  static void _populatePillars(TrenchTrack t, DescentRng rng, _Planned f) {
    final count = 3 + rng.nextInt(2);
    var y = f.y0 + 60;
    var side = rng.sign();
    for (var k = 0; k < count; k++) {
      final l = t.leftAt(y);
      final r = t.rightAt(y);
      final c = (l + r) / 2;
      final half = (r - l) / 2;
      final radius = rng.range(18, 27);
      final off = rng.range(0.1, 0.55) * (half - radius - 12);
      final x = c + side * off;
      t.pillars.add(Pillar(x, y, radius, rng.nextU32()));
      if (rng.chance(0.5)) {
        // Crystal on the pillar face pointing at the open lane.
        t.crystals.add(
          Crystal(x - side * (radius - 3), y, -side.toDouble(), rng.range(12, 16), rng.nextU32()),
        );
      }
      y += rng.range(125, 165);
      side = -side;
    }
  }

  static void _populateJellies(TrenchTrack t, DescentRng rng, _Planned f) {
    final n = 3 + rng.nextInt(3);
    for (var k = 0; k < n; k++) {
      final y = f.y0 + k * (f.y1 - f.y0) / n + rng.range(0, 60);
      final l = t.leftAt(y);
      final r = t.rightAt(y);
      final c = (l + r) / 2;
      final half = (r - l) / 2;
      final amp = rng.range(20, 48);
      final x = (c + rng.range(-0.5, 0.5) * half).clamp(l + amp + 24, r - amp - 24);
      t.jellies.add(JellySpawn(x, y, amp, rng.range(0.6, 1.3), rng.range(0, 6.28)));
    }
  }

  static void _populateVents(TrenchTrack t, DescentRng rng, _Planned f) {
    final n = 2 + rng.nextInt(2);
    var side = rng.sign();
    for (var k = 0; k < n; k++) {
      final y = f.y0 + 100 + k * 190.0;
      t.vents.add(Vent(y, side, rng.range(0, DescentTuning.ventPeriod)));
      side = -side;
    }
  }

  static void _populatePatrol(TrenchTrack t, DescentRng rng, _Planned f, PatrolKind kind) {
    final y = (f.y0 + f.y1) / 2;
    final l = t.leftAt(y);
    final r = t.rightAt(y);
    final margin = kind == PatrolKind.eel ? 46.0 : 56.0;
    final speed = kind == PatrolKind.eel ? rng.range(0.9, 1.3) : rng.range(0.55, 0.85);
    t.patrols.add(Patrol(kind, y, l + margin, r - margin, speed, rng.range(0, 6.28)));
    if (kind == PatrolKind.eel && rng.chance(0.4)) {
      // A second eel offset in phase makes a gauntlet.
      t.patrols.add(Patrol(kind, y + 150, l + margin, r - margin, speed * 0.9, rng.range(0, 6.28)));
    }
  }

  static void _populateCurrent(TrenchTrack t, DescentRng rng, _Planned f) {
    final mid = (f.y0 + f.y1) / 2;
    final c = (t.leftAt(mid) + t.rightAt(mid)) / 2 + rng.range(-30, 30);
    t.currents.add(CurrentRibbon(f.y0, f.y1, c, rng.range(36, 58), rng.range(0.8, 1.4), rng.range(0, 6.28)));
  }

  static void _populateCrystalRun(TrenchTrack t, DescentRng rng, _Planned f) {
    final side = rng.sign();
    for (var y = f.y0 + 40; y < f.y1; y += 62) {
      _addWallCrystal(t, rng, y, side);
    }
  }
}
