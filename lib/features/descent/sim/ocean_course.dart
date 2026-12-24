import 'dart:convert';
import 'dart:io' show ZLibDecoder;
import 'dart:math' as math;
import 'dart:typed_data';

import 'exact_math.dart' as exact;

part 'course_data.g.dart';

class _PieceData {
  const _PieceData({
    required this.name,
    required this.length,
    required this.u0,
    required this.nu,
    required this.nv,
    required this.nw,
    required this.bits,
    required this.rows,
    required this.rings,
    this.path = const [],
  });
  final String name;
  final double length;
  final double u0;
  final int nu;
  final int nv;
  final int nw;
  final String bits;
  final List<int> rows;
  final List<double> rings;
  final List<int> path;
}

/// One designer set piece placed on the course (collision + lane data).
///
/// Coordinates are track-local: `u` lateral from the lane centre, `v` along
/// the piece from its entry, `w` height above the piece floor.
class CoursePiece {
  // The shelf is swept around its own centerline. Its interior is open
  // water. Keep the original piece IDs and distances for progression.
  CoursePiece._shelf(this.index, _PieceData d, this.s0)
    : name = d.name, length = d.length, u0 = -360,
      nu = 60, nv = (d.length / cell).ceil(), nw = 40,
      gates = const [], _bits = Uint8List(0),
      _path = Int32List((d.length ~/ rowStep + 1) * 5),
      _rows = Int16List((d.length ~/ rowStep + 1) * 6) {
    final bend = switch (name) {
      'caldera' => 2.25, 'charybdis' => -0.92,
      'ruins_avenue' => -0.48, _ => 0.76,
    };
    var x = 0.0, z = 0.0;
    for (var i = 0; i < rowCount; i++) {
      final t = i * rowStep / length;
      final a = bend * (t - exact.sin(2*math.pi*t)/(2*math.pi));
      final rise = exact.sin(math.pi*t);
      final wave = rise * rise;
      if (i > 0) {
        x += rowStep * exact.sin(a);
        z += rowStep * exact.cos(a);
      }
      _path!.setAll(5*i, [x.round(), (-95*wave).round(), z.round(),
        (1000*a).round(), (-50*bend*wave).round()]);
      _rows.setAll(6*i, [0, (95+30*wave).round(), -360, 360, 32, 340]);
    }
  }
  CoursePiece._(this.index, _PieceData d, this.s0)
    : name = d.name,
      length = d.length,
      u0 = d.u0,
      nu = d.nu,
      nv = d.nv,
      nw = d.nw,
      _rows = Int16List.fromList(d.rows),
      gates = d.rings,
      _path = d.path.isEmpty ? null : Int32List.fromList(d.path),
      _bits = Uint8List.fromList(
        ZLibDecoder().convert(base64Decode(d.bits)),
      );

  final int index;
  final String name;

  /// Designer boost gates / rings: (u, v, w, radius) per gate, local space.
  /// Fly-through (the structure mesh draws them).
  final List<double> gates;

  /// Course distance where the piece begins.
  final double s0;
  final double length;
  final double u0;
  final int nu;
  final int nv;
  final int nw;
  final Int16List _rows; // per 20 units: lineU, lineW, laneL, laneR, floor, ceil
  final Uint8List _bits;

  // Road structures (helixes...): the designer road every 20 units in the
  // piece's own frame - x, y (up), z, heading (mrad), bank (mrad). The
  // course follows it and the structure is drawn rigidly around it.
  final Int32List? _path;

  /// Drawn rigidly with the course following its own road (vs bent along
  /// the course like the straight pieces).
  bool get rigid => _path != null;

  double _p(double v, int k) {
    final p = _path!;
    final rows = p.length ~/ 5;
    final f = (v / rowStep).clamp(0.0, rows - 1.0);
    final i = math.min(f.floor(), rows - 2);
    final t = f - i;
    return p[i * 5 + k] + (p[i * 5 + 5 + k] - p[i * 5 + k]) * t;
  }

  /// Road centre in the piece frame (entry at the origin heading +Z).
  double pathX(double v) => _p(v, 0);
  double pathY(double v) => _p(v, 1);
  double pathZ(double v) => _p(v, 2);
  double pathHeading(double v) => _p(v, 3) / 1000;
  double pathBank(double v) => _p(v, 4) / 1000;

  static const double cell = _cell;
  static const double rowStep = 20;

  double get s1 => s0 + length;
  int get rowCount => _rows.length ~/ 6;

  /// Solid rock / hull at local (u, v, w)? Outside the lateral grid is solid.
  bool solid(double u, double v, double w) {
    if (v < 0 || v >= nv * cell) return false;
    if (_bits.isEmpty) return u.abs() >= 360 || w < 0 || w >= 420;
    if (w < 0) return true;
    final iw = (w / cell).floor();
    if (iw >= nw) return true;
    final iu = ((u - u0) / cell).floor();
    if (iu < 0 || iu >= nu) return true;
    final iv = (v / cell).floor();
    final idx = (iv * nu + iu) * nw + iw;
    return _bits[idx >> 3] & (0x80 >> (idx & 7)) != 0;
  }

  double _row(double v, int k) {
    final f = (v / rowStep).clamp(0.0, rowCount - 1.0);
    final i = f.floor();
    final j = math.min(i + 1, rowCount - 1);
    final t = f - i;
    return _rows[i * 6 + k] + (_rows[j * 6 + k] - _rows[i * 6 + k]) * t;
  }

  double lineU(double v) => _row(v, 0);
  double lineW(double v) => _row(v, 1);
  double laneL(double v) => _row(v, 2);
  double laneR(double v) => _row(v, 3);
  double floorAt(double v) => _row(v, 4);
  double ceilAt(double v) => _row(v, 5);
}

enum SectionKind { road, piece }

/// Visual/ambient identity of a stretch of the course. The first five make
/// up the classic Sunlit circuit; the rest are the v3 ocean worlds.
enum Biome {
  sunlit,
  chasm,
  kelp,
  mining,
  ruins,
  volcanic,
  spires,
  frost,
  graveyard,
  midnight,
  tanglewood,
  magma,
}

/// The 8 ocean worlds (V3-4). Each races on its own course built from the
/// designer structures, with its own water preset (ocean_water tier).
enum OceanId {
  sunlitShelf,
  volcanicHelix,
  spireColonnade,
  frostShelf,
  leviathanGraveyard,
  midnightVoid,
  toxicTanglewood,
  magmaRift,
}

extension OceanInfo on OceanId {
  String get label => switch (this) {
    OceanId.sunlitShelf => 'SUNLIT VORTEX SHELF',
    OceanId.volcanicHelix => 'VOLCANIC HELIX',
    OceanId.spireColonnade => 'SPIRE COLONNADE',
    OceanId.frostShelf => 'CRYOGENIC FROST-SHELF',
    OceanId.leviathanGraveyard => 'LEVIATHAN GRAVEYARD',
    OceanId.midnightVoid => 'MIDNIGHT VOID',
    OceanId.toxicTanglewood => 'TOXIC TANGLEWOOD',
    OceanId.magmaRift => 'MAGMA-RIFT CORE',
  };

  /// Biome of every section of this ocean (the classic circuit mixes five).
  Biome get biome => switch (this) {
    OceanId.sunlitShelf => Biome.sunlit,
    OceanId.volcanicHelix => Biome.volcanic,
    OceanId.spireColonnade => Biome.spires,
    OceanId.frostShelf => Biome.frost,
    OceanId.leviathanGraveyard => Biome.graveyard,
    OceanId.midnightVoid => Biome.midnight,
    OceanId.toxicTanglewood => Biome.tanglewood,
    OceanId.magmaRift => Biome.magma,
  };

  /// Designer structures in race order. Road structures (helixes) are drawn
  /// rigidly and the course rides their own road; the straight v3 pieces are
  /// still bent along the course until their oceans are rebuilt.
  List<String> get structures => switch (this) {
    OceanId.sunlitShelf => const ['canyon_road', 'ruins_avenue', 'caldera', 'charybdis'],
    OceanId.volcanicHelix => const ['magma_helix', 'geo_escalator', 'hydro_helix', 'tectonic_road'],
    // Spires: four unique slaloms and drops. Frost: three unique ice and
    // chasm runs + the Subduction Gorge shared with Spires.
    OceanId.spireColonnade => const ['spire_road', 'needle_road', 'gorge_road', 'cascade_road'],
    OceanId.frostShelf => const ['glacial_road', 'chasm_road', 'frost_road', 'gorge_road'],
    OceanId.leviathanGraveyard => const ['fossil_ribs', 'leviathan_vault'],
    OceanId.midnightVoid => const ['void_loop', 'void_slalom'],
    OceanId.toxicTanglewood => const ['bramble_maze', 'tanglewood'],
    OceanId.magmaRift => const ['magma_rift'],
  };

  /// How deep the seabed falls over a lap (world units).
  double get depth => switch (this) {
    OceanId.sunlitShelf => 600,
    OceanId.volcanicHelix => 700,
    OceanId.spireColonnade => 500,
    OceanId.frostShelf => 800,
    OceanId.leviathanGraveyard => 1000,
    OceanId.midnightVoid => 1400,
    OceanId.toxicTanglewood => 1100,
    OceanId.magmaRift => 1500,
  };
}

class CourseSection {
  CourseSection(this.kind, this.s0, this.s1, this.biome, {this.piece});
  final SectionKind kind;
  final double s0;
  final double s1;
  final Biome biome;
  final CoursePiece? piece;
  double get length => s1 - s0;
}

/// The unified ocean circuit: designer set pieces joined by long water roads,
/// laid on a closed loop (lap-ready). Built once; pure data, deterministic.
class OceanCourse {
  /// A v3 ocean world: launch straight + warm-up, then each structure
  /// followed by an open-water road. Short laps are raced 2-3 times so a race
  /// stays ~40 km of course like the classic circuit.
  OceanCourse._ocean(this.id) : laps = _lapsFor(id) {
    final b = id.biome;
    var s = 0.0;
    void road(double len) {
      sections.add(CourseSection(SectionKind.road, s, s + len, b));
      s += len;
    }

    road(startRoad + warmup);
    final names = id.structures;
    for (final name in names) {
      final i = _pieceData.indexWhere((d) => d.name == name);
      assert(i >= 0, 'unknown structure $name');
      final p = id == OceanId.sunlitShelf
          ? CoursePiece._shelf(i, _pieceData[i], s)
          : CoursePiece._(i, _pieceData[i], s);
      pieces.add(p);
      sections.add(CourseSection(SectionKind.piece, s, s + p.length, b, piece: p));
      s += p.length;
      road(_oceanRoad);
    }
    length = s;
    // Seabed falls structure by structure, the last road climbs home.
    final keys = <double>[0];
    for (var k = 0; k < names.length; k++) {
      final d = -id.depth * (k + 1) / names.length;
      keys
        ..add(d)
        ..add(d);
    }
    _buildElevation(keys);
  }

  /// Open water after each v3 structure.
  static const double _oceanRoad = 4200;

  static int _lapsFor(OceanId id) {
    var len = startRoad + warmup;
    for (final n in id.structures) {
      len += _pieceData.firstWhere((d) => d.name == n).length + _oceanRoad;
    }
    return (40000 / len).round().clamp(1, 4);
  }

  /// Ocean 1 (Sunlit Vortex Shelf), the default course.
  static OceanCourse get instance => of(OceanId.sunlitShelf);

  static final Map<OceanId, OceanCourse> _cache = {};

  /// The course of [id] (built once).
  static OceanCourse of(OceanId id) => _cache[id] ??= OceanCourse._ocean(id);

  final OceanId id;

  /// Laps raced on this course (v3 oceans have short laps).
  final int laps;

  /// Length of the launch straight before the start/finish gate.
  static const double startRoad = 700;

  /// Open water between the gate and the first set piece.
  static const double warmup = 2600;

  /// Start/finish gate (on the open launch straight).
  double get gateS => startRoad + 150;

  final List<CoursePiece> pieces = [];
  final List<CourseSection> sections = [];
  late final double length;

  // Elevation of the floor (world height) every 40 units.
  static const double _eStep = 40;
  late final Float64List _elev;

  void _buildElevation(List<double> key) {
    // Floor depth at each section start: shallows → abyss → climb home.
    // A road structure climbs with its own road; the road after it starts
    // where that road ends.
    final start = List<double>.filled(sections.length + 1, 0);
    for (var k = 0; k < sections.length; k++) {
      final prev = k > 0 ? sections[k - 1] : null;
      start[k] = prev?.piece?.rigid ?? false ? start[k - 1] + prev!.piece!.pathY(prev.length) : key[k];
    }
    start[sections.length] = key[0];
    final n = (length / _eStep).ceil() + 2;
    _elev = Float64List(n);
    for (var i = 0; i < n; i++) {
      final s = math.min(i * _eStep, length);
      var k = 0;
      while (k < sections.length - 1 && s >= sections[k].s1) {
        k++;
      }
      final sec = sections[k];
      final a = start[k];
      final p = sec.piece;
      if (p != null) {
        _elev[i] = p.rigid ? a + p.pathY(s - sec.s0) : a; // straight pieces sit level
      } else {
        // Cubic Hermite: leave / meet a road structure at its own slope (a
        // flat-ended ramp put a crest or dip right at the structure mouth).
        final b = start[k + 1];
        final t = ((s - sec.s0) / sec.length).clamp(0.0, 1.0);
        final prev = k > 0 ? sections[k - 1].piece : null;
        final next = sections[(k + 1) % sections.length].piece;
        final m0 = prev != null && prev.rigid ? _endSlope(prev, prev.length) : 0.0;
        final m1 = next != null && next.rigid ? _endSlope(next, 0) : 0.0;
        final t2 = t * t, t3 = t2 * t;
        _elev[i] = a * (2 * t3 - 3 * t2 + 1) +
            sec.length * m0 * (t3 - 2 * t2 + t) +
            b * (-2 * t3 + 3 * t2) +
            sec.length * m1 * (t3 - t2);
      }
    }
  }

  /// Road slope of a road structure at [v] (dY/ds), capped.
  static double _endSlope(CoursePiece p, double v) {
    final v0 = (v - 30).clamp(0.0, p.length), v1 = (v + 30).clamp(0.0, p.length);
    return ((p.pathY(v1) - p.pathY(v0)) / math.max(1.0, v1 - v0)).clamp(-0.3, 0.3);
  }

  double wrap(double s) {
    final m = s % length;
    return m < 0 ? m + length : m;
  }

  /// World floor height at course distance [s].
  double elevation(double s) {
    final f = wrap(s) / _eStep;
    final i = f.floor();
    final t = f - i;
    return _elev[i] + (_elev[i + 1] - _elev[i]) * t;
  }

  CourseSection sectionAt(double s) {
    final w = wrap(s);
    for (final sec in sections) {
      if (w < sec.s1) return sec;
    }
    return sections.last;
  }

  /// The set piece covering [s] (or null on a road).
  CoursePiece? pieceAt(double s) {
    final w = wrap(s);
    for (final p in pieces) {
      if (w >= p.s0 && w < p.s1) return p;
    }
    return null;
  }

  /// 0 → 1 blend into the biome of the next section near section ends.
  (Biome, Biome, double) biomeAt(double s) {
    final w = wrap(s);
    for (var k = 0; k < sections.length; k++) {
      final sec = sections[k];
      if (w < sec.s1) {
        final next = sections[(k + 1) % sections.length];
        final t = ((w - (sec.s1 - 900)) / 900).clamp(0.0, 1.0);
        return (sec.biome, next.biome, t);
      }
    }
    return (Biome.sunlit, Biome.sunlit, 0);
  }

  static String biomeName(Biome b) => switch (b) {
    Biome.sunlit => 'SUNLIT SHALLOWS',
    Biome.chasm => 'THE SEA CHASM',
    Biome.kelp => 'MOSS STACKS',
    Biome.mining => 'MINING FIELD',
    Biome.ruins => 'SUNKEN CITY',
    Biome.volcanic => 'VOLCANIC HELIX',
    Biome.spires => 'SPIRE COLONNADE',
    Biome.frost => 'FROST-SHELF',
    Biome.graveyard => 'LEVIATHAN GRAVEYARD',
    Biome.midnight => 'MIDNIGHT VOID',
    Biome.tanglewood => 'TOXIC TANGLEWOOD',
    Biome.magma => 'MAGMA RIFT',
  };
}
