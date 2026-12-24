import 'dart:math' as math;
import 'dart:typed_data';

import 'package:hadal/features/descent/sim/exact_math.dart' as exact;
import 'package:hadal/features/descent/sim/race_entities.dart' show PowerUp;

import 'package:hadal/features/descent/sim/descent_rng.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/ocean_course.dart';

enum PassageKind { arch, arcade, stack, wreck, lift, crane, iris, jaws }

/// The mesh, collision, bot targets and pickup placement use the same opening.
/// Coordinates are absolute across the track, local along a lap.
class ShelfPassage {
  const ShelfPassage(this.kind, this.y, this.x, this.half, this.top, this.index);
  final PassageKind kind;
  final double y, x, half, top;
  final int index;
  bool get split => kind == PassageKind.stack;
  double get depth => switch (kind) {
    PassageKind.arch => 84,
    PassageKind.arcade => 51,
    PassageKind.stack => 98,
    PassageKind.wreck => 81,
    PassageKind.lift => 74,
    PassageKind.crane => 64,
    PassageKind.iris => 69,
    PassageKind.jaws => 77,
  };

  // A cut through the arch has a flattened crown and steeper haunches.
  double roof(double at) {
    final u = ((at - x) / half).abs().clamp(0.0,1.0);
    return switch(kind){
      PassageKind.arch => top - 62*u*u*u,
      PassageKind.crane => top,
      PassageKind.wreck => top + .26*(at-x),
      PassageKind.iris => 153 + 118*math.sqrt(1-u*u),
      PassageKind.jaws => top - u*u*57,
      _ => double.infinity,
    };
  }

  double sill(double at){
    final u = ((at-x)/half).abs().clamp(0.0,1.0);
    return switch(kind){
      PassageKind.iris => 153 - 118*math.sqrt(1-u*u),
      PassageKind.lift => 116,
      PassageKind.jaws => 49+u*u*30,
      _ => 0,
    };
  }

  String get cue=>switch(kind){
    PassageKind.lift=>'CLIMB   /   POWER CONDUIT',
    PassageKind.crane=>'DIVE   /   CARGO LIFT',
    PassageKind.iris=>'CENTER   /   INTAKE',
    PassageKind.jaws=>'THREAD   /   FOSSIL JAWS',
    PassageKind.wreck=>'BREACH   /   SUNKEN HULL',
    _=>'',
  };

  double fitX(double at,double margin) {
    if(split) {
      if((at-x).abs() >= half+margin) return at;
      return x+(at<x ? -1 : 1)*(half+margin);
    }
    return at.clamp(x-half+margin,x+half-margin);
  }

  bool solid(double at, double h) => fitX(at,0)!=at || h>roof(at) || h<sill(at);
}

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
  CacheSpot(this.x, this.y, [this.h = DescentTuning.cruiseAltitude, this.power]);
  final PowerUp? power;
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

  double xAt(double t) => x + amp * exact.sin(t * freq + phase);
  double yAt(double t) => y + 10 * exact.sin(t * freq * 1.7 + phase);
  double hAt(double t) => h + 22 * exact.sin(t * freq * 0.9 + phase * 1.3);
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
      xMin + (xMax - xMin) * (0.5 + 0.5 * exact.sin(t * speed + phase));
  double yAt(double t) =>
      y +
      (kind == PatrolKind.stingray ? 30.0 : 8.0) *
          exact.sin(t * speed * 1.7 + phase);
  double hAt(double t) =>
      h + (kind == PatrolKind.stingray ? 26.0 : 10.0) * exact.sin(t * speed * 1.3 + phase);

  /// +1 while swimming toward +x.
  double dirAt(double t) => exact.cos(t * speed + phase) >= 0 ? 1 : -1;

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
      cx + amp * exact.sin((y - y0) / (y1 - y0) * math.pi * 2 * waves + phase);

  /// The ribbon drifts up and down too: ride it in 3D.
  double hAt(double y) =>
      70 +
      34 *
          exact.sin(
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

  int lapAt(double y) => (1 + ((y - startY) / lapLength).floor()).clamp(1, laps);

  /// Which crossing this physical gantry represents, in race coordinates.
  String gateLabel(double gateY) {
    final crossing = ((gateY-startY)/lapLength).round();
    if (crossing <= 0) return 'START';
    if (crossing >= laps) return 'FINISH';
    if (crossing == laps - 1) return 'FINAL LAP';
    return 'LAP ${crossing+1} / $laps';
  }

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
  double fairwayXAt(double y) => _sample(lineX, y);
  double lineXAt(double y) {
    final base=fairwayXAt(y);
    final p=passageAt(y,540);
    if(p==null) return base;
    final d=(local(y)-p.y).abs();
    // Use a single flank throughout the approach to a split.
    final target=p.split ? p.x-p.half-61 : p.fitX(base,65);
    final t=1-_smooth(p.depth+12, p.depth+540,d);
    return base+(target-base)*t;
  }
  double lineHAt(double y) {
    final base=_sample(lineH,y);
    final p=passageAt(y,530);
    if(p==null) return base;
    final target=switch(p.kind){
      PassageKind.lift=>184.0,PassageKind.crane=>80.0,
      PassageKind.iris=>153.0,PassageKind.jaws=>126.0,
      _=>base,
    };
    return base+(target-base)*(1-_smooth(p.depth+10,p.depth+520,(local(y)-p.y).abs()));
  }
  final passages = <ShelfPassage>[];

  ShelfPassage? passageAt(double y, [double extra = 0]) {
    if (passages.isEmpty) return null;
    final s=local(y);
    for (final p in passages) {
      if (p.y - p.depth > s+extra) break;
      if ((p.y-s).abs() <= p.depth+extra) return p;
    }
    return null;
  }

  void _buildPassages() {
    const a=PassageKind.arch,b=PassageKind.arcade,c=PassageKind.stack;
    // Station, lateral offset from fairway, aperture half-width (or stack
    // radius), crown height. Keep a run-out before each dragon.
    for(final (kind,y,dx,w,top) in const <(PassageKind,double,double,double,double)>[
      (a,2700,-110,144,251),(a,4100,43,122,229),(a,5340,-106,124,236),
      (a,6800,42,121,214),(a,8260,138,120,248),
      (b,10600,-108,117,0),(PassageKind.wreck,11840,134,124,254),(b,13100,-42,114,0),
      (PassageKind.lift,14660,110,136,0),(PassageKind.crane,16100,-135,141,166),
      (c,28200,20,66,0),(PassageKind.iris,29600,130,144,271),(c,31000,0,53,0),
      (PassageKind.jaws,32500,-122,137,231),(a,34480,37,114,220),(a,37100,-66,125,232),
    ]) {
      final mid=(leftAt(y)+rightAt(y))*.5;
      passages.add(ShelfPassage(kind,y,mid+dx,w,top,passages.length));
    }
  }

  double islandHalfAt(double y) => 0;
  double islandCxAt(double y) => center;

  /// Solid set-piece geometry at (x, y, h)?
  bool solidAt(double x, double y, double h) {
    if (course.id==OceanId.sunlitShelf) {
      if (passageAt(y)?.solid(x,h) ?? false) return true;
      return x<leftAt(y)||x>rightAt(y)||h>ceilAt(y)||h<floorAt(y)-12||h<finTop(x,y);
    }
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

  // Along-track station, horizontal offset, half-width, floor, ceiling.
  // Cubic approaches are long enough for a base hull to change lanes
  // before a pinch. Every row also drives the actual mesh in the renderer.
  static const _shelf = <(double,double,double,double,double)>[
    (0,0,360,32,340),(2000,0,360,32,340),
    (4100,138,195,35,325),(5550,-60,296,32,340),
    (6800,-143,180,34,234),(8100,-40,268,42,273),(9400,0,360,32,340),
    (10700,83,241,40,340),(11800,0,290,32,340),
    (13100,-146,180,39,258),(14500,38,305,32,340),
    (15100,98,222,48,340),(16200,0,360,32,340),
    (18100,136,197,63,256),(19900,0,360,32,340),
    (22100,-124,192,52,340),(23200,0,357,32,340),
    (24400,0,360,32,340),(25800,-28,310,32,340),
    (26800,132,185,91,334),(29000,0,360,32,340),
    (31400,-118,222,42,330),(32700,0,336,32,340),
    (34500,151,173,42,258),(35800,-52,278,32,332),
    (36700,-133,186,66,275),(38700,0,360,32,340),
  ];
  static const forkY=23800.0;

  // A low karst fin: pass on either flank or climb over the crest.
  double finTop(double x,double y) {
    final d=(local(y)-forkY).abs();
    if(d>=460)return 0;
    final u=(x-center).abs()/97;
    if(u>=1)return 0;
    return 206*(1-u*u)*(1-(d/460)*(d/460));
  }

  void _shapeShelf(int i,double s){
    var j=1;
    while(j<_shelf.length-1 && s>_shelf[j].$1){j++;}
    final a=_shelf[j-1],b=_shelf[j];
    final t=_smooth(a.$1,b.$1,s);
    double blend(double l,double r)=>l+(r-l)*t;
    final x=center+blend(a.$2,b.$2),w=blend(a.$3,b.$3);
    left[i]=x-w;
    right[i]=x+w;
    floor[i]=blend(a.$4,b.$4);
    ceil[i]=blend(a.$5,b.$5);
    final split=1-_smooth(180,1510,(s-forkY).abs());
    lineX[i]=x-158*split;
    lineH[i]=floor[i]+69+13*exact.sin(s*.0021);
  }

  static TrenchTrack generate(int seed, {int laps = 1, OceanCourse? course}) {
    course ??= OceanCourse.instance;
    if (laps < 1) {
      throw ArgumentError.value(laps, 'laps');
    }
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
      if (course.id == OceanId.sunlitShelf) {
        t._shapeShelf(i,y);
        continue;
      }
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
            roadHalf + 40 * exact.sin(y / 1300 + p1) + 18 * exact.sin(y / 430 + p2);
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

    if (course.id == OceanId.sunlitShelf) t._buildPassages();

    // 2. Hazards, rewards and skill features.
    for (final sec in course.sections) {
      if (sec.kind == SectionKind.road) {
        _populateRoad(t, rng, sec);
      } else {
        _populatePiece(t, rng, sec.piece!);
      }
    }

    if (course.id == OceanId.sunlitShelf) {
      // These are scoring planes. Solid contact is resolved by the cross section.
      t.rings.clear();
      t.gates.clear();
      for (final y in const <double>[4100,6800,13100,15100,22100,26800,34500,36700]) {
        final dir = t.lineXAt(y)>center ? 1 : -1;
        final p=t.passageAt(y,120);
        final x=p==null?t.lineXAt(y)+dir*72:p.x+dir*27;
        t.rings.add(BoostRing(x,y,t.lineHAt(y),p==null?73:51));
      }
      for (final y in const <double>[10700,18100,31400]) {
        t.gates.add(KnifeGate(t.passageAt(y,160)?.x ?? t.lineXAt(y),y,gapHalf:130,plateHalf:0,h0:0,h1:420));
      }
    }
    t.crystals.sort((a, b) => a.y.compareTo(b.y));
    t.caches.sort((a, b) => a.y.compareTo(b.y));
    if (course.id == OceanId.sunlitShelf) {
      // One shared draft per course. Race order and cooldowns cannot change
      // a visible offer. Keep simultaneous alternatives distinct at deck seams.
      final draft = DescentRng(seed ^ 0x5a17);
      final deck = <PowerUp>[];
      for (var i = 0; i < t.caches.length; i++) {
        final c = t.caches[i];
        final dx=c.x.clamp(t.leftAt(c.y)+46,t.rightAt(c.y)-46);
        final opening=t.passageAt(c.y,245);
        final safeX=opening?.fitX(dx,50) ?? (t.finTop(dx,c.y)>0 ? center+151.0 : dx);
        final safeH=c.h.clamp(math.max(t.floorAt(c.y),opening?.sill(safeX)??0.0)+28,
            math.min(t.ceilAt(c.y),opening?.roof(safeX)??double.infinity)-34);
        if (deck.isEmpty) deck.addAll(PowerUp.values);
        final choices = deck.where((power) {
          for (var j = i - 1; j >= 0 && c.y - t.caches[j].y < 100; j--) {
            if (power == t.caches[j].power) return false;
          }
          return true;
        }).toList();
        final pool = choices.isEmpty ? deck : choices;
        final power = pool[draft.nextInt(pool.length)];
        deck.remove(power);
        t.caches[i] = CacheSpot(safeX, c.y, safeH, power);
      }
    }
    if(t.passages.isNotEmpty) {
      for(var i=0;i<t.crystals.length;i++){
        final c=t.crystals[i];
        final pass=t.passageAt(c.y,240);
        if(pass==null) continue;
        final tip=pass.fitX(c.tipX,46);
        t.crystals[i]=Crystal(tip-c.dir*c.size*.6,c.y,c.dir,c.size,c.shapeSeed,
          math.max(c.h,math.max(t.floorAt(c.y),pass.sill(tip))+24));
      }
    }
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
      if (t.course.id == OceanId.sunlitShelf) {
        final fork=(y-forkY).abs()<620;
        final flank = fork ? 316.0 : ((v~/500).isEven ? -1 : 1) * math.min(155.0, (t.rightAt(y)-t.leftAt(y))*.32);
        t.caches.add(CacheSpot(x + flank, y, h + 12));
        t.caches.add(CacheSpot(x, y + 45, h));
        // Leave one line empty for an unobstructed pass.
      } else {
        t.caches.add(CacheSpot(x, y, h));
      }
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
