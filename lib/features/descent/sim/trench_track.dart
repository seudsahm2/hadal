import 'dart:math' as math;
import 'dart:typed_data';

import 'package:hadal/features/descent/sim/descent_rng.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/ocean_course.dart';

class Pillar {
  Pillar(this.x, this.y, this.r, this.shapeSeed);
  final double x;
  final double y;
  final double r;
  final int shapeSeed;
  int nearMissMask = 0;
}

class Crystal {
  Crystal(this.x, this.y, this.dir, this.size, this.shapeSeed, [this.h = 18]);
  final double x;
  final double y;

  /// Altitude of the crystal tip.
  final double h;

  /// `+1` grows toward +x (from a left wall), `-1` toward −x, `0` floor cluster.
  final double dir;
  final double size;
  final int shapeSeed;
  int grazedMask = 0;

  double get tipX => x + dir * size * 0.6;
}

class CacheSpot {
  CacheSpot(this.x, this.y, [this.h = DescentTuning.cruiseAltitude]);
  final double x;
  final double y;
  final double h;
  double cooldown = 0;
}

class JellySpawn {
  JellySpawn(this.x, this.y, this.amp, this.freq, this.phase, [this.h = 90]);
  final double x;
  final double y;
  final double h;
  final double amp;
  final double freq;
  final double phase;

  double xAt(double t) => x + amp * math.sin(t * freq + phase);
  double yAt(double t) => y + 10 * math.sin(t * freq * 1.7 + phase);
  double hAt(double t) => h + 22 * math.sin(t * freq * 0.9 + phase * 1.3);
}

class Vent {
  Vent(this.y, this.side, this.phase);
  final double y;

  /// `-1` = mounted on the left bank (jets toward +x), `+1` = right bank.
  final int side;
  final double phase;

  /// Jets blast along the floor up to this altitude.
  static const double reachH = 95;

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
  Patrol(
    this.kind,
    this.y,
    this.xMin,
    this.xMax,
    this.speed,
    this.phase, [
    this.h = 60,
  ]);
  final PatrolKind kind;
  final double y;
  final double h;
  final double xMin;
  final double xMax;
  final double speed;
  final double phase;
  int grazeMask = 0;

  double xAt(double t) =>
      xMin + (xMax - xMin) * (0.5 + 0.5 * math.sin(t * speed + phase));
  double yAt(double t) =>
      y +
      (kind == PatrolKind.stingray ? 30.0 : 8.0) *
          math.sin(t * speed * 1.7 + phase);
  double hAt(double t) =>
      h + (kind == PatrolKind.stingray ? 26.0 : 10.0) * math.sin(t * speed * 1.3 + phase);

  /// +1 while swimming toward +x.
  double dirAt(double t) => math.cos(t * speed + phase) >= 0 ? 1 : -1;

  /// Body modelled as a horizontal capsule.
  double get halfLength => kind == PatrolKind.eel ? 42 : 30;
  double get radius => kind == PatrolKind.eel ? 11 : 24;
}

/// Reactive bank flora: bursts into a vision-blocking spore cloud when hit.
class Urchin {
  Urchin(this.x, this.y, this.side, [this.h = 24]);
  final double x;
  final double y;
  final double h;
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

  /// The ribbon drifts up and down too: ride it in 3D.
  double hAt(double y) =>
      70 +
      34 *
          math.sin(
            (y - y0) / (y1 - y0) * math.pi * 2 * waves * 0.7 + phase * 1.7,
          );
}

/// Bioluminescent kelp reef rooted on a bank.
class Reef {
  Reef(this.x, this.y, this.side, this.scale, this.phase);
  final double x;
  final double y;
  final int side;
  final double scale;
  final double phase;

  /// How far the fronds reach into the lane, and their half-depth.
  double get reach => 62 * scale;
  double get halfHeight => 38 * scale;

  /// Fronds rise this high off the floor.
  double get height => 150 * scale;
}

/// Natural rock arch standing on the seabed: fly under it for a burst of
/// boost (a current funnels through it). Its legs and crown are solid.
/// A designer structure's fly-through boost gate (V3-4): drawn by the
/// structure mesh, no collision; threading it boosts like a rock arch.
class GateRing {
  GateRing(this.x, this.y, this.h, this.radius);
  final double x, y, h, radius;
  int passedMask = 0;
  bool inside(double px, double ph) {
    final dx = px - x, dh = ph - h;
    return dx * dx + dh * dh < radius * radius;
  }
}

class BoostRing {
  BoostRing(this.x, this.y, this.h, [this.radius = 72]);
  final double x;
  final double y;

  /// Height of the arch's spring line; the inner crown is at [h] + [radius].
  final double h;

  /// Half-width of the opening.
  final double radius;
  static const double thick = 34;
  static const double depth = 26;
  int passedMask = 0;

  double get apex => h + radius;

  /// Inside the rock of the arch (legs or crown) at lateral [px], height [ph]?
  bool rockAt(double px, double ph) {
    final d = (px - x).abs();
    if (ph < 0) return false;
    if (ph <= h) return d >= radius && d <= radius + thick;
    final dh = ph - h;
    final r = math.sqrt(d * d + dh * dh);
    return r >= radius && r <= radius + thick;
  }

  /// Under the arch (in the opening)?
  bool inside(double px, double ph) {
    final d = (px - x).abs();
    if (ph <= h) return d < radius - 6;
    final dh = ph - h;
    return d * d + dh * dh < (radius - 6) * (radius - 6);
  }
}

/// Coral slit gate: two tall plates with a vertical slot only a jet on its
/// knife-edge can thread. A supply cache waits inside the slot.
class KnifeGate {
  KnifeGate(
    this.x,
    this.y, {
    this.gapHalf = 36,
    this.plateHalf = 110,
    this.h0 = 22,
    this.h1 = 230,
  });
  final double x;
  final double y;
  final double gapHalf;
  final double plateHalf;
  final double h0;
  final double h1;
  static const double thick = 30;
  int threadedMask = 0;

  /// Is (px, ph) inside a plate at the gate's depth?
  bool plateAt(double px, double ph) {
    if (ph < 0 || ph > h1 + 30) return false;
    final d = (px - x).abs();
    if (d > gapHalf + plateHalf) return false;
    if (d < gapHalf && ph > h0 && ph < h1) return false;
    return true;
  }
}

/// The ocean circuit for one race: lane bounds per row, altitude limits,
/// racing line and every placed feature. Identical for every client given the
/// same seed. Coordinates: `x` lateral (absolute, centre = [center]), `y`
/// course distance (wrapped per lap), `h` altitude above the course floor.
class TrenchTrack {
  TrenchTrack._(this.seed, this.course, int rows, this.laps)
    : left = Float64List(rows),
      right = Float64List(rows),
      floor = Float64List(rows),
      ceil = Float64List(rows),
      lineX = Float64List(rows),
      lineH = Float64List(rows);

  static const double rowStep = 20.0;
  static const double center = DescentTuning.trackWidth * 0.5;
  static const double roadHalf = 280.0;

  final int seed;
  final OceanCourse course;
  final int laps;
  final Float64List left;
  final Float64List right;
  final Float64List floor;
  final Float64List ceil;
  final Float64List lineX;
  final Float64List lineH;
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
  final List<BoostRing> rings = [];
  final List<GateRing> gateRings = [];
  final List<KnifeGate> gates = [];

  double get lapLength => course.length;
  double get startY => DescentTuning.startY;
  double get finishY => DescentTuning.startY + lapLength * laps;

  /// Length of the course data (one lap).
  double get totalLength => lapLength;

  /// Course distance of an unwrapped race position.
  double local(double y) => course.wrap(y);

  /// Signed shortest distance from `a` to `b` around the loop.
  double gap(double a, double b) {
    var d = course.wrap(b) - course.wrap(a);
    final half = lapLength / 2;
    if (d > half) d -= lapLength;
    if (d < -half) d += lapLength;
    return d;
  }

  // ---------------------------------------------------------------- lookups

  double _sample(Float64List arr, double y) {
    final f = course.wrap(y) / rowStep;
    final i = math.min(f.floor(), arr.length - 1);
    final j = i + 1 >= arr.length ? 0 : i + 1;
    final t = f - i;
    return arr[i] + (arr[j] - arr[i]) * t;
  }

  double leftAt(double y) => _sample(left, y);
  double rightAt(double y) => _sample(right, y);
  double floorAt(double y) => _sample(floor, y);
  double ceilAt(double y) => _sample(ceil, y);
  double lineXAt(double y) => _sample(lineX, y);
  double lineHAt(double y) => _sample(lineH, y);
  double islandHalfAt(double y) => 0;
  double islandCxAt(double y) => center;

  /// Solid set-piece geometry at (x, y, h)?
  bool solidAt(double x, double y, double h) {
    final p = course.pieceAt(y);
    if (p == null) return false;
    return p.solid(x - center, course.wrap(y) - p.s0, h);
  }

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
  int firstCrystalFrom(double y) => lowerBound(crystals, local(y), (c) => c.y);

  void resetRuntimeState() {
    for (final c in crystals) {
      c.grazedMask = 0;
    }
    for (final c in caches) {
      c.cooldown = 0;
    }
    for (final p in patrols) {
      p.grazeMask = 0;
    }
    for (final r in rings) {
      r.passedMask = 0;
    }
    for (final r in gateRings) {
      r.passedMask = 0;
    }
    for (final g in gates) {
      g.threadedMask = 0;
    }
  }

  // ------------------------------------------------------------- generation

  static double _smooth(double e0, double e1, double x) {
    final t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  static TrenchTrack generate(int seed, {int laps = 1, OceanCourse? course}) {
    course ??= OceanCourse.instance;
    final rng = DescentRng(seed);
    final rows = (course.length / rowStep).ceil() + 1;
    final t = TrenchTrack._(seed, course, rows, laps);
    final p1 = rng.range(0, 6.28);
    final p2 = rng.range(0, 6.28);

    // 1. Lane bounds, altitude limits and racing line per row.
    for (var i = 0; i < rows; i++) {
      final y = math.min(i * rowStep, course.length - 0.01);
      final sec = course.sectionAt(y);
      final pc = sec.piece;
      if (pc != null) {
        final v = y - pc.s0;
        t.left[i] = center + pc.laneL(v);
        t.right[i] = center + pc.laneR(v);
        t.floor[i] = math.max(DescentTuning.minAltitude, pc.floorAt(v));
        t.ceil[i] = math.min(340.0, pc.ceilAt(v));
        t.lineX[i] = center + pc.lineU(v);
        t.lineH[i] = pc.lineW(v).clamp(40.0, 260.0);
      } else {
        final half =
            roadHalf + 40 * math.sin(y / 1300 + p1) + 18 * math.sin(y / 430 + p2);
        var l = center - half, r = center + half;
        var lx = center, lh = DescentTuning.cruiseAltitude;
        // Funnel smoothly into / out of the neighbouring set pieces.
        final ent = course.pieceAt(sec.s1 + 1);
        final ext = course.pieceAt(sec.s0 - 1);
        if (ent != null) {
          final k = _smooth(sec.s1 - 700, sec.s1, y);
          l += (center + ent.laneL(0) + 30 - l) * k;
          r += (center + ent.laneR(0) - 30 - r) * k;
          lx += (center + ent.lineU(0) - lx) * k;
          lh += (ent.lineW(0) - lh) * k;
        }
        if (ext != null) {
          final k = 1 - _smooth(sec.s0, sec.s0 + 700, y);
          l += (center + ext.laneL(ext.length) + 30 - l) * k;
          r += (center + ext.laneR(ext.length) - 30 - r) * k;
          lx += (center + ext.lineU(ext.length) - lx) * k;
          lh += (ext.lineW(ext.length) - lh) * k;
        }
        t.left[i] = l;
        t.right[i] = r;
        t.floor[i] = DescentTuning.minAltitude;
        t.ceil[i] = DescentTuning.roadCeiling;
        t.lineX[i] = lx;
        t.lineH[i] = lh;
      }
    }

    // 2. Hazards, rewards and skill features.
    for (final sec in course.sections) {
      if (sec.kind == SectionKind.road) {
        _populateRoad(t, rng, sec);
      } else {
        _populatePiece(t, rng, sec.piece!);
      }
    }

    t.crystals.sort((a, b) => a.y.compareTo(b.y));
    t.caches.sort((a, b) => a.y.compareTo(b.y));
    t.jellies.sort((a, b) => a.y.compareTo(b.y));
    t.vents.sort((a, b) => a.y.compareTo(b.y));
    t.urchins.sort((a, b) => a.y.compareTo(b.y));
    t.reefs.sort((a, b) => a.y.compareTo(b.y));
    t.rings.sort((a, b) => a.y.compareTo(b.y));
    // v3 structures' boost gates (the classic pieces' ring data stays unused).
    for (final pc in course.pieces) {
      if (const {'canyon_arch', 'sea_chasm', 'mossy_pillars', 'mining_rig', 'atlantean_ruins'}.contains(pc.name)) continue;
      for (var k = 0; k + 3 < pc.gates.length; k += 4) {
        t.gateRings.add(GateRing(center + pc.gates[k], pc.s0 + pc.gates[k + 1], pc.gates[k + 2], math.max(40.0, pc.gates[k + 3])));
      }
    }
    t.gateRings.sort((a, b) => a.y.compareTo(b.y));
    t.gates.sort((a, b) => a.y.compareTo(b.y));
    t.patrols.sort((a, b) => a.y.compareTo(b.y));
    return t;
  }

  static void _populatePiece(TrenchTrack t, DescentRng rng, CoursePiece p) {
    // Rewards sit right on the hard line: through the arch, between stacks.
    for (var v = 380.0; v < p.length - 300; v += rng.range(520, 700)) {
      final y = p.s0 + v;
      final x = t.lineXAt(y);
      final h = t.lineHAt(y);
      t.caches.add(CacheSpot(x, y, h));
    }
  }

  static void _populateRoad(TrenchTrack t, DescentRng rng, CourseSection sec) {
    final isStart = sec.s0 == 0;
    final isLast = sec.s1 >= t.course.length - 1;
    final a = sec.s0 + (isStart ? 1400 : 650);
    final b = sec.s1 - (isLast ? 900 : 750);
    if (b <= a) return;
    final deep = sec.s0 / t.course.length;
    // The first road after the opening set piece is a warm-up: only
    // friendly content (currents, crystal gardens, supply pods, a light jelly
    // drift); the knife-edge slit and arch slaloms start on the next road.
    final gentle = isStart || deep < 0.15;
    var y = a;
    var lastType = -1;
    var placed = 0;
    while (y < b - 300) {
      var type = rng.nextInt(8);
      if (type == lastType) type = (type + 1) % 8;
      if (gentle) {
        type = const [5, 6, 7, 2, 6, 7][rng.nextInt(6)];
        if (type == lastType) type = type == 7 ? 6 : 7;
        y += 200; // and more room between them
      } else {
        // Every road opens with a knife-edge slit: the signature skill test.
        if (lastType < 0) type = 1;
        // ...followed by a pair of rock arches.
        if (lastType == 1 && placed == 1) type = 0;
      }
      placed++;
      lastType = type;
      switch (type) {
        case 0: // a pair of rock arches, offset: weave under both
          final dir = rng.sign();
          for (var k = 0; k < 2; k++) {
            final x = t.lineXAt(y) + dir * (k == 0 ? -1 : 1) * rng.range(40, 90);
            t.rings.add(BoostRing(x, y, rng.range(60, 150), rng.range(68, 84)));
            y += 420;
          }
          y += 160;
        case 1: // knife-edge slit, cache inside, open lanes on both sides
          // Centred so both bypass lanes stay wide.
          final x = (t.leftAt(y) + t.rightAt(y)) / 2 + rng.range(-20, 20);
          t.gates.add(KnifeGate(x, y));
          t.caches.add(CacheSpot(x, y + 4, 116));
          y += 520;
        case 2: // jelly drift at mixed heights
          final n = 4 + rng.nextInt(3);
          for (var k = 0; k < n; k++) {
            final yy = y + k * 130 + rng.range(0, 50);
            final l = t.leftAt(yy), r = t.rightAt(yy);
            final amp = rng.range(20, 50);
            final x = rng.range(l + amp + 40, r - amp - 40);
            t.jellies.add(
              JellySpawn(
                x,
                yy,
                amp,
                rng.range(0.6, 1.3),
                rng.range(0, 6.28),
                rng.range(40, 230),
              ),
            );
          }
          y += n * 130 + 260;
        case 3: // vent pair on the reef banks (fly high to dodge)
          var side = rng.sign();
          for (var k = 0; k < 2; k++) {
            t.vents.add(
              Vent(y + k * 260, side, rng.range(0, DescentTuning.ventPeriod)),
            );
            side = -side;
          }
          y += 640;
        case 4: // eel or stingray patrol
          final kind = deep > 0.3 && rng.chance(0.6)
              ? PatrolKind.eel
              : PatrolKind.stingray;
          final l = t.leftAt(y), r = t.rightAt(y);
          final margin = kind == PatrolKind.eel ? 50.0 : 60.0;
          final speed = kind == PatrolKind.eel
              ? rng.range(0.9, 1.3)
              : rng.range(0.55, 0.85);
          final h = kind == PatrolKind.eel
              ? rng.range(26, 70)
              : rng.range(80, 170);
          t.patrols.add(
            Patrol(kind, y, l + margin, r - margin, speed, rng.range(0, 6.28), h),
          );
          y += 520;
        case 5: // siphonophore current
          final len = rng.range(900, 1300);
          final c = t.lineXAt(y + len / 2) + rng.range(-50, 50);
          t.currents.add(
            CurrentRibbon(
              y,
              y + len,
              c,
              rng.range(40, 70),
              rng.range(0.8, 1.4),
              rng.range(0, 6.28),
            ),
          );
          y += len + 200;
        case 6: // crystal garden on the floor (skim low to graze)
          final side = rng.sign();
          for (var k = 0; k < 6; k++) {
            final yy = y + k * 90;
            final x = t.lineXAt(yy) + side * rng.range(40, 140);
            t.crystals.add(
              Crystal(x, yy, 0, rng.range(16, 24), rng.nextU32(), 10),
            );
          }
          y += 640;
        default: // supply cache row: high / low choice
          final l = t.leftAt(y), r = t.rightAt(y);
          for (var k = 1; k <= 3; k++) {
            t.caches.add(
              CacheSpot(l + (r - l) * k / 4.0, y, k == 2 ? 170 : 55),
            );
          }
          y += 520;
      }
      y += rng.range(160, 320);
    }

    // Reef banks: kelp, urchins, wall crystals along both edges.
    for (var yy = a; yy < b; yy += rng.range(170, 300)) {
      final side = rng.sign();
      final x = side < 0 ? t.leftAt(yy) : t.rightAt(yy);
      final roll = rng.next();
      if (roll < 0.45) {
        t.reefs.add(
          Reef(x, yy, side, rng.range(0.7, 1.15), rng.range(0, 6.28)),
        );
      } else if (roll < 0.62) {
        if (!t.vents.any((v) => (v.y - yy).abs() < 120)) {
          t.urchins.add(Urchin(x, yy, side, rng.range(18, 40)));
        }
      } else if (roll < 0.85) {
        t.crystals.add(
          Crystal(
            x - side * 2,
            yy,
            -side.toDouble(),
            rng.range(14, 22),
            rng.nextU32(),
            rng.range(14, 60),
          ),
        );
      }
    }
  }
}
