part of 'ship_model.dart';

/// Where something lies in the drawing order of a hull.
sealed class _Order {
  const _Order();

  static _Order read(Object? j, int Function(String) part) => j is List
      ? _Parts([for (final n in j) part(n as String)])
      : _Plane.read(j! as Map<String, dynamic>, part);
}

class _Parts extends _Order {
  const _Parts(this.ids);
  final List<int> ids;
}

/// A plane between two groups: the one across from the eye is drawn first.
/// With [either] only the eye's side is drawn at all.
class _Plane extends _Order {
  const _Plane(this.n, this.front, this.back, {required this.either});

  factory _Plane.read(Map<String, dynamic> j, int Function(String) part) {
    final either = j.containsKey('when');
    return _Plane(
      _numbers(j[either ? 'when' : 'cut']),
      _Order.read(j[either ? 'then' : 'front'], part),
      _Order.read(j[either ? 'else' : 'back'], part),
      either: either,
    );
  }

  final Float64List n;
  final _Order front;
  final _Order back;
  final bool either;
}

Float64List _numbers(Object? j) =>
    Float64List.fromList([for (final v in j! as List) (v as num).toDouble()]);

/// A hull that carries its own light (built by tools/shipyard).
///
/// Every visible triangle is drawn twice in one `drawVertices` call: first a
/// picture of what its gloss mirrors, then the paint, whose alpha is the cover
/// the gloss leaves over that mirror. The light on the paint and the place in
/// the mirror picture only depend on how a surface stands to the eye. Groups
/// of triangles are put in order by the planes between them, so parts never
/// show through each other; inside a group far goes before near.
class PaintedHull extends ShipModel {
  PaintedHull._(this._spec) : super._();

  final Map<String, dynamic> _spec;

  // What a triangle is: bits 0-1 the mirror picture, then the flags.
  static const int _coat = 1, _metal = 2, _mirrors = 3, _glow = 4, _soft = 8, _both = 16;

  final List<String> _partNames = [];
  final List<int> _partNode = [];
  final List<List<int>> _gathering = [];
  final List<int> _kinds = [];
  late final Uint8List _kind; // per triangle
  late final Int32List _partTris; // triangles, group after group
  late final Int32List _partStart;
  late final Float32List _planes; // per triangle: normal, distance, middle
  late final _Order _order2;
  late final Float64List _light; // nine colours over the view normal
  late final Float64List _mirror; // per picture: middle u, v and radii
  late final double _blankU, _blankV;

  // Per frame.
  late final Int32List _slot, _stamp, _found, _sorted, _queue;
  late final Float32List _depth, _xy, _st;
  late final Int32List _rgba;
  late final Uint16List _out3;
  final Int32List _count = Int32List(65);
  final Float64List _v = Float64List(9); // node to view directions
  final Float64List _eye = Float64List(6); // eye and view direction, node space
  int _frame = 0, _queued = 0;

  void _addPatch(Map<String, dynamic> tag, int node, int tStart, int tCount) {
    final name = tag['part'] as String;
    var p = _partNames.indexOf(name);
    if (p < 0) {
      p = _partNames.length;
      _partNames.add(name);
      _partNode.add(node);
      _gathering.add([]);
    }
    assert(_partNode[p] == node, '$name lies on two nodes');
    final kind = switch (tag['mirror']) { 'coat' => _coat, 'metal' => _metal, _ => 0 } |
        (tag['glow'] == true ? _glow : 0) |
        (tag['soft'] == true ? _soft : 0) |
        (tag['both'] == true ? _both : 0);
    for (var t = tStart; t < tStart + tCount; t++) {
      _gathering[p].add(t);
      _kinds.add(kind);
    }
  }

  void _finish() {
    final tN = _tri.length ~/ 3, vN = _pos.length ~/ 3;
    _kind = Uint8List.fromList(_kinds);
    _partTris = Int32List.fromList([for (final g in _gathering) ...g]);
    _partStart = Int32List(_gathering.length + 1);
    for (var i = 0; i < _gathering.length; i++) {
      _partStart[i + 1] = _partStart[i] + _gathering[i].length;
    }
    _gathering.clear();
    _kinds.clear();
    _order2 = _Order.read(_spec['order'], (n) {
      final i = _partNames.indexOf(n);
      if (i < 0) throw FormatException('no part $n in this hull');
      return i;
    });

    _planes = Float32List(tN * 7);
    for (var t = 0; t < tN; t++) {
      final a = _tri[t * 3] * 3, b = _tri[t * 3 + 1] * 3, c = _tri[t * 3 + 2] * 3;
      final ux = _pos[b] - _pos[a], uy = _pos[b + 1] - _pos[a + 1], uz = _pos[b + 2] - _pos[a + 2];
      final vx = _pos[c] - _pos[a], vy = _pos[c + 1] - _pos[a + 1], vz = _pos[c + 2] - _pos[a + 2];
      final nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
      _planes
        ..[t * 7] = nx
        ..[t * 7 + 1] = ny
        ..[t * 7 + 2] = nz
        ..[t * 7 + 3] = nx * _pos[a] + ny * _pos[a + 1] + nz * _pos[a + 2];
      for (var k = 0; k < 3; k++) {
        _planes[t * 7 + 4 + k] = (_pos[a + k] + _pos[b + k] + _pos[c + k]) / 3;
      }
    }

    final sheet = _numbers(_spec['sheet']);
    final su = atlas.width / sheet[0], sv = atlas.height / sheet[1];
    _light = Float64List.fromList([for (final k in _spec['light'] as List) ..._numbers(k)]);
    _mirror = Float64List(12);
    for (final (i, name) in const [(_coat, 'coat'), (_metal, 'metal')]) {
      final r = _numbers(_spec[name]);
      _mirror
        ..[i * 4] = (r[0] + r[2] / 2) * su
        ..[i * 4 + 1] = (r[1] + r[3] / 2) * sv
        ..[i * 4 + 2] = r[2] / 2 / 1.04 * su
        ..[i * 4 + 3] = r[3] / 2 / 1.04 * sv;
    }
    final blank = _numbers(_spec['white']);
    _blankU = blank[0] * su;
    _blankV = blank[1] * sv;

    _slot = Int32List(vN);
    _stamp = Int32List(vN);
    _found = Int32List(tN);
    _sorted = Int32List(tN);
    _depth = Float32List(tN);
    _queue = Int32List(_partNames.length);
    _xy = Float32List(vN * 6);
    _st = Float32List(vN * 6);
    _rgba = Int32List(vN * 3);
    _out3 = Uint16List(tN * 9);
    assert(vN * 3 < 65535, 'painted hull too large for 16-bit indices');
  }

  void _arrange(_Order o, double x, double y, double z) {
    switch (o) {
      case _Parts():
        for (final i in o.ids) {
          _queue[_queued++] = i;
        }
      case _Plane():
        final ahead = o.n[0] * x + o.n[1] * y + o.n[2] * z > o.n[3];
        if (!o.either) _arrange(ahead ? o.back : o.front, x, y, z);
        _arrange(ahead ? o.front : o.back, x, y, z);
    }
  }

  /// The triangles of a part that face the eye, far ones first. Returns how
  /// many there are; they are in [_sorted].
  int _facing(int part) {
    final planes = _planes, found = _found, depth = _depth;
    final ex = _eye[0], ey = _eye[1], ez = _eye[2];
    final fx = _eye[3], fy = _eye[4], fz = _eye[5];
    var n = 0;
    var lo = double.infinity, hi = double.negativeInfinity;
    for (var i = _partStart[part]; i < _partStart[part + 1]; i++) {
      final t = _partTris[i];
      final o = t * 7;
      if (planes[o] * ex + planes[o + 1] * ey + planes[o + 2] * ez <= planes[o + 3] && _kind[t] & _both == 0) continue;
      final d = planes[o + 4] * fx + planes[o + 5] * fy + planes[o + 6] * fz;
      found[n] = t;
      depth[n++] = d;
      if (d < lo) lo = d;
      if (d > hi) hi = d;
    }
    if (n < 2 || hi - lo < 1e-6) {
      _sorted.setRange(0, n, found);
      return n;
    }
    final count = _count..fillRange(0, 65, 0);
    final k = 63.999 / (hi - lo);
    for (var i = 0; i < n; i++) {
      count[((hi - depth[i]) * k).toInt() + 1]++;
    }
    for (var i = 1; i < 65; i++) {
      count[i] += count[i - 1];
    }
    for (var i = 0; i < n; i++) {
      _sorted[count[((hi - depth[i]) * k).toInt()]++] = found[i];
    }
    return n;
  }

  @override
  bool draw(ui.Canvas canvas, TrackProjector cam, ShipPose pose, ShipLook look) {
    assert(pose.stretchZ == 1, 'a painted hull keeps its proportions');
    if (!cam.project(pose.x, pose.y, pose.h)) return false;
    if (cam.dz - length * 0.55 * pose.scale < cam.near) return false;
    final aff = ShipModel.useAffine &&
        cam.dz >= ShipModel.affineMinDepth &&
        cam.localAffine(pose.x, pose.y, _aff, h0: pose.h);
    _evaluate(pose);
    final pm = _place(pose);

    // The eye as the hull sees it, and the view's directions in track space.
    var ex = cam.camX - pose.x, ey = cam.camY - pose.y, eh = cam.camH - pose.h;
    final k2 = pose.scale * pose.scale;
    _queued = 0;
    _arrange(
      _order2,
      (pm[0] * ex + pm[1] * ey + pm[2] * eh) / k2,
      (pm[3] * ex + pm[4] * ey + pm[5] * eh) / k2,
      (pm[6] * ex + pm[7] * ey + pm[8] * eh) / k2,
    );
    final el = math.sqrt(ex * ex + ey * ey + eh * eh);
    ex /= el;
    ey /= el;
    eh /= el;
    var rx = -ey, ry = ex;
    final rl = math.sqrt(rx * rx + ry * ry);
    (rx, ry) = rl > 1e-6 ? (rx / rl, ry / rl) : (1.0, 0.0);
    final ux = -ry * eh, uy = rx * eh, uh = ry * ex - rx * ey;

    // Water between the ship and the eye, a hit, or a hull still locked: one
    // plain colour over everything.
    final flash = look.silhouette ? 0.0 : look.flash.clamp(0.0, 1.0);
    final fog = look.silhouette ? 0.95 : look.fogT.clamp(0.0, 1.0);
    final veil = 1 - (1 - fog) * (1 - flash);
    final veiled = veil > 0.004;
    var veilColour = 0;
    if (veiled) {
      final base = look.silhouette ? 0xFF081017 : look.fog;
      int part(int shift) =>
          ((((base >> shift) & 255) * fog * (1 - flash) + 255 * flash) / veil).round().clamp(0, 255) << shift;
      veilColour = (veil * 255).round() << 24 | part(16) | part(8) | part(0);
    }
    final softColour = ((1 - veil) * 255).round() << 24 | 0xFFFFFF;

    final frame = ++_frame;
    final tri = _tri, pos = _pos, nrm = _nrm, uv = _uv;
    final slot = _slot, stamp = _stamp, xy = _xy, st = _st, rgba = _rgba, out = _out3;
    final light = _light, m = _m, q = _cm, vn = _v;
    final fo = cam.focal, ccx = cam.cx + cam.shakeX, chz = cam.horizon + cam.shakeY;
    final near = cam.near;
    var slots = 0, n = 0, at = -1;
    var left = double.infinity, right = double.negativeInfinity;
    var top = double.infinity, bottom = double.negativeInfinity;

    for (var i = 0; i < _queued; i++) {
      final part = _queue[i];
      if (_partNode[part] != at) {
        at = _partNode[part];
        ShipModel._mul(pm, _world[at], m);
        if (aff) ShipModel._mulAff(_aff, m, q);
        final dx = cam.camX - m[9], dy = cam.camY - m[10], dh = cam.camH - m[11];
        for (var c = 0; c < 3; c++) {
          final a = m[c * 3], b = m[c * 3 + 1], h = m[c * 3 + 2];
          _eye[c] = (a * dx + b * dy + h * dh) / k2;
          _eye[c + 3] = -(a * ex + b * ey + h * eh);
          vn[c] = (a * rx + b * ry) / pose.scale;
          vn[c + 3] = (a * ux + b * uy + h * uh) / pose.scale;
          vn[c + 6] = (a * ex + b * ey + h * eh) / pose.scale;
        }
      }
      final faces = _facing(part);
      for (var f = 0; f < faces; f++) {
        final t = _sorted[f];
        final kind = _kind[t];
        final mirror = kind & _mirrors;
        for (var c = 0; c < 3; c++) {
          final v = tri[t * 3 + c];
          if (stamp[v] == frame) continue;
          stamp[v] = frame;
          slot[v] = slots;
          final x = pos[v * 3], y = pos[v * 3 + 1], z = pos[v * 3 + 2];
          double sx, sy;
          if (aff) {
            final cz = q[8] * x + q[9] * y + q[10] * z + q[11];
            if (cz < near) return false;
            final s = fo / cz;
            sx = ccx + (q[0] * x + q[1] * y + q[2] * z + q[3]) * s;
            sy = chz + (q[4] * x + q[5] * y + q[6] * z + q[7]) * s;
          } else {
            if (!cam.project(
              m[0] * x + m[3] * y + m[6] * z + m[9],
              m[1] * x + m[4] * y + m[7] * z + m[10],
              m[2] * x + m[5] * y + m[8] * z + m[11],
            )) {
              return false;
            }
            sx = cam.px;
            sy = cam.py;
          }
          if (sx < left) left = sx;
          if (sx > right) right = sx;
          if (sy < top) top = sy;
          if (sy > bottom) bottom = sy;

          var colour = 0xFFFFFFFF;
          if (kind & _glow == 0 || mirror != 0) {
            final a = nrm[v * 3], b = nrm[v * 3 + 1], h = nrm[v * 3 + 2];
            final nx = vn[0] * a + vn[1] * b + vn[2] * h;
            final ny = vn[3] * a + vn[4] * b + vn[5] * h;
            final nz = vn[6] * a + vn[7] * b + vn[8] * h;
            if (mirror != 0) {
              xy[slots * 2] = sx;
              xy[slots * 2 + 1] = sy;
              st[slots * 2] = _mirror[mirror * 4] + nx * _mirror[mirror * 4 + 2];
              st[slots * 2 + 1] = _mirror[mirror * 4 + 1] - ny * _mirror[mirror * 4 + 3];
              rgba[slots++] = 0xFFFFFFFF;
            }
            if (kind & _glow == 0) {
              final xy2 = nx * ny, yz = ny * nz, xz = nx * nz;
              final dd = nx * nx - ny * ny, zz = 3 * nz * nz - 1;
              colour = 0xFF;
              for (var ch = 0; ch < 3; ch++) {
                final l = light[ch] +
                    light[3 + ch] * nx +
                    light[6 + ch] * ny +
                    light[9 + ch] * nz +
                    light[12 + ch] * xy2 +
                    light[15 + ch] * yz +
                    light[18 + ch] * xz +
                    light[21 + ch] * dd +
                    light[24 + ch] * zz;
                colour = colour << 8 | (l < 0.02 ? 5 : (l > 1 ? 255 : (l * 255 + 0.5).toInt()));
              }
            }
          }
          if (kind & _soft != 0) colour = softColour;
          xy[slots * 2] = sx;
          xy[slots * 2 + 1] = sy;
          st[slots * 2] = uv[v * 2];
          st[slots * 2 + 1] = uv[v * 2 + 1];
          rgba[slots++] = colour;
          if (veiled && kind & _soft == 0) {
            xy[slots * 2] = sx;
            xy[slots * 2 + 1] = sy;
            st[slots * 2] = _blankU;
            st[slots * 2 + 1] = _blankV;
            rgba[slots++] = veilColour;
          }
        }
        final a = slot[tri[t * 3]], b = slot[tri[t * 3 + 1]], c = slot[tri[t * 3 + 2]];
        final layers = (mirror != 0 ? 2 : 1) + (veiled && kind & _soft == 0 ? 1 : 0);
        for (var l = 0; l < layers; l++) {
          out[n++] = a + l;
          out[n++] = b + l;
          out[n++] = c + l;
        }
      }
    }
    if (n == 0) return true;

    final verts = ui.Vertices.raw(
      ui.VertexMode.triangles,
      Float32List.sublistView(xy, 0, slots * 2),
      textureCoordinates: Float32List.sublistView(st, 0, slots * 2),
      colors: Int32List.sublistView(rgba, 0, slots),
      indices: Uint16List.sublistView(out, 0, n),
    );
    // Two layers cannot fade one by one: a see-through ship fades as a whole.
    final whole = look.alpha > 0.995;
    if (!whole) {
      canvas.saveLayer(
        ui.Rect.fromLTRB(left - 1, top - 1, right + 1, bottom + 1),
        ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, look.alpha.clamp(0.0, 1.0)),
      );
    }
    canvas.drawVertices(verts, ui.BlendMode.modulate, _paint);
    if (!whole) canvas.restore();
    verts.dispose();
    return true;
  }
}
