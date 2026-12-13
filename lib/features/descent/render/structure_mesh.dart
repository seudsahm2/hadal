part of 'descent_game.dart';

/// One material of a road structure (tools/build_road_piece.py).
class _StructMat {
  _StructMat(this.flags, this.color, this.alpha, this.scrollU, this.scrollV, this.image);
  final int flags;
  final int color; // 0xRRGGBB (untextured / emissive tint)
  final double alpha;
  final double scrollU, scrollV; // texture scroll (texture widths per second)
  final ui.Image? image;

  /// Translucent designer VFX (lava falls, heat columns): drawn additively.
  bool get additive => flags & 1 != 0;

  /// Self-lit (no fog darkening beyond the far haze).
  bool get emissive => flags & 2 != 0;

  /// The road deck / floor the race rides on (never cut away).
  bool get road => flags & 4 != 0;

  /// Cave shell: one-sided, facing the road (cull faces turned away).
  bool get oneSided => flags & 8 != 0;

  /// Far cave wall: drawn behind everything else of the structure.
  bool get backdrop => flags & 16 != 0;
}

/// A slice of a structure: one material, one stretch of its road.
class _StructChunk {
  _StructChunk(this.mat, this.s, this.cx, this.cy, this.cz, this.radius, this.x, this.y, this.z, this.uv, this.light,
      this.tri);
  final int mat;
  final double s; // road distance (ordering hint)
  final double cx, cy, cz, radius; // bounds in the piece frame
  final Float32List x, y, z; // piece frame (X right, Y up, Z forward)
  final Float32List uv; // texture px
  final Uint8List light; // baked light x200
  final Uint16List tri;
}

/// A designer structure drawn exactly as authored: uniform scale, original
/// textures with their emissive maps, translucent VFX. The course rides its
/// road (see CourseCurve), so the mesh is placed rigidly at the road entry.
class StructureMesh {
  StructureMesh._(this.name, this.mats, this.chunks);
  final String name;
  // ignore: library_private_types_in_public_api
  final List<_StructMat> mats;
  // ignore: library_private_types_in_public_api
  final List<_StructChunk> chunks;

  static final Map<String, StructureMesh> _cache = {};

  static StructureMesh? cached(String name) => _cache[name];

  /// Loads the road structures of [course] (cached across races).
  static Future<void> loadFor(OceanCourse course) async {
    for (final p in course.pieces) {
      if (!p.rigid || _cache.containsKey(p.name)) continue;
      try {
        _cache[p.name] = await _load(p.name);
      } catch (_) {
        // Missing asset: the course still races (the road shows as open water).
      }
    }
  }

  static Future<StructureMesh> _load(String name) async {
    const dir = 'assets/ocean/structures';
    final data = await rootBundle.load('$dir/$name.bin.gz');
    final raw = GZipCodec().decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    final bytes = Uint8List.fromList(raw);
    final bd = ByteData.sublistView(bytes);
    var o = 4; // 'HRP1'
    final nm = bd.getUint32(o, Endian.little);
    final nc = bd.getUint32(o + 4, Endian.little);
    o += 8;
    final mats = <_StructMat>[];
    for (var i = 0; i < nm; i++) {
      final l = bytes[o++];
      final file = String.fromCharCodes(bytes, o, o + l);
      o += l;
      final flags = bytes[o++];
      final r = bd.getFloat32(o, Endian.little), g = bd.getFloat32(o + 4, Endian.little);
      final b = bd.getFloat32(o + 8, Endian.little), a = bd.getFloat32(o + 12, Endian.little);
      final su = bd.getFloat32(o + 16, Endian.little), sv = bd.getFloat32(o + 20, Endian.little);
      o += 24;
      ui.Image? img;
      if (file.isNotEmpty) {
        final td = await rootBundle.load('$dir/$file');
        final codec = await ui.instantiateImageCodec(td.buffer.asUint8List(td.offsetInBytes, td.lengthInBytes));
        img = (await codec.getNextFrame()).image;
      }
      int c8(double v) => (v.clamp(0.0, 1.0) * 255).round();
      mats.add(_StructMat(flags, (c8(r) << 16) | (c8(g) << 8) | c8(b), a, su, sv, img));
    }
    final chunks = <_StructChunk>[];
    for (var c = 0; c < nc; c++) {
      final mat = bd.getUint32(o, Endian.little);
      final s = bd.getFloat32(o + 4, Endian.little);
      final cx = bd.getFloat32(o + 12, Endian.little);
      final cy = bd.getFloat32(o + 16, Endian.little);
      final cz = bd.getFloat32(o + 20, Endian.little);
      final rad = bd.getFloat32(o + 24, Endian.little);
      final nv = bd.getUint32(o + 28, Endian.little);
      final nt = bd.getUint32(o + 32, Endian.little);
      o += 36;
      final x = Float32List(nv), y = Float32List(nv), z = Float32List(nv);
      for (var i = 0; i < nv; i++) {
        x[i] = bd.getInt16(o, Endian.little) / 4;
        y[i] = bd.getInt16(o + 2, Endian.little) / 4;
        z[i] = bd.getInt16(o + 4, Endian.little) / 4;
        o += 6;
      }
      final uv = Float32List(nv * 2);
      for (var i = 0; i < nv * 2; i++) {
        uv[i] = bd.getFloat32(o, Endian.little);
        o += 4;
      }
      final light = Uint8List.fromList(bytes.sublist(o, o + nv));
      o += nv;
      final tri = Uint16List(nt * 3);
      for (var i = 0; i < nt * 3; i++) {
        tri[i] = bd.getUint16(o, Endian.little);
        o += 2;
      }
      chunks.add(_StructChunk(mat, s, cx, cy, cz, rad, x, y, z, uv, light, tri));
    }
    return StructureMesh._(name, mats, chunks);
  }
}
