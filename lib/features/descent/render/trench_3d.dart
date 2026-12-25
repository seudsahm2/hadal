part of 'descent_game.dart';

/// Chase camera on the curved ocean circuit (behind & above the focus jet).
///
/// Track coordinates (x lateral, y along the course, h altitude) are mapped
/// through the [CourseCurve] into world space, then into a camera that yaws
/// with the course and pitches with its slopes.
class Cam3D implements TrackProjector {
  double x = TrenchTrack.center;
  double y = 0;
  double h = 120;

  /// Smoothed chase position before the rock-avoidance pull-in, and the
  /// pull factor (1 = no pull). Keeping them apart stops the camera snapping
  /// in and drifting back out every other frame.
  double baseX = TrenchTrack.center;
  double baseY = 0;
  double shelfDistance = 150;
  double baseH = 120;
  double pull = 1;
  double pullVel = 0;

  /// Puts the camera exactly at (x, y, h) with no pull-in (race reset).
  void place(double px, double py, double ph) {
    x = baseX = px;
    y = baseY = py;
    shelfDistance = back;
    h = baseH = ph;
    pull = 1;
    pullVel = 0;
  }
  double back = 150;
  double heading = 0;
  double pitch = 0;
  double roll = 0;
  @override
  double focal = 500;
  @override
  double cx = 0;
  @override
  double horizon = 0;
  double w = 0;
  double hgt = 0;
  @override
  double shakeX = 0;
  @override
  double shakeY = 0;
  late CourseCurve curve;

  @override
  double px = 0;
  @override
  double py = 0;
  @override
  double ps = 0;
  @override
  double dz = 0;

  static const double nearPlane = 22;
  @override
  double get near => nearPlane;
  @override
  double get camX => x;
  @override
  double get camY => y;
  @override
  double get camH => h;

  /// Debug: skip one drawable kind (-1 = none).
  static int debugSkipKind = -1;
  static const double drawDist = 2600;

  double _cx = 0, _cz = 0, _cy = 0, _fx = 0, _fz = 1, _rx = 1, _rz = 0;

  void resize(double width, double height) {
    w = width;
    hgt = height;
    cx = width / 2;
    focal = width * 0.62;
    horizon = height * 0.34;
  }

  /// Cache the camera's world pose for this frame.
  void prepare() {
    curve.at(y);
    final u = x - TrenchTrack.center;
    final ub = u * curve.cb - h * curve.sb;
    _cx = curve.wx + curve.tz * ub;
    _cz = curve.wz - curve.tx * ub;
    _cy = curve.e + u * curve.sb + h * curve.cb;
    _fx = math.sin(heading);
    _fz = math.cos(heading);
    _rx = _fz;
    _rz = -_fx;
  }

  /// Linearises the course around [y0] (an object spans < 100 units, where
  /// the curve is straight to well under a pixel): track -> camera rows.
  @override
  bool localAffine(double x0, double y0, Float64List m, {double h0 = 0}) {
    // Centred differences over the object's span (more accurate than a
    // one-sided slope where the floor or the bend is changing).
    final c = curve..at(y0 + 30);
    final e1 = c.e, tx1 = c.tx, tz1 = c.tz, bk1 = c.b;
    c.at(y0 - 30);
    final e0 = c.e, tx0 = c.tx, tz0 = c.tz, bk0 = c.b;
    c.at(y0);
    final dtx = (tx1 - tx0) / 60, dtz = (tz1 - tz0) / 60;
    const cu = TrenchTrack.center;
    final cb = c.cb, sb = c.sb;
    final u0 = (x0 - cu) * cb;
    // A road whose bank changes along it: (u, h) rotate with distance.
    // Linearised around the object (u = x0 - cu, h0): the lift and the
    // sideways offset gain terms in d = y - y0.
    final db = (bk1 - bk0) / 60, ur = x0 - cu;
    final kb = (-ur * sb - h0 * cb) * db;
    final de = (e1 - e0) / 60 + (ur * cb - h0 * sb) * db;
    // World offsets from the camera, linear in (x, y, h). The road bank
    // turns (u, h) into a horizontal offset ub = u·cb - h·sb along the
    // road's right and a lift u·sb + h·cb. The turning tangent's ub·d cross
    // term is linearised around the object (u0, y0).
    //   dx  = wx0 + tx0·d + tz0·ub + dtz·u0·d - cx
    //   dzz = wz0 + tz0·d - tx0·ub - dtx·u0·d - cz      (d = y - y0, u = x - cu)
    final ky = c.tx + dtz * u0 + c.tz * kb, kz = c.tz - dtx * u0 - c.tx * kb;
    final ax = c.tz * cb, ay = ky, ah = -c.tz * sb, a0 = c.wx - ky * y0 - ax * cu - _cx;
    final bx = -c.tx * cb, by = kz, bh = c.tx * sb, b0 = c.wz - kz * y0 - bx * cu - _cz;
    // Z (depth) and X (screen right).
    final zx = ax * _fx + bx * _fz, zy = ay * _fx + by * _fz, zh = ah * _fx + bh * _fz;
    final z0 = a0 * _fx + b0 * _fz;
    m
      ..[0] = ax * _rx + bx * _rz
      ..[1] = ay * _rx + by * _rz
      ..[2] = ah * _rx + bh * _rz
      ..[3] = a0 * _rx + b0 * _rz
      // Y = -(e0 + de (y - y0) + u sb + h cb - cy) + pitch * Z
      ..[4] = -sb + pitch * zx
      ..[5] = -de + pitch * zy
      ..[6] = -cb + pitch * zh
      ..[7] = -(c.e - de * y0 - _cy) + sb * cu + pitch * z0
      ..[8] = zx
      ..[9] = zy
      ..[10] = zh
      ..[11] = z0;
    return true;
  }

  /// Projects a world-space point (rigid structures). Same camera as
  /// [project]; sets [px], [py], [ps], [dz].
  bool projectWorld(double x, double y, double z) {
    final dx = x - _cx;
    final dzz = z - _cz;
    final d = dx * _fx + dzz * _fz;
    if (d < nearPlane) return false;
    dz = d;
    ps = focal / d;
    px = cx + (dx * _rx + dzz * _rz) * ps + shakeX;
    py = horizon - (y - _cy - d * pitch) * ps + shakeY;
    return true;
  }

  /// Camera-space depth of a world point (no near-plane test).
  double depthWorld(double x, double z) => (x - _cx) * _fx + (z - _cz) * _fz;

  /// World-to-screen terms for drawing many rigid vertices fast:
  /// camera position, forward and right (x, z).
  double get camWX => _cx;
  double get camWY => _cy;
  double get camWZ => _cz;
  double get fwdX => _fx;
  double get fwdZ => _fz;
  double get rightX => _rx;
  double get rightZ => _rz;

  @override
  bool project(double x, double y, double h) {
    final c = curve..at(y);
    final u = x - TrenchTrack.center;
    final ub = u * c.cb - h * c.sb;
    final dx = c.wx + c.tz * ub - _cx;
    final dzz = c.wz - c.tx * ub - _cz;
    final z = dx * _fx + dzz * _fz;
    if (z < nearPlane) return false;
    dz = z;
    ps = focal / z;
    px = cx + (dx * _rx + dzz * _rz) * ps + shakeX;
    py = horizon - (c.e + u * c.sb + h * c.cb - _cy - z * pitch) * ps + shakeY;
    return true;
  }
}

class _Drawable {
  double y = 0;

  /// Painter's sort key (far first): the course distance, or inside a road
  /// structure the camera depth (a corkscrew folds the course back on itself).
  double key = 0;
  int kind = 0;
  int index = 0;
  double base = 0;

  /// Road-structure slice: only triangles whose camera depth is in
  /// [lo, hi) (a chunk straddling a ship is split at the ship's depth).
  double lo = double.negativeInfinity, hi = double.infinity;
}

/// Ocean renderer: water roads (sand floor + reef berms), the designer set
/// pieces as baked meshes, and depth-sorted billboards / 3D jets.
class _Trench3D {
  _Trench3D(this.g) {
    for (var i = 0; i < _pool.length; i++) {
      _pool[i] = _Drawable();
    }
    final r = math.Random(5);
    for (var i = 0; i < _snowN; i++) {
      _snow[i * 3] = TrenchTrack.center + r.nextDouble() * 900 - 450;
      _snow[i * 3 + 1] = r.nextDouble() * Cam3D.drawDist;
      _snow[i * 3 + 2] = r.nextDouble() * 320;
    }
  }

  final DescentGame g;
  Cam3D get cam => g._cam;
  CourseMeshes? get meshes => g._meshes;

  // Kinds for the depth-sorted pass.
  static const int kCrystal = 1, kCache = 2, kJelly = 3, kUrchin = 4, kKelp = 5;
  static const int kPatrol = 7, kOrb = 8, kDrone = 9, kShot = 10, kSpore = 11, kRacer = 12;
  static const int kPassage = 39, kDen = 40;
  static const int kVent = 13, kStartGate = 14, kLantern = 15, kCreature = 16;
  static const int kChunk = 17, kRing = 18, kGate = 19, kFish = 20, kColonnade = 21;
  static const int kAnchor = 22, kPulse = 23, kFx = 24, kRigid = 25;

  /// Road structures placed this frame: mesh + world pose (origin, heading
  /// cosine / sine).
  final List<(StructureMesh, double, double, double, double, double)> _rigid = [];

  /// Short-lived power-up model effects (blasts, ripples, the disruptor dish).
  final List<_ModelFx> _mfx = [];

  /// Racers wrapped in a Pulse-Net (renderer clock time it expires).
  final Map<int, double> _netUntil = {};
  final _feedback = _PowerFeedback();
  final _pierced = <int, (double, double)>{};

  void spawnFx(PowerUp p, PowerUpPart part, double x, double y, double h,
      {double life = 0.45, double r0 = 10, double r1 = 60, int follow = -1, int from = -1, int to = -1, double? yaw, bool impact = false}) {
    if (_mfx.length > 24) _mfx.removeAt(0);
    _mfx.add(_ModelFx(p, part, x, y, h, g._clock, life, r0, r1, follow, from, to, yaw, impact));
  }

  /// Hit markers on rivals you hit: (racer, born, colour, label).
  final List<_HitMarker> _markers = [];

  /// Your attack landed on racer [i]: a crosshair locks onto the hull and
  /// [label] (damage / effect) floats above it.
  void hitMarker(int i, String label, Color color) {
    for (final m in _markers) {
      if (m.racer == i && g._clock - m.born < 0.5 && label.startsWith('-') && m.label.startsWith('-')) {
        // Stack rapid hits (swarm missiles) into one number.
        final sum = (int.tryParse(m.label.substring(1)) ?? 0) + (int.tryParse(label.substring(1)) ?? 0);
        m.set('-$sum', g._clock);
        return;
      }
    }
    if (_markers.length > 6) _markers.removeAt(0);
    _markers.add(_HitMarker(i, color)..set(label, g._clock));
  }

  void _drawHitMarkers(Canvas canvas, int i, double x, double y, double h) {
    for (final m in _markers) {
      if (m.racer != i) continue;
      final t = (g._clock - m.born) / 0.9;
      if (t > 1 || !cam.project(x, y, h) || cam.dz < 180) continue;
      final cx = cam.px, cy = cam.py;
      final s = math.max(0.5, cam.ps);
      // Crosshair snaps in (big -> tight) then holds.
      final k = Curves.easeOutBack.transform((t / 0.25).clamp(0.0, 1.0));
      final r = ((64 - 28 * k) * s * g._hullScale + 10).clamp(22.0, math.max(22.0, cam.hgt * .17));
      final a = (1 - ((t - 0.7) / 0.3).clamp(0.0, 1.0));
      _stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..blendMode = BlendMode.srcOver
        ..color = m.color.withValues(alpha: a);
      for (var q = 0; q < 4 && !_pierced.containsKey(i); q++) {
        final ang = q * math.pi / 2 + math.pi / 4;
        final ca = math.cos(ang), sa = math.sin(ang);
        canvas.drawLine(Offset(cx + ca * r, cy + sa * r), Offset(cx + ca * r * 0.45, cy + sa * r * 0.45), _stroke);
      }
      g._glow.add(cx, cy, r * 0.8, m.color.withValues(alpha: 0.35 * a));
      // Label rises above the hull.
      final tp = m.painter;
      final ly = cy - r - 8 - t * 26 * s - tp.height;
      canvas.saveLayer(Rect.fromLTWH(cx - tp.width / 2, ly, tp.width, tp.height).inflate(8), Paint()..color = Color.fromRGBO(0, 0, 0, a));
      tp.paint(canvas, Offset(cx - tp.width / 2, ly));
      canvas.restore();
    }
  }

  /// Cinematic tumble: racer [i] spins [turns] times, easing out.
  final Map<int, (double, int)> _spins = {};
  void spin(int i, int turns) => _spins[i] = (g._clock, turns);

  double _spinRoll(int i) {
    final s = _spins[i];
    if (s == null) return 0;
    final t = (g._clock - s.$1) / (0.55 + 0.25 * s.$2);
    if (t >= 1) {
      _spins.remove(i);
      return 0;
    }
    return Curves.easeOutCubic.transform(t) * math.pi * 2 * s.$2;
  }

  /// A Pulse-Net (not a plain harpoon) just caught racer [i].
  bool isNetHit(int i) => g.sim.tethers.any((t) => t.active && t.net && t.target == i);

  double _a = 1; // render interpolation alpha for this frame
  int _lockIdx = -1;
  Color _lockColor = const Color(0xFFFFFFFF);

  /// Four corner brackets closing in and turning around a locked rival.
  void _drawLockReticle(Canvas canvas, double x, double y, double h) {
    if (!cam.project(x, y, h)) return;
    final t = g._clock;
    final r = math.max(26.0, 70 * cam.ps * g._hullScale) * (1 + 0.12 * math.sin(t * 9));
    final cx = cam.px, cy = cam.py;
    _stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..blendMode = BlendMode.srcOver
      ..color = _lockColor;
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(t * 1.4);
    final arm = r * 0.42;
    for (var k = 0; k < 4; k++) {
      canvas.drawLine(Offset(r, r - arm), Offset(r, r), _stroke);
      canvas.drawLine(Offset(r - arm, r), Offset(r, r), _stroke);
      canvas.rotate(math.pi / 2);
    }
    canvas.restore();
    g._glow.add(cx, cy, r * 0.5, _lockColor.withValues(alpha: 0.35));
  }
  double _rx(int i) => g._viewX(g.sim.racers[i], _a);
  double _ry(int i) => g._viewY(g.sim.racers[i], _a);
  double _rh(int i) => g._viewH(g.sim.racers[i], _a);

  /// A baked power-up part at a track position, fogged like the ships.
  bool _part(Canvas canvas, PowerUp p, PowerUpPart part, double x, double y, double h, double radius,
      {double yaw = 0, double pitch = 0, double roll = 0, double alpha = 1, double glow = 1, double stretchZ = 1,
      double flash = 0, bool centred = true}) {
    final m = PowerUpFx.model(p, part);
    if (m == null || !cam.project(x, y, h)) return false;
    if (cam.dz - radius * math.max(1.0, stretchZ * 0.2) < cam.near + 4) return false;
    // Screen-size detail: specks skip the model (callers add a glow), small
    // ones skip the additive shell pass.
    final px = radius * math.max(1.0, stretchZ) * cam.ps;
    if (px < 6) return false;
    if (px < 22) glow = 0;
    // A full-screen burst must leave the next opening visible.
    if (g._shelf != null && radius > 42 && px > cam.hgt*.13) {
      final transmission=(cam.hgt*.13/px).clamp(.18,1.0);
      glow*=transmission*transmission;
      alpha*=transmission;
    }
    final fogT = math.pow((cam.dz / Cam3D.drawDist).clamp(0.0, 1.0), 0.9).toDouble() * 0.85;
    return PowerUpFx.draw(canvas, cam, m,
        x: x, y: y, h: h, radius: radius, yaw: yaw, pitch: pitch, roll: roll, alpha: alpha,
        glowAlpha: glow, stretchZ: stretchZ, flash: flash, fog: _farColor, fogT: fogT, centred: centred);
  }

  final List<_Drawable> _pool = List<_Drawable>.filled(900, _Drawable());
  int _n = 0;

  // Road geometry scratch.
  final Float32List _pos = Float32List(240 * 2);
  final Float32List _uv = Float32List(240 * 2);
  final Int32List _col = Int32List(240);
  int _v = 0;
  final _ChunkScratch _cs = _ChunkScratch();

  late final Paint _rockPaint = Paint()
    ..filterQuality = FilterQuality.low
    ..shader = ImageShader(g.art.rockBright, TileMode.repeated, TileMode.repeated, _identity);
  late final Paint _sandPaint = Paint()
    ..filterQuality = FilterQuality.low
    ..shader = ImageShader(g._sand ?? g.art.rockBright, TileMode.repeated, TileMode.repeated, _identity);
  late final Paint _causticPaint = Paint()
    ..filterQuality = FilterQuality.low
    ..blendMode = BlendMode.plus
    ..shader = ImageShader(g._caustics ?? g.art.glow, TileMode.repeated, TileMode.repeated, _identity);
  late final Paint _detailPaint = Paint()
    ..filterQuality = FilterQuality.low
    ..shader = ImageShader(g._detail ?? g.art.rockBright, TileMode.repeated, TileMode.repeated, _identity);
  final Paint _sprite = Paint()..filterQuality = FilterQuality.medium;
  final Paint _add = Paint()
    ..filterQuality = FilterQuality.low
    ..blendMode = BlendMode.plus;
  final Paint _fill = Paint();
  final Paint _stroke = Paint()..style = PaintingStyle.stroke;
  final Path _path = Path();
  late final Paint _sporePaint = Paint()
    ..shader = ui.Gradient.radial(Offset.zero, 1, [
      const Color(0xE6103A2C),
      const Color(0x99145A40),
      const Color(0x00145A40),
    ], const [0.0, 0.55, 1.0]);
  late final Paint _goldRing = Paint()
    ..blendMode = BlendMode.plus
    ..colorFilter = const ColorFilter.mode(Color(0xFFFFC94D), BlendMode.modulate);

  static final Float64List _identity = Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
  static const double _texScale = 512 / 190;
  static const double _sandScale = 256 / 260;

  // Marine snow (track space around the camera).
  static const int _snowN = 240;
  final Float32List _snow = Float32List(_snowN * 3);
  final Float32List _snowNear = Float32List(_snowN * 2);
  final Float32List _snowFar = Float32List(_snowN * 2);
  final Paint _snowPaintNear = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 3.2
    ..color = const Color(0x77E8FBFF);
  final Paint _snowPaintFar = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.6
    ..color = const Color(0x55DFF6FF);

  int _farColor = 0xFF061420;
  ZonePalette _pal = ZonePalette.sunlit;

  // ------------------------------------------------------------ helpers

  TrenchTrack get track => g.sim.track;

  /// Unwrapped y of a course-local position nearest the camera.
  double _near(double ly) => cam.y + track.gap(cam.y, ly);

  int _fogColor(Color near, Color far, double dz, {double lantern = 0}) {
    final f = math.pow((dz / Cam3D.drawDist).clamp(0.0, 1.0), 0.75).toDouble();
    var c = Color.lerp(near, far, f)!;
    if (lantern > 0) c = Color.lerp(c, const Color(0xFFFFD99A), lantern * (1 - f * 0.5))!;
    return c.toARGB32();
  }

  bool _vtx(double x, double y, double h, double u, double v, int color) {
    if (!cam.project(x, y, h)) return false;
    final i = _v * 2;
    _pos[i] = cam.px;
    _pos[i + 1] = cam.py;
    _uv[i] = u;
    _uv[i + 1] = v;
    _col[_v] = color;
    _v++;
    return true;
  }

  void _quad(
    double ax, double ay, double ah, double au, double av, int ac,
    double bx, double by, double bh, double bu, double bv, int bc,
    double cx, double cy, double ch, double cu, double cv, int cc,
    double dx, double dy, double dh, double du, double dv, int dc,
  ) {
    if (_v > 228) return;
    final start = _v;
    if (!(_vtx(ax, ay, ah, au, av, ac) &&
        _vtx(bx, by, bh, bu, bv, bc) &&
        _vtx(cx, cy, ch, cu, cv, cc) &&
        _vtx(ax, ay, ah, au, av, ac) &&
        _vtx(cx, cy, ch, cu, cv, cc) &&
        _vtx(dx, dy, dh, du, dv, dc))) {
      _v = start; // partially behind the camera: drop it
    }
  }

  void _flushGeometry(Canvas canvas, Paint paint) {
    if (_v == 0) return;
    final verts = ui.Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_pos, 0, _v * 2),
      textureCoordinates: Float32List.sublistView(_uv, 0, _v * 2),
      colors: Int32List.sublistView(_col, 0, _v),
    );
    canvas.drawVertices(verts, BlendMode.modulate, paint);
    verts.dispose();
    _v = 0;
  }

  void _add2(double y, int kind, int index, [double base = 0]) {
    if (_n >= _pool.length) return;
    final d = _pool[_n++];
    d
      ..y = y
      ..key = y
      ..kind = kind
      ..index = index
      ..base = base
      ..lo = double.negativeInfinity
      ..hi = double.infinity;
  }

  /// Billboard anchored at its bottom-centre (track x, y, h).
  bool _billboard(
    Canvas canvas,
    ui.Image img,
    double x,
    double y,
    double h,
    double ww,
    double wh,
    Paint paint, {
    double rot = 0,
    bool center = false,
    bool flipX = false,
  }) {
    if (!cam.project(x, y, h)) return false;
    final w = ww * cam.ps;
    final hh = wh * cam.ps;
    if (w < 0.6) return false;
    final fade = ((cam.dz - 35) / 75).clamp(0.0, 1.0);
    if (fade <= 0) return false;
    final prev = paint.color;
    if (fade < 1) paint.color = prev.withValues(alpha: prev.a * fade);
    final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    canvas.save();
    canvas.translate(cam.px, center ? cam.py : cam.py - hh / 2);
    if (rot != 0) canvas.rotate(rot);
    if (flipX) canvas.scale(-1, 1);
    canvas.drawImageRect(img, src, Rect.fromCenter(center: Offset.zero, width: w, height: hh), paint);
    canvas.restore();
    if (fade < 1) paint.color = prev;
    return true;
  }

  // -------------------------------------------------------------- update

  void updateCamera(
    double dt,
    Racer focus,
    RacePhase phase,
    double countdown,
    double postFinish, {
    required double focusX,
    required double focusY,
    required double focusH,
  }) {
    var tx = focusX;
    final speed = focus.vy.clamp(0.0, 2400.0);
    // Road structures (helixes): ease into a "ride" camera that sits higher
    // and further back, banks with the road and aims at the racing line
    // ahead, so the curve stays on screen instead of a wall.
    final course = track.course;
    bool rigidAt(double s) => course.pieceAt(s)?.rigid ?? false;
    final inRigid = g._shelf!=null || rigidAt(focusY) || rigidAt(focusY + 500);
    _ride += ((inRigid ? 1.0 : 0.0) - _ride) * math.min(1.0, dt * 1.6);
    final ride = phase == RacePhase.countdown ? 0.0 : _ride;
    var targetH = focusH + 46 + _rideLift * ride;
    var targetBack = 150.0 + speed * 0.03 + _rideBack * ride;
    if (g._shelf != null) {
      // Leave room above the vanishing point for the roof of each passage.
      targetH = focusH + 56;
      targetBack += 44;
    }
    if (phase == RacePhase.countdown) {
      // Cinematic swoop from high above the grid down into chase position.
      final t = (1 - countdown / DescentTuning.countdownSeconds).clamp(0.0, 1.0);
      final e = 1 - math.pow(1 - t, 3).toDouble();
      targetH = 300 + (focusH + 46 - 300) * e;
      targetBack = 520 + (150 - 520) * e;
      tx = TrenchTrack.center + (tx - TrenchTrack.center) * e;
      if(g._shelf!=null){
        targetBack=950-136*e;
        targetH=341-37*e;
        tx=TrenchTrack.center + (focusX-TrenchTrack.center)*.35*e;
      }
    } else if (phase == RacePhase.finished && focus.finished) {
      final k = (postFinish / 2.5).clamp(0.0, 1.0);
      targetH = focusH + 46 + 90 * k;
      targetBack = 150 + 160 * k;
    }
    final lerpK = phase == RacePhase.countdown ? 1.0 : math.min(1.0, dt * 6);
    cam.baseH += (targetH - cam.baseH) * lerpK;
    cam.back += (targetBack - cam.back) * lerpK;
    // Tighter sideways follow inside structures: a lagging camera beside a
    // weaving hull ends up staring at the next spire.
    cam.baseX += (tx - cam.baseX) * math.min(1.0, dt * (3.2 + 6.8 * ride));
    if(g._shelf!=null && phase==RacePhase.racing) {
      cam.baseX = cam.baseX.clamp(focusX-48,focusX+48);
      cam.baseH = cam.baseH.clamp(focusH+54,focusH+110);
    }
    final targetY = focusY - cam.back;
    if (g._shelf != null) {
      // Smooth the chase distance itself. A Slipwarp translates both ends
      // of the camera rig together, even between two 120 Hz render frames.
      final targetDistance = cam.back + speed / 12;
      cam.shelfDistance = phase == RacePhase.countdown
          ? cam.back
          : cam.shelfDistance + (targetDistance - cam.shelfDistance) * math.min(1.0, dt * 7);
      cam.baseY = focusY - cam.shelfDistance;
    } else {
      cam.baseY = phase == RacePhase.countdown ? targetY : cam.baseY + (targetY - cam.baseY) * math.min(1.0, dt * 12);
    }
    final lo = track.leftAt(cam.baseY) + 20;
    final hi = track.rightAt(cam.baseY) - 20;
    if (lo < hi) cam.baseX = cam.baseX.clamp(lo, hi);
    cam.baseH = cam.baseH.clamp(24.0, 420.0);
    // Inside a structure, stay under its roof (arches, cave ceilings): the
    // view must never sit inside rock.
    if (ride > 0) {
      final roof = math.min(track.ceilAt(cam.baseY), track.ceilAt(focusY - cam.back * 0.5)) - 28;
      if (cam.baseH > roof) cam.baseH = math.max(focusH + 18, roof);
    }
    // Never let rock come between the camera and the jet: walk the sight
    // line out from the jet; pull in quickly (never look through rock) and
    // ease back out, instead of snapping every frame.
    final sx = focusX, sy = focusY - 30, sh = focusH + 12;
    var clear = 1.0;
    for (var k = 1; k <= 8; k++) {
      final t = k / 8;
      if (track.solidAt(sx + (cam.baseX - sx) * t, sy + (cam.baseY - sy) * t, sh + (cam.baseH - sh) * t)) {
        clear = math.max(0.15, t - 0.18);
        break;
      }
    }
    // (A 0.25 s look-ahead was tried: it flags arches the ship is about to
    // fly through and pulls the camera in for nothing.)
    if (phase == RacePhase.countdown) {
      cam.pull = clear;
      cam.pullVel = 0;
    } else {
      // Critically damped spring: in fast (~0.25 s to settle) but with no
      // first-frame jump (exponential easing started at full speed and gave
      // a visible jerk on entering a canyon), out slowly.
      final w = clear < cam.pull ? 18.0 : 3.0;
      final h = math.min(dt, 1 / 30);
      cam.pullVel += (w * w * (clear - cam.pull) - 2 * w * cam.pullVel) * h;
      cam.pull = (cam.pull + cam.pullVel * h).clamp(0.15, 1.0);
    }
    cam.x = sx + (cam.baseX - sx) * cam.pull;
    cam.y = sy + (cam.baseY - sy) * cam.pull;
    cam.h = sh + (cam.baseH - sh) * cam.pull;
    // Camera banks gently with the jet (sells weight and speed) and rolls
    // with a banked road (helixes), like riding the track.
    final c = cam.curve;
    c.at(cam.y + 160);
    final bankRoll = _bankRoll + (1 - _bankRoll) * ride;
    cam.roll += (-g._viewBank(focus) * 0.22 + c.b * bankRoll - cam.roll) * math.min(1.0, dt * 4);
    // Yaw with the course ahead, pitch with its slope.
    c.at(cam.y + 120);
    var fx = c.tx, fz = c.tz;
    c.at(cam.y + 420);
    fx += c.tx;
    fz += c.tz;
    var target = math.atan2(fx, fz);
    // Ride camera: look at the racing line [_rideLook] ahead of the ship.
    var lookPitch = 0.0;
    if (ride > 0.01) {
      final (ax, ay, az) = _worldOf(cam.x, cam.y, cam.h);
      final ty = focusY + _rideLook;
      // Keep most of the hull's own offset from the line: a hull wide of
      // the line (ring hunting, dodging) otherwise has the view centred on
      // the spire between them.
      final off = focusX - track.lineXAt(focusY);
      final (bx, by, bz) = _worldOf(track.lineXAt(ty) + off * 0.7, ty, track.lineHAt(ty));
      final dx = bx - ax, dz = bz - az;
      final d = math.sqrt(dx * dx + dz * dz);
      var dh = math.atan2(dx, dz) - target;
      while (dh > math.pi) {
        dh -= math.pi * 2;
      }
      while (dh < -math.pi) {
        dh += math.pi * 2;
      }
      target += dh * ride;
      lookPitch = d > 1 ? (by - ay) / d : 0.0;
    }
    var dh = target - cam.heading;
    while (dh > math.pi) {
      dh -= math.pi * 2;
    }
    while (dh < -math.pi) {
      dh += math.pi * 2;
    }
    cam.heading += phase == RacePhase.countdown ? dh : dh * math.min(1.0, dt * 5);
    final slope = (c.elevation(cam.y + 520) - c.elevation(cam.y + 40)) / 480;
    var pt = slope * 0.85 - (phase == RacePhase.countdown ? 0.0 : 0.04);
    pt += (lookPitch - pt) * ride;
    cam.pitch += (pt - cam.pitch) * math.min(1.0, dt * 3);
    if(g._shelf!=null && phase==RacePhase.racing && cam.w>0){
      cam.prepare();
      if(cam.project(focusX,focusY,focusH)){
        final y=cam.py/cam.hgt;
        cam.pitch+=(y.clamp(0.68,0.72)-y)*cam.hgt/cam.focal;
        final x=cam.px/cam.w;
        cam.heading+=math.atan((x-x.clamp(0.405,0.595))*cam.w/cam.focal);
      }
    }

    for (var i = 0; i < _snowN; i++) {
      if (_snow[i * 3 + 1] < cam.y + Cam3D.nearPlane) {
        _snow[i * 3 + 1] += Cam3D.drawDist - 60;
        _snow[i * 3] = cam.x + (_snow[i * 3] - cam.x).clamp(-450.0, 450.0);
      }
    }
  }

  // -------------------------------------------------------------- render

  void render(Canvas canvas, double alpha) {
    final sim = g.sim;
    final t = sim.time;
    cam.prepare();
    _pal = ZonePalette.course(track.course, cam.y + 300);
    final pal = _pal;
    final near = Color.lerp(const Color(0xFFE6F6F2), pal.rim, 0.2)!;
    final far = pal.fog;
    _farColor = far.toARGB32();

    // ---- collect drawables
    _n = 0;
    final shelf=g._shelf;
    final y0 = cam.y + Cam3D.nearPlane;
    final y1 = cam.y + Cam3D.drawDist;
    bool inView(double y) => y > y0 - 40 && y < y1;
    void addLocal(double ly, int kind, int i) {
      final y = _near(ly);
      if (inView(y)) _add2(y, kind, i);
    }

    for (var i = 0; i < track.crystals.length; i++) {
      addLocal(track.crystals[i].y, kCrystal, i);
    }
    for (var i = 0; i < track.caches.length; i++) {
      addLocal(track.caches[i].y, kCache, i);
    }
    for (var i = 0; i < track.jellies.length; i++) {
      if (sim.jellyActive(i)) addLocal(track.jellies[i].yAt(t), kJelly, i);
    }
    for (var i = 0; i < track.urchins.length; i++) {
      addLocal(track.urchins[i].y, kUrchin, i);
    }
    for (var i = 0; i < track.reefs.length; i++) {
      addLocal(track.reefs[i].y, kKelp, i);
    }
    for (var i = 0; i < track.patrols.length; i++) {
      addLocal(track.patrols[i].yAt(t), kPatrol, i);
    }
    for (var i = 0; i < track.vents.length; i++) {
      addLocal(track.vents[i].y, kVent, i);
    }
    if (shelf == null) {
      for (var i = 0; i < track.rings.length; i++) {
        addLocal(track.rings[i].y, kRing, i);
      }
      for (var i = 0; i < track.gates.length; i++) {
        addLocal(track.gates[i].y, kGate, i);
      }
    }
    for (var i = 0; i < sim.orbs.length; i++) {
      if (sim.orbs[i].active && inView(sim.orbs[i].y)) _add2(sim.orbs[i].y, kOrb, i);
    }
    for (var i = 0; i < sim.drones.length; i++) {
      if (sim.drones[i].alive && inView(sim.drones[i].y)) _add2(sim.drones[i].y, kDrone, i);
    }
    for (var i = 0; i < sim.shots.length; i++) {
      if (sim.shots[i].active && inView(sim.shots[i].y)) _add2(sim.shots[i].y, kShot, i);
    }
    for (var i = 0; i < sim.spores.length; i++) {
      if (sim.spores[i].active && inView(sim.spores[i].y)) _add2(sim.spores[i].y, kSpore, i);
    }
    for (var i = 0; i < sim.anchors.length; i++) {
      if (sim.anchors[i].active && inView(sim.anchors[i].y)) _add2(sim.anchors[i].y, kAnchor, i);
    }
    for (var i = 0; i < sim.pulses.length; i++) {
      if (sim.pulses[i].active && inView(sim.pulses[i].y)) _add2(sim.pulses[i].y + 1, kPulse, i);
    }
    _a = alpha;
    // Auto-lock reticle: the rival your held attack power-up will hit.
    final me = sim.viewPilot;
    final held = me?.item;
    final lock = me == null || held == null || me.finished ? null : sim.lockTarget(me, held);
    _lockIdx = lock?.index ?? -1;
    _lockColor = held == null ? const Color(0xFFFFFFFF) : PowerUpFx.glow(held);
    _mfx.removeWhere((f) => g._clock - f.born > f.life);
    for (var i = 0; i < _mfx.length; i++) {
      final f = _mfx[i];
      final fy = f.follow >= 0 ? _ry(f.follow) : (f.to >= 0 ? _ry(f.to) : f.y);
      if (inView(fy)) _add2(fy + 2, kFx, i);
    }
    for (var i = 0; i < sim.racers.length; i++) {
      final r = sim.racers[i];
      if (r.eliminated) continue;
      final ry = g._viewY(r, alpha);
      if (inView(ry)) _add2(ry, kRacer, i);
    }
    for (var i = 0; i < g._creatures.length; i++) {
      final c = g._creatures[i];
      if (inView(c.y)) _add2(c.y, kCreature, i);
    }
    for (var i = 0; i < g._schools.length; i++) {
      addLocal(g._schools[i].y, kFish, i);
    }
    // Sunken-city colonnades restoring the ruined avenue (every 190 units).
    for (final p in track.course.pieces) {
      if (p.name != 'atlantean_ruins') continue;
      for (var v = 60.0, k = 0; v < p.length - 40; v += 190, k++) {
        addLocal(p.s0 + v, kColonnade, k);
      }
    }
    final gateY = _near(DescentTuning.startY);
    if (inView(gateY)) _add2(gateY, kStartGate, 0);
    if (shelf==null && inView(track.finishY)) _add2(track.finishY, kLantern, 0);
    if(shelf!=null){
      shelf.background(canvas, cam, g._clock, g._shelfLoad, track, sim.predators);
      shelf.currents(canvas,cam,track,g._clock,compact:g.adaptive && g.policy.level>=3);
      shelf.finishJets(canvas,cam,sim);
      for(final pass in track.passages) {
        addLocal(pass.y,kPassage,pass.index);
      }
      for(var i=0;i<track.rings.length;i++){
        addLocal(track.rings[i].y,kRing,i);
      }
      for(var i=0;i<sim.predators.length;i++){
        final jaw=sim.predators[i];
        if(jaw.active && jaw.y+555>cam.y+70 && jaw.y<y1) {
          _add2(jaw.y+72,kCreature,i);
        }
        if(jaw is ReefDragon && jaw.station>cam.y+70 && jaw.station<y1) {
          _add2(jaw.station,kDen,i);
        }
      }
      final visible=_pool.sublist(0,_n)..sort((a,b)=>b.key.compareTo(a.key));
      for(final d in visible){
        if(d.kind==kPassage){
          final p=track.passages[d.index];
          final key=d.y.roundToDouble();
          final mesh=shelf.passages.putIfAbsent(key,()=>_PassageMesh(p,key,cam.curve,track));
          mesh.draw(canvas,cam,shelf);
          continue;
        }
        if(d.kind==kStartGate){
          shelf.timing(canvas,cam,d.y,sim);
          continue;
        }
        if(d.kind==kRing){
          shelf.boostLine(canvas,cam,d.y,track.rings[d.index],g._focus().y,sim.time);
          continue;
        }
        if(shelf.environment(canvas,cam,d,sim))continue;
        if(d.kind==kCreature){
          shelf.predator(canvas,cam,track,sim.predators[d.index],sim.time,g._shelfLoad);
        }else if(d.kind==kDen){
          shelf.den(canvas,cam,track,sim.predators[d.index] as ReefDragon,sim.time,g._shelfLoad);
        }else{
          _drawObject(canvas,d,alpha,pal);
        }
      }
      _drawCables(canvas);
      if (g._shelfLoad < 0.8) _drawSnow(canvas);
      g.fx.renderProjected(canvas,cam);
      g._glow.flush(canvas);
      return;
    }
    // Set-piece mesh slices (this lap and the next).
    final ms = meshes;
    if (ms != null) {
      final lapBase = cam.y - track.local(cam.y);
      for (final cp in track.course.pieces) {
        final p = cp.index;
        if (p >= ms.pieces.length) continue;
        final mp = ms.pieces[p];
        for (final base in [lapBase + cp.s0, lapBase + cp.s0 + track.lapLength]) {
          for (var c = 0; c < mp.chunks.length; c++) {
            final ch = mp.chunks[c];
            final a = base + ch.v0, b = base + ch.v1;
            if (b < y0 - 60 || a > y1) continue;
            _add2(base + (ch.v0 + ch.v1) / 2, kChunk, p * 1000 + c, base);
          }
        }
      }
    }

    // Road structures: drawn rigidly, sorted by camera depth.
    _rigid.clear();
    var rigidSpan = false;
    {
      final lapBase = cam.y - track.local(cam.y);
      for (final cp in track.course.pieces) {
        if (!cp.rigid) continue;
        final sm = StructureMesh.cached(cp.name);
        if (sm == null) continue;
        for (final base in [lapBase + cp.s0 - track.lapLength, lapBase + cp.s0, lapBase + cp.s0 + track.lapLength]) {
          // The structure reaches well beyond its road (chute walls, lakes).
          if (base + cp.length < y0 - 2200 || base > y1 + 400) continue;
          rigidSpan = rigidSpan || (cam.y > base - 1200 && cam.y < base + cp.length + 600);
          final (ox, oy, oz, th) = cam.curve.anchor(base);
          final c = math.cos(th), sn = math.sin(th);
          final pi = _rigid.length;
          _rigid.add((sm, ox, oy, oz, c, sn));
          for (var k = 0; k < sm.chunks.length; k++) {
            final ch = sm.chunks[k];
            final wx = ox + ch.cx * c + ch.cz * sn;
            final wz = oz - ch.cx * sn + ch.cz * c;
            final d = cam.depthWorld(wx, wz);
            if (d + ch.radius < Cam3D.nearPlane || d - ch.radius > Cam3D.drawDist) continue;
            // Off-screen sideways (generous: the radius covers the chunk).
            final side = (wx - cam.camWX) * cam.rightX + (wz - cam.camWZ) * cam.rightZ;
            if (side.abs() - ch.radius > math.max(d, 1.0) * 1.3) continue;
            if (_n >= _pool.length) break;
            final dr = _pool[_n++];
            // Far cave walls go behind everything (their chunks are huge
            // and a centre depth sorted them over the road).
            final back = sm.mats[ch.mat].backdrop ? 1e6 : 0.0;
            dr
              ..y = cam.y + d
              ..key = cam.y + d + back
              ..kind = kRigid
              ..index = pi * 10000 + k
              ..base = ch.radius
              ..lo = double.negativeInfinity
              ..hi = double.infinity;
          }
        }
      }
    }
    if (rigidSpan) {
      // Everything else near the structure sorts by its camera depth too
      // (ships by their own position, not the road centre).
      _shipDepth.clear();
      for (var i = 0; i < _n; i++) {
        final d = _pool[i];
        if (d.kind == kRigid) continue;
        if (d.kind == kRacer) {
          final r = sim.racers[d.index];
          final rx = g._viewX(r, alpha);
          final rh = g._viewH(r, alpha);
          if (cam.project(rx, d.y, rh)) {
            d.key = cam.y + cam.dz;
            _shipDepth.add(cam.dz);
          }
          continue;
        }
        if (cam.project(TrenchTrack.center, d.y, 70)) d.key = cam.y + cam.dz;
      }
      // A structure chunk that reaches from behind a ship to in front of it
      // is split at that ship's depth: drawn whole, its far wall covered the
      // ship on curves (ships looked like they flew through walls) or its
      // near part was hidden behind the ship.
      if (_shipDepth.isNotEmpty) {
        _shipDepth.sort();
        final n0 = _n;
        for (var i = 0; i < n0; i++) {
          final d = _pool[i];
          if (d.kind != kRigid) continue;
          final cd = d.key - cam.y, rad = d.base;
          final sm = _rigid[d.index ~/ 10000].$1;
          if (sm.mats[sm.chunks[d.index % 10000].mat].backdrop) continue;
          var lo = double.negativeInfinity;
          var first = true;
          for (final sd in _shipDepth) {
            if (sd <= cd - rad || sd >= cd + rad) continue;
            if (first) {
              // This drawable becomes the nearest slice.
              d
                ..hi = sd
                ..key = cam.y + sd - 0.01;
              first = false;
            } else {
              if (_n >= _pool.length) break;
              final e = _pool[_n++];
              e
                ..y = d.y
                ..kind = kRigid
                ..index = d.index
                ..base = rad
                ..lo = lo
                ..hi = sd
                ..key = cam.y + lo + 0.01;
            }
            lo = sd;
          }
          if (!first && _n < _pool.length) {
            final e = _pool[_n++];
            e
              ..y = d.y
              ..kind = kRigid
              ..index = d.index
              ..base = rad
              ..lo = lo
              ..hi = double.infinity
              ..key = cam.y + lo + 0.01;
          }
        }
      }
    }

    final list = _pool.sublist(0, _n)..sort((a, b) => b.key.compareTo(a.key));
    final water = OceanWater.instance;
    if (water != null) {
      // v3 master ocean water: Snell's window, god rays, depth veils behind
      // the world (rock in front covers them).
      _waterDraw(canvas, water, const {'back'});
      try {
        water.prepareFloor(cam,
            camY: cam.y,
            centerX: TrenchTrack.center,
            time: g._clock,
            preset: waterPreset,
            drawDist: Cam3D.drawDist,
            floorAt: track.floorAt,
            fogDist: Cam3D.drawDist * 0.8);
      } catch (_) {
        OceanWater.enabled = false;
      }
    } else {
      _drawSurface(canvas, y0, y1);
    }

    // ---- road slabs far → near, interleaving objects
    var oi = 0;
    var yf = y1;
    while (yf > y0) {
      final dzf = yf - cam.y;
      final len = dzf > 1200 ? 120.0 : (dzf > 450 ? 60.0 : 30.0);
      final yn = math.max(y0, yf - len);
      final pc = track.course.pieceAt((yn + yf) / 2);
      // A road structure brings its own road and surroundings: no seabed,
      // except under the ones authored to stand on the seabed.
      final ground = pc != null && pc.rigid ? _groundUnder[pc.name] : null;
      if (ground != null) {
        _slab(canvas, yn, yf, near, far, pal, piece: true, floorH: ground);
      } else if (pc == null || !pc.rigid) {
        _slab(canvas, yn, yf, near, far, pal, piece: pc != null);
        // Caustic light on this stretch of seabed, under what stands on it.
        // (Only where it can be seen: fog hides it further out.)
        if (water != null && OceanWater.enabled && dzf < 1400) water.drawFloor(canvas, yn, yf);
      }
      while (oi < list.length && list[oi].key >= yn) {
        _drawObject(canvas, list[oi], alpha, pal);
        oi++;
      }
      yf = yn;
    }
    while (oi < list.length) {
      _drawObject(canvas, list[oi], alpha, pal);
      oi++;
    }

    _floorEffects(canvas);
    if (water != null) {
      // Marine snow + rising bubbles in front of everything.
      _waterDraw(canvas, water, const {'front'});
      g._bubbles.render(canvas, cam);
    } else {
      g._bubbles.render(canvas, cam);
      _drawSnow(canvas);
    }
    g.fx.renderProjected(canvas, cam);
    g._glow.flush(canvas);
  }

  /// Biome water preset at the camera, blended across section seams.
  WaterPreset get waterPreset {
    WaterPreset of(Biome b) => b == Biome.volcanic ? WaterPreset.volcanic : WaterPreset.tiers[switch (b) {
          Biome.sunlit => 0,
          Biome.ruins => 2,
          Biome.chasm => 4,
          Biome.mining => 1,
          Biome.kelp => 6,
          Biome.volcanic => 1,
          Biome.spires => 2,
          Biome.frost => 3,
          Biome.graveyard => 4,
          Biome.midnight => 5,
          Biome.tanglewood => 6,
          Biome.magma => 7,
        }];
    final course = track.course;
    final y = cam.y + 300;
    final here = course.sectionAt(y);
    final ahead = course.sectionAt(y + 600);
    final a = of(here.biome), b = of(ahead.biome);
    if (identical(a, b)) return a;
    final t = (1 - (here.s1 - course.wrap(y)) / 600).clamp(0.0, 1.0);
    return WaterPreset.lerp(a, b, t);
  }

  void _waterDraw(Canvas canvas, OceanWater water, Set<String> groups) {
    try {
      _waterDrawUnsafe(canvas, water, groups);
    } catch (e) {
      // Never let the atmosphere take the race down: fall back to the
      // classic water for the rest of the session.
      OceanWater.enabled = false;
    }
  }

  void _waterDrawUnsafe(Canvas canvas, OceanWater water, Set<String> groups) {
    water.draw(
      canvas,
      cam,
      camY: cam.y,
      centerX: TrenchTrack.center,
      time: g._clock,
      preset: waterPreset,
      groups: groups,
      drawDist: Cam3D.drawDist,
      floorAt: track.floorAt,
      fogDist: Cam3D.drawDist * 0.8,
    );
  }

  /// A stretch of water road: rippled sand lane, sloping reef berms, and the
  /// open seabed beyond them fading into the blue.
  /// Structures authored to sit on a seabed (no ground of their own):
  /// floor height under the road.
  static const Map<String, double> _groundUnder = {'ruins_avenue': -72};

  void _slab(Canvas canvas, double yn, double yf, Color near, Color far, ZonePalette pal,
      {bool piece = false, double floorH = -34}) {
    final dzn = yn - cam.y;
    final dzf = yf - cam.y;
    final ln = track.leftAt(yn), lf = track.leftAt(yf);
    final rn = track.rightAt(yn), rf = track.rightAt(yf);
    final sandN = Color.lerp(pal.seabed, pal.rim, 0.12)!;
    final cnF = _fogColor(sandN, far, dzn);
    final cfF = _fogColor(sandN, far, dzf);
    final bankN = Color.lerp(pal.bank, pal.rim, 0.25)!;
    final cnB = _fogColor(bankN, far, dzn);
    final cfB = _fogColor(bankN, far, dzf);
    final outerN = _fogColor(Color.lerp(sandN, far, 0.35)!, far, dzn + 500);
    final outerF = _fogColor(Color.lerp(sandN, far, 0.35)!, far, dzf + 500);
    const ss = _sandScale;
    const ts = _texScale;

    if (piece) {
      // Under a set piece: one wide seabed so gaps never show the void.
      final xa = TrenchTrack.center - 1300, xb = TrenchTrack.center + 1300;
      _quad(xa, yn, floorH, xa * ss, yn * ss, cnF, xb, yn, floorH, xb * ss, yn * ss, cnF, xb, yf, floorH, xb * ss, yf * ss, cfF,
          xa, yf, floorH, xa * ss, yf * ss, cfF);
      _flushGeometry(canvas, _sandPaint);
      _caustics(canvas, xa, xb, yn, yf, floorH);
      return;
    }
    // Sand lane (4 strips keep the texture perspective tidy).
    for (var k = 0; k < 4; k++) {
      final a0 = k / 4, a1 = (k + 1) / 4;
      final xn0 = ln + (rn - ln) * a0, xn1 = ln + (rn - ln) * a1;
      final xf0 = lf + (rf - lf) * a0, xf1 = lf + (rf - lf) * a1;
      _quad(xn0, yn, 0, xn0 * ss, yn * ss, cnF, xn1, yn, 0, xn1 * ss, yn * ss, cnF, xf1, yf, 0, xf1 * ss, yf * ss, cfF, xf0, yf, 0, xf0 * ss, yf * ss, cfF);
    }
    // Open seabed beyond the berms.
    _quad(ln - 1100, yn, 46, (ln - 1100) * ss, yn * ss, outerN, ln - 150, yn, 46, (ln - 150) * ss, yn * ss, outerN, lf - 150, yf, 46, (lf - 150) * ss, yf * ss, outerF, lf - 1100, yf, 46, (lf - 1100) * ss, yf * ss, outerF);
    _quad(rn + 150, yn, 46, (rn + 150) * ss, yn * ss, outerN, rn + 1100, yn, 46, (rn + 1100) * ss, yn * ss, outerN, rf + 1100, yf, 46, (rf + 1100) * ss, yf * ss, outerF, rf + 150, yf, 46, (rf + 150) * ss, yf * ss, outerF);
    _flushGeometry(canvas, _sandPaint);
    _caustics(canvas, ln - 600, rn + 600, yn, yf, 0, lf - 600, rf + 600);

    // Natural reef walls: an irregular rocky slope off each lane edge, and
    // towering outcrops further out that fade into the blue.
    for (final side in const [-1.0, 1.0]) {
      final en = side < 0 ? ln : rn, ef = side < 0 ? lf : rf;
      final hn = _reefH(yn, side), hf = _reefH(yf, side);
      final wn = _reefW(yn, side), wf = _reefW(yf, side);
      final cn = en + side * wn, cf = ef + side * wf;
      final crestN = _fogColor(Color.lerp(bankN, const Color(0xFFFFFFFF), 0.12)!, far, dzn);
      final crestF = _fogColor(Color.lerp(bankN, const Color(0xFFFFFFFF), 0.12)!, far, dzf);
      final footN = _fogColor(Color.lerp(bankN, const Color(0xFF203040), 0.35)!, far, dzn);
      final footF = _fogColor(Color.lerp(bankN, const Color(0xFF203040), 0.35)!, far, dzf);
      // Lower slope (two bands so the profile bulges like real rock).
      final mn = en + side * wn * 0.45, mf = ef + side * wf * 0.45;
      final mhn = hn * 0.62, mhf = hf * 0.62;
      _quad(en, yn, 0, yn * ts, 0, footN, mn, yn, mhn, yn * ts, mhn * ts, cnB, mf, yf, mhf, yf * ts, mhf * ts, cfB, ef, yf, 0, yf * ts, 0, footF);
      _quad(mn, yn, mhn, yn * ts, mhn * ts, cnB, cn, yn, hn, yn * ts, hn * ts, crestN, cf, yf, hf, yf * ts, hf * ts, crestF, mf, yf, mhf, yf * ts, mhf * ts, cfB);
      // Back slope down to the shelf.
      final on = cn + side * 90, of = cf + side * 90;
      _quad(cn, yn, hn, yn * ts, hn * ts, crestN, on, yn, 40, yn * ts, (hn + 120) * ts, outerN, of, yf, 40, yf * ts, (hf + 120) * ts, outerF, cf, yf, hf, yf * ts, hf * ts, crestF);
      // Distant outcrops: tall reef towers rising out of the fog.
      final tn = _towerH(yn, side), tf = _towerH(yf, side);
      if (tn > 60 || tf > 60) {
        final bx = side < 0 ? ln : rn;
        final xn0 = bx + side * 330, xn1 = bx + side * 470;
        final bxf = side < 0 ? lf : rf;
        final xf0 = bxf + side * 330, xf1 = bxf + side * 470;
        final tcn = _fogColor(Color.lerp(bankN, far, 0.25)!, far, dzn + 300);
        final tcf = _fogColor(Color.lerp(bankN, far, 0.25)!, far, dzf + 300);
        _quad(xn0, yn, 30, yn * ts, 30 * ts, tcn, xn0, yn, 30 + tn, yn * ts, (30 + tn) * ts, tcn, xf0, yf, 30 + tf, yf * ts, (30 + tf) * ts, tcf, xf0, yf, 30, yf * ts, 30 * ts, tcf);
        _quad(xn0, yn, 30 + tn, xn0 * ts, yn * ts, tcn, xn1, yn, 30 + tn * 0.8, xn1 * ts, yn * ts, tcn, xf1, yf, 30 + tf * 0.8, xf1 * ts, yf * ts, tcf, xf0, yf, 30 + tf, xf0 * ts, yf * ts, tcf);
      }
    }
    _flushGeometry(canvas, _rockPaint);

    // Bioluminescent specks on the berm crests.
    final i0 = (yn / TrenchTrack.rowStep).floor();
    final i1 = (yf / TrenchTrack.rowStep).floor();
    for (var i = i0; i <= i1; i++) {
      for (var k = 0; k < 2; k++) {
        final hsh = hash01(i * 2 + k, 31);
        if (hsh > 0.16) continue;
        final y = i * TrenchTrack.rowStep + hash01(k, i) * TrenchTrack.rowStep;
        final sd = k == 0 ? -1.0 : 1.0;
        final side = (k == 0 ? track.leftAt(y) : track.rightAt(y)) + sd * _reefW(y, sd) * 0.6;
        if (!cam.project(side, y, _reefH(y, sd) * 0.7 + hash01(i, k + 9) * 20)) continue;
        final s = (2.5 + hsh * 14) * cam.ps;
        if (s < 0.5) continue;
        g._glow.add(cam.px, cam.py, s * 2.4, pal.lichen.withValues(alpha: 0.55));
      }
    }
    g._glow.flush(canvas);
  }

  /// How sunlit the water is here (caustics, surface, shafts).
  double _sunK(double y) {
    final (a, b, t) = track.course.biomeAt(y);
    double k(Biome x) => switch (x) {
      Biome.sunlit => 1.0,
      Biome.chasm => 0.8,
      Biome.kelp => 0.7,
      Biome.ruins => 0.45,
      Biome.mining => 0.18,
      Biome.spires => 0.9,
      Biome.frost => 0.8,
      Biome.graveyard => 0.6,
      Biome.volcanic => 0.12,
      Biome.tanglewood => 0.3,
      Biome.magma => 0.15,
      Biome.midnight => 0.05,
    };
    return k(a) + (k(b) - k(a)) * t;
  }

  /// Dancing sunlight on the floor: two caustic layers drifting against each
  /// other, added on top of the sand.
  void _caustics(Canvas canvas, double xa, double xb, double yn, double yf, double h, [double? xaf, double? xbf]) {
    final sun = _sunK(yn);
    if (sun < 0.05) return;
    final dzn = yn - cam.y, dzf = yf - cam.y;
    final fn = (1 - (dzn / 1500).clamp(0.0, 1.0)) * sun;
    final ff = (1 - (dzf / 1500).clamp(0.0, 1.0)) * sun;
    if (fn <= 0.01 && ff <= 0.01) return;
    final t = g._clock;
    final xa2 = xaf ?? xa, xb2 = xbf ?? xb;
    for (var layer = 0; layer < 2; layer++) {
      final sc = layer == 0 ? 0.9 : 1.35;
      final ox = layer == 0 ? t * 22 : -t * 17;
      final oy = layer == 0 ? t * 15 : t * 26;
      final an = ((layer == 0 ? 0.30 : 0.22) * fn * 255).round();
      final af = ((layer == 0 ? 0.30 : 0.22) * ff * 255).round();
      final cn = (an << 24) | 0xC8FAFF;
      final cf = (af << 24) | 0xC8FAFF;
      _quad(xa, yn, h + 1, xa * sc + ox, yn * sc + oy, cn, xb, yn, h + 1, xb * sc + ox, yn * sc + oy, cn, xb2, yf, h + 1, xb2 * sc + ox, yf * sc + oy, cf, xa2, yf, h + 1, xa2 * sc + ox, yf * sc + oy, cf);
    }
    _flushGeometry(canvas, _causticPaint);
  }

  /// The shimmering underside of the sea surface, seen overhead in the
  /// shallows (Snell's window light).
  void _drawSurface(Canvas canvas, double y0, double y1) {
    final sun = _sunK(cam.y + 400);
    final depth = -track.course.elevation(cam.y);
    final k = sun * (1 - (depth / 1300).clamp(0.0, 1.0));
    if (k < 0.06) return;
    const sea = 720.0;
    final t = g._clock;
    const rows = 7;
    for (var r = rows - 1; r >= 0; r--) {
      final ya = y0 + (y1 - y0) * (r / rows) * (r / rows);
      final yb = y0 + (y1 - y0) * ((r + 1) / rows) * ((r + 1) / rows);
      final ha = sea - track.course.elevation(ya), hb = sea - track.course.elevation(yb);
      final fa = (1 - (ya - cam.y) / Cam3D.drawDist).clamp(0.0, 1.0);
      final fb = (1 - (yb - cam.y) / Cam3D.drawDist).clamp(0.0, 1.0);
      final ca = ((0.55 * k * fa) * 255).round() << 24 | 0xBFF6FF;
      final cb = ((0.55 * k * fb) * 255).round() << 24 | 0xBFF6FF;
      final xa = cam.x - 2200, xb = cam.x + 2200;
      const sc = 0.45;
      final ox = t * 30, oy = t * 18;
      _quad(xa, ya, ha, xa * sc + ox, ya * sc + oy, ca, xb, ya, ha, xb * sc + ox, ya * sc + oy, ca, xb, yb, hb, xb * sc + ox, yb * sc + oy, cb, xa, yb, hb, xa * sc + ox, yb * sc + oy, cb);
    }
    _flushGeometry(canvas, _causticPaint);
  }

  /// A school of fish: dark slivers circling, scattering as jets pass.
  void _drawSchool(Canvas canvas, _FishSchool sc, double y) {
    if (y - cam.y > 1700) return;
    final t = g._clock;
    final spread = 1 + sc.scatter * 2.4;
    final pal = _pal;
    final body = Color.lerp(const Color(0xFF0E2A36), pal.fog, 0.25)!;
    for (var i = 0; i < 18; i++) {
      final ph = hash01(sc.seed, i) * 6.28;
      final r = (40 + (i % 5) * 14) * spread;
      final sp = 0.9 + hash01(i, sc.seed + 3) * 0.6 + sc.scatter * 1.5;
      final a = ph + t * sp;
      final cx = sc.x + math.sin(t * 0.3 + sc.seed) * 70;
      final fx = cx + math.cos(a) * r;
      final fy = y + math.sin(a) * r * 0.7;
      final fh = sc.h + math.sin(a * 2 + ph) * r * 0.25 + (i % 3) * 10;
      // Heading tangent to the circle.
      final hx = -math.sin(a), hy = math.cos(a) * 0.7;
      if (!cam.project(fx, fy, fh)) continue;
      final px = cam.px, py = cam.py, s = cam.ps;
      if (s * 14 < 0.8) continue;
      if (!cam.project(fx + hx * 9, fy + hy * 9, fh)) continue;
      final qx = cam.px, qy = cam.py;
      final flash = math.sin(a * 3 + ph) > 0.85;
      if(g._shelf!=null){
        if(fy-cam.y<165)continue;
        final len=(qx-px).abs()+s*2.4;
        final dx=(qx>px?1:-1)*len;
        final h=s*1.9;
        _fill..shader=null..color=flash?const Color(0x8899dbdf):const Color(0xb3073446);
        _path..reset()..moveTo(px+dx,py)..quadraticBezierTo(px,py-h*1.8,px-dx*0.5,py)
          ..quadraticBezierTo(px,py+h*1.65,px+dx,py)
          ..moveTo(px-dx*0.4,py)..lineTo(px-dx*0.95,py-h)..lineTo(px-dx*0.9,py+h)..close();
        canvas.drawPath(_path,_fill);
        continue;
      }
      _stroke
        ..strokeWidth = math.max(1.0, 4.2 * s)
        ..strokeCap = StrokeCap.round
        ..blendMode = BlendMode.srcOver
        ..color = flash ? const Color(0xCCE8FBFF) : body.withValues(alpha: 0.85);
      canvas.drawLine(Offset(px, py), Offset(qx, qy), _stroke);
      // Tail fin.
      _stroke.strokeWidth = math.max(0.8, 2.4 * s);
      canvas.drawLine(Offset(px, py), Offset(px - (qx - px) * 0.45 + (qy - py) * 0.3, py - (qy - py) * 0.45 - (qx - px) * 0.3), _stroke);
    }
  }

  /// A pair of fluted temple columns on both sides of the avenue; every
  /// third pair carries a lintel across the course like a gateway.
  void _drawColonnade(Canvas cv, double y, int k) {
    canvas = cv;
    final dz = y - cam.y;
    if (dz < 80) return;
    final stone = Color.lerp(const Color(0xFFB8C2C4), _pal.rim, 0.12)!;
    final l = track.leftAt(y) - 46, r = track.rightAt(y) + 46;
    const cw = 22.0, top = 330.0;
    final gateway = k % 3 == 0;
    for (final cx in [l, r]) {
      _box(cx - cw * 1.5, cx + cw * 1.5, y - cw * 1.5, y + cw * 1.5, 0, 24, stone, dz); // plinth
      _box(cx - cw, cx + cw, y - cw, y + cw, 24, top - 26, stone, dz); // shaft
      _box(cx - cw * 1.4, cx + cw * 1.4, y - cw * 1.4, y + cw * 1.4, top - 26, top, stone, dz); // capital
    }
    if (gateway) {
      _box(l - cw * 1.4, r + cw * 1.4, y - cw * 1.2, y + cw * 1.2, top, top + 34, stone, dz);
    }
    _flushGeometry(cv, _rockPaint);
    if (gateway) {
      final pulse = 0.6 + 0.4 * math.sin(g._clock * 2 + k);
      _seam(l + cw, y - cw * 1.2 - 1, top - 2, r - cw, y - cw * 1.2 - 1, top - 2, const Color(0xFF7DF9FF), 0.55 * pulse);
    }
  }

  /// Smooth value noise along the course (deterministic, render only).
  static double _noise(double s, double scale, int seed) {
    final f = s / scale;
    final i = f.floor();
    final t = f - i;
    final a = hash01(i, seed), b = hash01(i + 1, seed);
    final e = t * t * (3 - 2 * t);
    return a + (b - a) * e;
  }

  double _reefH(double y, double side) {
    final k = side < 0 ? 11 : 23;
    return 55 + 120 * _noise(y, 210, k) + 45 * _noise(y, 70, k + 1);
  }

  double _reefW(double y, double side) {
    final k = side < 0 ? 31 : 47;
    return 70 + 70 * _noise(y, 160, k);
  }

  double _towerH(double y, double side) {
    final k = side < 0 ? 53 : 71;
    final n = _noise(y, 420, k);
    return n < 0.45 ? 0 : (n - 0.45) * 1100 + 90 * _noise(y, 90, k + 2);
  }

  // ------------------------------------------------------ set-piece meshes

  void _drawChunk(Canvas canvas, int code, double base) {
    final ms = meshes!;
    final mp = ms.pieces[code ~/ 1000];
    final ch = mp.chunks[code % 1000];
    final n = ch.u.length;
    final nt = ch.tri.length ~/ 3;
    final cs = _cs..ensure(n, nt);
    final far = _farColor;
    final fr = (far >> 16) & 255, fgc = (far >> 8) & 255, fb = far & 255;
    const center = TrenchTrack.center;
    for (var i = 0; i < n; i++) {
      if (!cam.project(center + ch.u[i], base + ch.v[i], ch.w[i])) {
        cs.ok[i] = 0;
        continue;
      }
      cs.ok[i] = 1;
      cs.pos[i * 2] = cam.px;
      cs.pos[i * 2 + 1] = cam.py;
      final z = cam.dz;
      cs.dz[i] = z;
      var f = math.pow((z / Cam3D.drawDist).clamp(0.0, 1.0), 0.8).toDouble() * 0.92;
      if (ch.emissive[i] != 0) f *= 0.4;
      final c = ch.rgb[i];
      final r = ((c >> 16) & 255) + (fr - ((c >> 16) & 255)) * f;
      final gg = ((c >> 8) & 255) + (fgc - ((c >> 8) & 255)) * f;
      final b = (c & 255) + (fb - (c & 255)) * f;
      cs.col[i] = 0xFF000000 | (r.round() << 16) | (gg.round() << 8) | b.round();
    }
    // Painter's order inside the slice (bucket sort, far first).
    var m = 0;
    var dMin = double.infinity, dMax = 0.0;
    for (var k = 0; k < nt; k++) {
      final a = ch.tri[k * 3], b = ch.tri[k * 3 + 1], c = ch.tri[k * 3 + 2];
      if (cs.ok[a] == 0 || cs.ok[b] == 0 || cs.ok[c] == 0) continue;
      if (cs.dz[a] < 36 || cs.dz[b] < 36 || cs.dz[c] < 36) continue;
      final d = cs.dz[a] + cs.dz[b] + cs.dz[c];
      cs.triD[m] = d;
      cs.triI[m] = k;
      if (d < dMin) dMin = d;
      if (d > dMax) dMax = d;
      m++;
    }
    if (m == 0) return;
    final counts = cs.counts..fillRange(0, 65, 0);
    final range = math.max(1e-6, dMax - dMin);
    for (var i = 0; i < m; i++) {
      final bk = ((dMax - cs.triD[i]) / range * 63).floor().clamp(0, 63);
      cs.bkt[i] = bk;
      counts[bk + 1]++;
    }
    for (var i = 1; i < 65; i++) {
      counts[i] += counts[i - 1];
    }
    for (var i = 0; i < m; i++) {
      final slot = counts[cs.bkt[i]]++;
      final k = cs.triI[i];
      cs.idx[slot * 3] = ch.tri[k * 3];
      cs.idx[slot * 3 + 1] = ch.tri[k * 3 + 1];
      cs.idx[slot * 3 + 2] = ch.tri[k * 3 + 2];
    }
    final verts = ui.Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(cs.pos, 0, n * 2),
      textureCoordinates: ch.uv,
      colors: Int32List.sublistView(cs.col, 0, n),
      indices: Uint16List.sublistView(cs.idx, 0, m * 3),
    );
    canvas.drawVertices(verts, BlendMode.modulate, _detailPaint);
    verts.dispose();
  }

  /// How much the camera rolls with a banked road (1 = level with it).
  static const double _bankRoll = 0.3;

  // Ride camera inside road structures (see updateCamera).
  double _ride = 0;

  static const double _rideLift = 70;
  static const double _rideBack = 110;
  static const double _rideLook = 650;

  /// World position of a track point (u = x - centre, course s = y, h).
  (double, double, double) _worldOf(double x, double y, double h) {
    final c = cam.curve..at(y);
    final u = x - TrenchTrack.center;
    final ub = u * c.cb - h * c.sb;
    return (c.wx + c.tz * ub, c.e + u * c.sb + h * c.cb, c.wz - c.tx * ub);
  }

  final Map<int, Paint> _rigidPaint = {};

  /// One slice of a road structure, placed rigidly in world space.
  final List<double> _shipDepth = [];

  void _drawRigid(Canvas canvas, int code, [double lo = double.negativeInfinity, double hi = double.infinity]) {
    final (sm, ox, oy, oz, rc, rs) = _rigid[code ~/ 10000];
    final ch = sm.chunks[code % 10000];
    final mat = sm.mats[ch.mat];
    final n = ch.x.length;
    final nt = ch.tri.length ~/ 3;
    // Room for triangles clipped at the near plane (each adds at most two
    // vertices and one triangle).
    final cap = math.min(65535, n * 2 + 64);
    final cs = _cs..ensure(cap, nt * 2 + 64);
    final far = _farColor;
    final fr = (far >> 16) & 255, fgc = (far >> 8) & 255, fb = far & 255;
    final cwx = cam.camWX, cwy = cam.camWY, cwz = cam.camWZ;
    final fx = cam.fwdX, fz = cam.fwdZ, rx = cam.rightX, rz = cam.rightZ;
    final focal = cam.focal, ccx = cam.cx, hz = cam.horizon, pitch = cam.pitch;
    final shx = cam.shakeX, shy = cam.shakeY;
    final mc = mat.color;
    final mr = (mc >> 16) & 255, mg = (mc >> 8) & 255, mb = mc & 255;
    final textured = mat.image != null;
    final add = mat.additive;
    final oneSided = mat.oneSided;
    final br = textured ? 255 : mr, bg = textured ? 255 : mg, bb = textured ? 255 : mb;
    const nearD = Cam3D.nearPlane;
    var behind = 0;
    for (var i = 0; i < n; i++) {
      final lx = ch.x[i], lz = ch.z[i];
      final dx = ox + lx * rc + lz * rs - cwx;
      final dzz = oz - lx * rs + lz * rc - cwz;
      final d = dx * fx + dzz * fz;
      final vxx = dx * rx + dzz * rz, vyy = oy + ch.y[i] - cwy;
      cs.vx[i] = vxx;
      cs.vy[i] = vyy;
      cs.dz[i] = d;
      if (d < nearD) {
        cs.ok[i] = 0;
        behind++;
      } else {
        cs.ok[i] = 1;
        final ps = focal / d;
        cs.pos[i * 2] = ccx + vxx * ps + shx;
        cs.pos[i * 2 + 1] = hz - (vyy - d * pitch) * ps + shy;
      }
      final dd = math.max(d, nearD);
      var f = math.pow((dd / Cam3D.drawDist).clamp(0.0, 1.0), 0.8).toDouble() * 0.92;
      if (add) {
        // Light adds up: fade out with distance instead of tinting, and
        // right in front of the lens (a sheet of fire filling the screen).
        final a = mat.alpha * 0.5 * (1 - f) * ((dd - 90) / 520).clamp(0.0, 1.0);
        cs.col[i] = 0xFF000000 | ((br * a).round() << 16) | ((bg * a).round() << 8) | (bb * a).round();
        continue;
      }
      if (mat.emissive) f *= 0.45;
      final l = ch.light[i] / 200;
      final r0 = math.min(255.0, br * l), g0 = math.min(255.0, bg * l), b0 = math.min(255.0, bb * l);
      final r = r0 + (fr - r0) * f;
      final gg = g0 + (fgc - g0) * f;
      final b = b0 + (fb - b0) * f;
      cs.col[i] = 0xFF000000 | (r.round() << 16) | (gg.round() << 8) | b.round();
    }
    // Triangles crossing the near plane are clipped there (dropping them
    // left jagged holes in rock right in front of the camera).
    final uvs = ch.uv;
    final clipUv = textured && behind > 0;
    if (clipUv) cs.uv.setRange(0, n * 2, uvs);
    var nv = n;
    // New vertex on edge a→b where it crosses the near plane.
    int cut(int a, int b) {
      final da = cs.dz[a], db = cs.dz[b];
      final t = (nearD - da) / (db - da);
      final x = cs.vx[a] + (cs.vx[b] - cs.vx[a]) * t;
      final y = cs.vy[a] + (cs.vy[b] - cs.vy[a]) * t;
      final i = nv++;
      final ps = focal / nearD;
      cs.pos[i * 2] = ccx + x * ps + shx;
      cs.pos[i * 2 + 1] = hz - (y - nearD * pitch) * ps + shy;
      cs.dz[i] = nearD;
      final ca = cs.col[a], cb = cs.col[b];
      int ch8(int sh) {
        final va = (ca >> sh) & 255, vb = (cb >> sh) & 255;
        return (va + (vb - va) * t).round() & 255;
      }
      cs.col[i] = 0xFF000000 | (ch8(16) << 16) | (ch8(8) << 8) | ch8(0);
      if (clipUv) {
        cs.uv[i * 2] = cs.uv[a * 2] + (cs.uv[b * 2] - cs.uv[a * 2]) * t;
        cs.uv[i * 2 + 1] = cs.uv[a * 2 + 1] + (cs.uv[b * 2 + 1] - cs.uv[a * 2 + 1]) * t;
      }
      return i;
    }

    // Painter's order inside the slice (bucket sort, far first). Triangles
    // are listed as (index into tri buffer) with clipped ones appended to
    // a side index list.
    var m = 0;
    var dMin = double.infinity, dMax = 0.0;
    final extra = cs.idx; // reused below; clipped triangles go after nt*3
    var ne = 0; // clipped triangle count
    final eBase = nt * 3;
    for (var k = 0; k < nt; k++) {
      final a = ch.tri[k * 3], b = ch.tri[k * 3 + 1], c = ch.tri[k * 3 + 2];
      final oa = cs.ok[a], ob = cs.ok[b], oc = cs.ok[c];
      final ins = oa + ob + oc;
      if (ins == 0) continue;
      if (oneSided) {
        // Camera-space face normal (right, up, forward): facing the lens
        // when it points back toward the camera at the origin.
        final ax = cs.vx[a], ay = cs.vy[a], az = cs.dz[a];
        final ex = cs.vx[b] - ax, ey = cs.vy[b] - ay, ez = cs.dz[b] - az;
        final fx2 = cs.vx[c] - ax, fy2 = cs.vy[c] - ay, fz2 = cs.dz[c] - az;
        final nx = ey * fz2 - ez * fy2, ny = ez * fx2 - ex * fz2, nz = ex * fy2 - ey * fx2;
        if (nx * ax + ny * ay + nz * az >= 0) continue;
      }
      final sliced = lo != double.negativeInfinity || hi != double.infinity;
      if (sliced) {
        final da = (math.max(cs.dz[a], nearD) + math.max(cs.dz[b], nearD) + math.max(cs.dz[c], nearD)) / 3;
        if (da < lo || da >= hi) continue;
      }
      if (ins == 3) {
        final d = cs.dz[a] + cs.dz[b] + cs.dz[c];
        cs.triD[m] = d;
        cs.triI[m] = k;
        if (d < dMin) dMin = d;
        if (d > dMax) dMax = d;
        m++;
        continue;
      }
      if (nv + 2 > cap || eBase + (ne + 2) * 3 > extra.length) continue;
      // Rotate so the odd vertex (alone on its side) comes first.
      int p0, p1, p2;
      if (ins == 1) {
        (p0, p1, p2) = oa == 1 ? (a, b, c) : (ob == 1 ? (b, c, a) : (c, a, b));
        final q1 = cut(p0, p1), q2 = cut(p0, p2);
        final s = eBase + ne * 3;
        extra[s] = p0;
        extra[s + 1] = q1;
        extra[s + 2] = q2;
        final d = cs.dz[p0] + 2 * nearD;
        cs.triD[m] = d;
        cs.triI[m] = -1 - ne;
        if (d < dMin) dMin = d;
        if (d > dMax) dMax = d;
        m++;
        ne++;
      } else {
        (p0, p1, p2) = oa == 0 ? (a, b, c) : (ob == 0 ? (b, c, a) : (c, a, b));
        // p0 behind; p1, p2 in front.
        final q1 = cut(p1, p0), q2 = cut(p2, p0);
        for (final (u, v, w) in [(p1, p2, q2), (p1, q2, q1)]) {
          final s = eBase + ne * 3;
          extra[s] = u;
          extra[s + 1] = v;
          extra[s + 2] = w;
          final d = cs.dz[u] + cs.dz[v] + cs.dz[w];
          cs.triD[m] = d;
          cs.triI[m] = -1 - ne;
          if (d < dMin) dMin = d;
          if (d > dMax) dMax = d;
          m++;
          ne++;
        }
      }
    }
    if (m == 0) return;
    // Clipped triangles were staged after the sorted range; copy them out
    // of the way before the sort overwrites the front of the buffer.
    final staged = ne == 0 ? null : Uint16List.fromList(extra.sublist(eBase, eBase + ne * 3));
    final counts = cs.counts..fillRange(0, 65, 0);
    final range = math.max(1e-6, dMax - dMin);
    for (var i = 0; i < m; i++) {
      final bk = ((dMax - cs.triD[i]) / range * 63).floor().clamp(0, 63);
      cs.bkt[i] = bk;
      counts[bk + 1]++;
    }
    for (var i = 1; i < 65; i++) {
      counts[i] += counts[i - 1];
    }
    for (var i = 0; i < m; i++) {
      final slot = counts[cs.bkt[i]]++;
      final k = cs.triI[i];
      if (k >= 0) {
        cs.idx[slot * 3] = ch.tri[k * 3];
        cs.idx[slot * 3 + 1] = ch.tri[k * 3 + 1];
        cs.idx[slot * 3 + 2] = ch.tri[k * 3 + 2];
      } else {
        final e = (-1 - k) * 3;
        cs.idx[slot * 3] = staged![e];
        cs.idx[slot * 3 + 1] = staged[e + 1];
        cs.idx[slot * 3 + 2] = staged[e + 2];
      }
    }
    final verts = ui.Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(cs.pos, 0, nv * 2),
      textureCoordinates: textured ? (clipUv ? Float32List.sublistView(cs.uv, 0, nv * 2) : ch.uv) : null,
      colors: Int32List.sublistView(cs.col, 0, nv),
      indices: Uint16List.sublistView(cs.idx, 0, m * 3),
    );
    canvas.drawVertices(verts, BlendMode.modulate, _paintFor(sm, ch.mat, mat));
    verts.dispose();
  }

  Paint _paintFor(StructureMesh sm, int mi, _StructMat mat) {
    final img = mat.image;
    final scrolls = mat.scrollU != 0 || mat.scrollV != 0;
    final key = identityHashCode(sm) * 64 + mi;
    final p = _rigidPaint[key] ??= Paint()
      ..isAntiAlias = false
      ..blendMode = mat.additive ? BlendMode.plus : BlendMode.srcOver;
    if (img != null && (p.shader == null || scrolls)) {
      var m = _identity;
      if (scrolls) {
        final t = g._clock;
        m = Float64List.fromList([
          1, 0, 0, 0, //
          0, 1, 0, 0, //
          0, 0, 1, 0, //
          (mat.scrollU * t * img.width) % img.width, (mat.scrollV * t * img.height) % img.height, 0, 1,
        ]);
      }
      p.shader = ImageShader(img, TileMode.repeated, TileMode.repeated, m);
    }
    return p;
  }

  // ---------------------------------------------------------- objects

  void _drawObject(Canvas canvas, _Drawable d, double alpha, ZonePalette pal) {
    if (d.kind == Cam3D.debugSkipKind || Cam3D.debugSkipKind == 99) return;
    final sim = g.sim;
    final art = g.art;
    final t = sim.time;
    final clock = g._clock;
    _a = alpha;
    switch (d.kind) {
      case kAnchor:
        _drawAnchor(canvas, sim.anchors[d.index]);
      case kPulse:
        _nova(canvas, sim.pulses[d.index]);
      case kFx:
        _drawModelFx(canvas, _mfx[d.index]);
      case kChunk:
        _drawChunk(canvas, d.index, d.base);
      case kRigid:
        _drawRigid(canvas, d.index, d.lo, d.hi);
      case kFish:
        _drawSchool(canvas, g._schools[d.index], d.y);
      case kColonnade:
        _drawColonnade(canvas, d.y, d.index);
      case kRing:
        _drawRing(canvas, track.rings[d.index], d.y);
      case kGate:
        _drawGate(canvas, track.gates[d.index], d.y);
      case kCrystal:
        final c = track.crystals[d.index];
        final spent = c.grazedMask & (1 << (sim.viewPilot?.index ?? 7)) != 0;
        final s = c.size * 2.6;
        if (cam.project(c.tipX, d.y, c.h + 10)) {
          g._glow.add(cam.px, cam.py, s * 1.1 * cam.ps, spent ? const Color(0x22FFD166) : DescentColors.lumen.withValues(alpha: 0.55));
          g._glow.flush(canvas);
        }
        _sprite.color = Color.fromRGBO(0, 0, 0, spent ? 0.45 : 1);
        _billboard(canvas, art.crystal, c.x + c.dir * 6, d.y, math.max(0, c.h - 14), s, s * 1.15, _sprite, rot: c.dir * 0.5);
        _sprite.color = const Color(0xFF000000);
      case kCache:
        final c = track.caches[d.index];
        final ready = c.cooldown <= 0;
        final hh = c.h + math.sin(clock * 2.4 + c.x) * 5;
        if(g._shelf!=null){
          if (ready && d.y > g._focus().y + 20 && sim.mode != RaceMode.targetRange) {
            g._shelf!.supply(canvas, cam, c.x, d.y, hh, clock, c.power!, g._shelfLoad);
          }
          break;
        }
        if (!_drawCapsule(canvas, c.x, d.y, hh, d.index, ready)) {
          _drawCrate(canvas, c.x, d.y, hh, 15, clock * 1.4 + c.x * 0.05, ready);
        }
      case kJelly:
        final j = track.jellies[d.index];
        final x = j.xAt(t);
        final pulse = math.sin(clock * 3.2 + j.phase);
        final hh = j.hAt(t) + pulse * 4;
        if (cam.project(x, d.y, hh)) {
          g._glow.add(cam.px, cam.py, 56 * cam.ps, const Color(0x66B06BFF));
          g._glow.flush(canvas);
        }
        _billboard(canvas, art.jelly, x, d.y, hh, 56 * (1 + 0.06 * pulse), 54 * (1 - 0.05 * pulse), _sprite, center: true);
      case kUrchin:
        final u = track.urchins[d.index];
        final ready = sim.urchinReady(d.index);
        if (ready && cam.project(u.x - u.side * 6, d.y, u.h)) {
          g._glow.add(cam.px, cam.py, 30 * cam.ps, const Color(0x777CFFB2));
          g._glow.flush(canvas);
        }
        g._urchinPaint.color = Color.fromRGBO(0, 0, 0, ready ? 1 : 0.3);
        _billboard(canvas, art.mine, u.x - u.side * 6, d.y, u.h - 15, 30, 30, g._urchinPaint, rot: clock * 0.3 + d.index);
      case kKelp:
        final reef = track.reefs[d.index];
        final size = reef.height;
        if (!cam.project(reef.x - reef.side * 8, d.y, 0)) break;
        final w = size * cam.ps;
        if (w < 1) break;
        var push = 0.0;
        for (final r in sim.racers) {
          final dy = (track.local(r.y) - reef.y).abs();
          if (dy < 140 && (r.x - reef.x).abs() < 170 && r.h < reef.height) push += (1 - dy / 140) * 0.35;
        }
        canvas.save();
        canvas.translate(cam.px, cam.py);
        canvas.transform(Float64List.fromList([1, 0, 0, 0, math.sin(clock * 1.3 + reef.phase) * 0.18 + push * -reef.side, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]));
        canvas.drawImageRect(art.kelp, Rect.fromLTWH(0, 0, art.kelp.width.toDouble(), art.kelp.height.toDouble()), Rect.fromLTWH(-w / 2, -w, w, w), _sprite);
        canvas.restore();
      case kPatrol:
        final p = track.patrols[d.index];
        final x = p.xAt(t);
        final hh = p.hAt(t);
        final dir = p.dirAt(t);
        final flicker = math.sin(clock * 23 + p.y) > 0.2 ? 1.0 : 0.6;
        if (cam.project(x, d.y, hh)) {
          g._glow.add(cam.px, cam.py, (p.kind == PatrolKind.eel ? 60 : 90) * cam.ps, Color.fromRGBO(120, 220, 255, 0.4 * flicker));
          g._glow.flush(canvas);
        }
        if (p.kind == PatrolKind.eel) {
          _billboard(canvas, art.eel, x, d.y, hh, 46, 104, _sprite, rot: dir > 0 ? -math.pi / 2 : math.pi / 2, center: true);
        } else {
          _billboard(canvas, art.stingray, x, d.y, hh, 130, 116, _sprite, rot: 0.25 * dir, center: true, flipX: dir < 0);
        }
      case kVent:
        final v = track.vents[d.index];
        final wall = v.side < 0 ? track.leftAt(v.y) : track.rightAt(v.y);
        final dir = -v.side.toDouble();
        if (v.isWarning(t)) {
          final k = v.cycle(t) / DescentTuning.ventWarn;
          if (cam.project(wall + dir * 6, d.y, 20)) {
            g._glow.add(cam.px, cam.py, (24 + 50 * k) * cam.ps, DescentColors.vent.withValues(alpha: 0.3 + 0.5 * k));
            g._glow.flush(canvas);
          }
        } else if (v.isJetting(t)) {
          for (var k = 0; k < 6; k++) {
            final xx = wall + dir * (12 + k * 30);
            if (cam.project(xx, d.y, 24 + k * 8 + math.sin(clock * 20 + k) * 4)) {
              g._glow.add(cam.px, cam.py, (46 - k * 3) * cam.ps, Color.fromRGBO(255, 140 - k * 12, 60, 0.75 - k * 0.1));
            }
          }
          g._glow.flush(canvas);
        }
      case kOrb:
        final o = sim.orbs[d.index];
        if (cam.project(o.x, o.y, o.h)) {
          g._glow.add(cam.px, cam.py, 32 * cam.ps, DescentColors.lumen.withValues(alpha: 0.85));
          g._glow.flush(canvas);
        }
        _billboard(canvas, art.crystal, o.x, o.y, o.h, 24, 28, _sprite, rot: clock * 2 + o.x, center: true);
      case kDrone:
        final dr = sim.drones[d.index];
        final x = dr.xAt(t);
        final blink = math.sin(clock * 10 + dr.y) > 0 ? 1.0 : 0.5;
        if (cam.project(x, dr.y, dr.h)) {
          g._glow.add(cam.px, cam.py, 54 * cam.ps, DescentColors.danger.withValues(alpha: 0.6 * blink));
          g._glow.flush(canvas);
        }
        _billboard(canvas, art.mine, x, dr.y, dr.h, 42, 42, _sprite, rot: clock * 1.5 + dr.phase, center: true);
      case kShot:
        final sh = sim.shots[d.index];
        if (_drawShotModel(canvas, sh)) break;
        final img = art.weapons[sh.type]!;
        final (ww, wh, glowC) = switch (sh.type) {
          WeaponType.cavitationTorpedo => (16.0, 44.0, const Color(0xAA9FE8FF)),
          WeaponType.tridentBolt => (10.0, 56.0, const Color(0xCCFFE6A0)),
          WeaponType.vortexTowHarpoon => (24.0, 38.0, const Color(0x99FFD98A)),
          WeaponType.trenchBouncerFlak => (10.0, 42.0, const Color(0xAA7DF9FF)),
          WeaponType.bioluminescentSwarm => (10.0, 40.0, const Color(0xAAC08BFF)),
          _ => (12.0, 30.0, const Color(0x88FFFFFF)),
        };
        if (!cam.project(sh.x, sh.y, sh.h)) break;
        final sx = cam.px, sy = cam.py, s = cam.ps;
        g._glow.add(sx, sy, wh * 0.8 * s, glowC);
        g._glow.flush(canvas);
        double rot = 0;
        if (cam.project(sh.x + sh.vx * 0.05, sh.y + sh.vy * 0.05, sh.h + sh.vh * 0.05)) {
          rot = math.atan2(cam.px - sx, -(cam.py - sy)) + math.pi;
        }
        canvas.save();
        canvas.translate(sx, sy);
        canvas.rotate(rot);
        canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromCenter(center: Offset.zero, width: ww * s, height: wh * s), sh.type == WeaponType.vortexTowHarpoon ? _sprite : _add);
        canvas.restore();
      case kSpore:
        final c = sim.spores[d.index];
        final r = c.radius;
        for (var k = 0; k < 5; k++) {
          final a = k / 5 * math.pi * 2 + c.age * 0.5;
          if (!cam.project(c.x + math.cos(a) * r * 0.35, c.y + math.sin(a) * r * 0.3, c.h + math.sin(a) * 18)) continue;
          canvas.save();
          canvas.translate(cam.px, cam.py);
          canvas.scale(r * 0.8 * cam.ps);
          canvas.drawCircle(Offset.zero, 1, _sporePaint);
          canvas.restore();
        }
      case kRacer:
        _drawShip(canvas, d.index, alpha);
      case kCreature:
        final c = g._creatures[d.index];
        final img = art.fauna[c.name];
        if (img == null) break;
        final x = c.x0 + c.dir * c.speed * clock;
        final dz = c.y - cam.y;
        if (dz < 420) break;
        g._faunaPaint.color = Color.fromRGBO(0, 0, 0, ((dz - 420) / 500).clamp(0.0, 1.0));
        g._faunaPaint.colorFilter = ColorFilter.mode(Color.lerp(pal.fog, pal.waterBottom, 0.3)!.withValues(alpha: 0.6), BlendMode.srcATop);
        _billboard(canvas, img, x, c.y, c.h, c.size, c.size * img.height / img.width, g._faunaPaint, center: true, flipX: c.flip, rot: c.rot);
      case kStartGate:
        _drawStartGate(canvas, d.y);
      case kLantern:
        _drawLantern(canvas);
    }
  }

  /// Natural rock arch: rough stone legs and crown standing on the seabed,
  /// glowing anemones lining the opening where the current funnels through.
  void _drawRing(Canvas cv, BoostRing ring, double y) {
    canvas = cv;
    final dz = y - cam.y;
    if (dz < 90) return;
    final passed = ring.passedMask & (1 << (g.sim.viewPilot?.index ?? 7)) != 0;
    final rock = Color.lerp(const Color(0xFF8FA4AC), _pal.rim, 0.18)!;
    final far = Color(_farColor);
    final front = _fogColor(rock, far, dz);
    final inner = _fogColor(Color.lerp(rock, const Color(0xFF14202A), 0.45)!, far, dz);
    final top = _fogColor(Color.lerp(rock, const Color(0xFFFFFFFF), 0.15)!, far, dz);
    const ts = _texScale;
    final R = ring.radius;
    const th = BoostRing.thick, dp = BoostRing.depth;
    final yf = y - dp, yb = y + dp;
    final seed = (ring.y * 0.37).floor();
    double jag(int k) => 1 + (hash01(seed, k) - 0.5) * 0.22;
    // Legs.
    for (final side in const [-1.0, 1.0]) {
      final xi = ring.x + side * R, xo = ring.x + side * (R + th * jag(side < 0 ? 1 : 2));
      final xa = math.min(xi, xo), xb = math.max(xi, xo);
      _quad(xa, yf, 0, xa * ts, 0, front, xb, yf, 0, xb * ts, 0, front, xb, yf, ring.h, xb * ts, ring.h * ts, front, xa, yf, ring.h, xa * ts, ring.h * ts, front);
      _quad(xi, yb, 0, yb * ts, 0, inner, xi, yf, 0, yf * ts, 0, inner, xi, yf, ring.h, yf * ts, ring.h * ts, inner, xi, yb, ring.h, yb * ts, ring.h * ts, inner);
    }
    // Crown: 9 rough segments.
    const n = 9;
    for (var k = 0; k < n; k++) {
      final a0 = k / n * math.pi, a1 = (k + 1) / n * math.pi;
      final o0 = R + th * jag(k + 5), o1 = R + th * jag(k + 6);
      final ix0 = ring.x + math.cos(a0) * R, ih0 = ring.h + math.sin(a0) * R;
      final ix1 = ring.x + math.cos(a1) * R, ih1 = ring.h + math.sin(a1) * R;
      final ox0 = ring.x + math.cos(a0) * o0, oh0 = ring.h + math.sin(a0) * o0;
      final ox1 = ring.x + math.cos(a1) * o1, oh1 = ring.h + math.sin(a1) * o1;
      // Underside of the crown (seen from inside / below).
      _quad(ix0, yb, ih0, yb * ts, ih0 * ts, inner, ix0, yf, ih0, yf * ts, ih0 * ts, inner, ix1, yf, ih1, yf * ts, ih1 * ts, inner, ix1, yb, ih1, yb * ts, ih1 * ts, inner);
      // Upper back of the crown.
      _quad(ox0, yf, oh0, ox0 * ts, yf * ts, top, ox1, yf, oh1, ox1 * ts, yf * ts, top, ox1, yb, oh1, ox1 * ts, yb * ts, top, ox0, yb, oh0, ox0 * ts, yb * ts, top);
      // Front face.
      _quad(ix0, yf, ih0, ix0 * ts, ih0 * ts, front, ox0, yf, oh0, ox0 * ts, oh0 * ts, front, ox1, yf, oh1, ox1 * ts, oh1 * ts, front, ix1, yf, ih1, ix1 * ts, ih1 * ts, front);
    }
    _flushGeometry(cv, _rockPaint);
    // Bioluminescent anemones along the opening.
    final pulse = 0.65 + 0.35 * math.sin(g._clock * 2.5 + ring.y);
    final glowC = passed ? const Color(0xFF3CF5B6) : const Color(0xFF7DF9FF);
    for (var k = 0; k <= 10; k++) {
      final a = k / 10 * math.pi;
      final gx = ring.x + math.cos(a) * (R - 4), gh = ring.h + math.sin(a) * (R - 4);
      if (!cam.project(gx, yf - 2, gh)) continue;
      g._glow.add(cam.px, cam.py, 12 * cam.ps, glowC.withValues(alpha: (passed ? 0.25 : 0.7) * pulse));
    }
    for (final side in const [-1.0, 1.0]) {
      for (var k = 0; k < 3; k++) {
        if (!cam.project(ring.x + side * (R - 4), yf - 2, ring.h * (k + 0.5) / 3)) continue;
        g._glow.add(cam.px, cam.py, 11 * cam.ps, glowC.withValues(alpha: (passed ? 0.25 : 0.7) * pulse));
      }
    }
    // The current through the opening: a soft light wash.
    if (!passed && cam.project(ring.x, yf, ring.h * 0.6)) {
      g._glow.add(cam.px, cam.py, R * 1.5 * cam.ps, glowC.withValues(alpha: 0.10 * pulse));
    }
    g._glow.flush(cv);
  }

  /// Axis-aligned rock/coral block in track space (visible faces only).
  void _box(double x0, double x1, double y0, double y1, double h0, double h1, Color c, double dz) {
    final far = Color(_farColor);
    final front = _fogColor(c, far, dz);
    final side = _fogColor(Color.lerp(c, const Color(0xFF101820), 0.35)!, far, dz);
    final top = _fogColor(Color.lerp(c, const Color(0xFFFFFFFF), 0.18)!, far, dz);
    const ts = _texScale;
    _quad(x0, y0, h0, x0 * ts, h0 * ts, front, x1, y0, h0, x1 * ts, h0 * ts, front, x1, y0, h1, x1 * ts, h1 * ts, front, x0, y0, h1, x0 * ts, h1 * ts, front);
    if (cam.x < x0) {
      _quad(x0, y1, h0, y1 * ts, h0 * ts, side, x0, y0, h0, y0 * ts, h0 * ts, side, x0, y0, h1, y0 * ts, h1 * ts, side, x0, y1, h1, y1 * ts, h1 * ts, side);
    }
    if (cam.x > x1) {
      _quad(x1, y0, h0, y0 * ts, h0 * ts, side, x1, y1, h0, y1 * ts, h0 * ts, side, x1, y1, h1, y1 * ts, h1 * ts, side, x1, y0, h1, y0 * ts, h1 * ts, side);
    }
    if (cam.h > h1) {
      _quad(x0, y0, h1, x0 * ts, y0 * ts, top, x1, y0, h1, x1 * ts, y0 * ts, top, x1, y1, h1, x1 * ts, y1 * ts, top, x0, y1, h1, x0 * ts, y1 * ts, top);
    }
    if (cam.h < h0) {
      _quad(x0, y1, h0, x0 * ts, y1 * ts, side, x1, y1, h0, x1 * ts, y1 * ts, side, x1, y0, h0, x1 * ts, y0 * ts, side, x0, y0, h0, x0 * ts, y0 * ts, side);
    }
  }

  /// Glowing seam line between two track points (additive, layered).
  void _seam(double x0, double y0, double h0, double x1, double y1, double h1, Color c, double alpha) {
    if (!cam.project(x0, y0, h0)) return;
    final ax = cam.px, ay = cam.py, s = cam.ps;
    if (!cam.project(x1, y1, h1)) return;
    for (final (w, a) in const [(22.0, 0.12), (8.0, 0.4), (2.5, 1.0)]) {
      _stroke
        ..strokeWidth = math.max(1.0, w * s)
        ..strokeCap = StrokeCap.round
        ..blendMode = BlendMode.plus
        ..color = c.withValues(alpha: a * alpha);
      canvas.drawLine(Offset(ax, ay), Offset(cam.px, cam.py), _stroke);
    }
    _stroke.blendMode = BlendMode.srcOver;
  }

  late Canvas canvas;

  /// Carved coral slit gate: two thick pillars, a sill and a lintel around a
  /// glowing slot. Threading it on knife-edge pays boost.
  void _drawGate(Canvas cv, KnifeGate gate, double y) {
    canvas = cv;
    final dz = y - cam.y;
    if (dz < 130) return; // passing through: don't fill the lens
    final coral = Color.lerp(const Color(0xFFB59A8C), _pal.rim, 0.15)!;
    const t = KnifeGate.thick;
    final x0 = gate.x - gate.gapHalf - gate.plateHalf, x1 = gate.x - gate.gapHalf;
    final x2 = gate.x + gate.gapHalf, x3 = gate.x + gate.gapHalf + gate.plateHalf;
    final top = gate.h1 + 34;
    // Far parts first: the pillar further from the camera, then the nearer.
    // Rough rock spires: stacked, tapering, jittered blocks (the slot face
    // stays true so what you see is what you collide with).
    void spire(double inner, double outer, double sgn) {
      for (var k = 0; k < 5; k++) {
        final h0 = top * k / 5, h1 = top * (k + 1) / 5 + 6;
        final taper = 1 - k * 0.09;
        final j = (hash01((gate.y * 0.1).floor() + k, sgn > 0 ? 7 : 3) - 0.5) * 26;
        final o = inner + (outer - inner) * taper + j * sgn;
        final dj = (hash01(k, (gate.y * 0.1).floor()) - 0.5) * 10;
        _box(math.min(inner, o), math.max(inner, o), y - t - dj, y + t + dj, h0, h1, coral, dz);
      }
    }

    if (cam.x > gate.x) {
      spire(x1, x0, -1);
      _box(x1, x2, y - t * 0.8, y + t * 0.8, gate.h1, top, coral, dz);
      _box(x1, x2, y - t * 0.8, y + t * 0.8, 0, gate.h0, coral, dz);
      spire(x2, x3, 1);
    } else {
      spire(x2, x3, 1);
      _box(x1, x2, y - t * 0.8, y + t * 0.8, gate.h1, top, coral, dz);
      _box(x1, x2, y - t * 0.8, y + t * 0.8, 0, gate.h0, coral, dz);
      spire(x1, x0, -1);
    }
    _flushGeometry(cv, _rockPaint);
    final threaded = gate.threadedMask & (1 << (g.sim.viewPilot?.index ?? 7)) != 0;
    final pulse = 0.6 + 0.4 * math.sin(g._clock * 6 + gate.y);
    final c = threaded ? const Color(0xFF3CF5B6) : const Color(0xFF7DF9FF);
    final yf = y - t - 1;
    _seam(x1, yf, gate.h0, x1, yf, gate.h1, c, pulse);
    _seam(x2, yf, gate.h0, x2, yf, gate.h1, c, pulse);
    _seam(x1, yf, gate.h1, x2, yf, gate.h1, c, pulse * 0.8);
    _seam(x1, yf, gate.h0, x2, yf, gate.h0, c, pulse * 0.8);
    // Guide light in the slot.
    if (cam.project(gate.x, yf, (gate.h0 + gate.h1) / 2)) {
      g._glow.add(cam.px, cam.py, (gate.h1 - gate.h0) * 0.45 * cam.ps, c.withValues(alpha: 0.22 * pulse));
      g._glow.flush(cv);
    }
  }

  /// Holographic supply crate: a spinning glowing cube.
  void _drawCrate(Canvas cv, double x, double y, double h, double s, double spin, bool ready) {
    if (!cam.project(x, y, h)) return;
    if (cam.dz < 60) return;
    final ps0 = cam.ps;
    final ca = math.cos(spin), sa = math.sin(spin);
    final pts = List<Offset>.filled(8, Offset.zero);
    final wx = List<double>.filled(8, 0), wy = List<double>.filled(8, 0), wh = List<double>.filled(8, 0);
    for (var k = 0; k < 8; k++) {
      final ox = (k & 1) == 0 ? -s : s;
      final oy = (k & 2) == 0 ? -s : s;
      final oh = (k & 4) == 0 ? -s : s;
      wx[k] = x + ox * ca - oy * sa;
      wy[k] = y + ox * sa + oy * ca;
      wh[k] = h + oh;
      if (!cam.project(wx[k], wy[k], wh[k])) return;
      pts[k] = Offset(cam.px, cam.py);
    }
    const faces = [
      [0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3],
    ];
    final a = ready ? 1.0 : 0.25;
    final gold = const Color(0xFFFFC94D);
    for (final f in faces) {
      // Face normal (outward) vs. view direction.
      var nx = 0.0, ny = 0.0, nh = 0.0;
      for (final i in f) {
        nx += wx[i] - x;
        ny += wy[i] - y;
        nh += wh[i] - h;
      }
      final vx = cam.camX - x, vy = cam.camY - y, vh = cam.camH - h;
      if (nx * vx + ny * vy + nh * vh <= 0) continue;
      final lit = 0.55 + 0.45 * (nh > 0 ? 1.0 : 0.4);
      _path
        ..reset()
        ..addPolygon([for (final i in f) pts[i]], true);
      _fill
        ..shader = null
        ..blendMode = BlendMode.srcOver
        ..color = Color.lerp(const Color(0xFF3A2A08), gold, lit)!.withValues(alpha: 0.78 * a);
      cv.drawPath(_path, _fill);
      _stroke
        ..strokeWidth = math.max(1.0, 2.2 * ps0)
        ..blendMode = BlendMode.plus
        ..color = const Color(0xFFFFF0B8).withValues(alpha: 0.9 * a);
      cv.drawPath(_path, _stroke);
    }
    _stroke.blendMode = BlendMode.srcOver;
    if (ready && cam.project(x, y, h)) {
      g._glow.add(cam.px, cam.py, s * 4.5 * cam.ps, const Color(0x88FFC14D));
      g._glow.flush(cv);
    }
  }

  // ------------------------------------------------------------- ships

  final ShipPose _pose = ShipPose();
  final ShipLook _look = ShipLook();
  final List<double> _mp = [0, 0, 0];

  // Keep the simulation and the other oceans at their authored scale.
  double get modelScale => 7.0 * g._hullScale;

  /// On-screen hull length (px) around which the far LOD switches.
  static const double _farLodPx = 150;
  final Map<int, bool> _farLod = {};

  void _drawShip(Canvas canvas, int i, double alpha) {
    final sim = g.sim;
    final r = sim.racers[i];
    final pv = g._pods[i];
    final x = g._viewX(r, alpha);
    final y = g._viewY(r, alpha);
    final h = g._viewH(r, alpha);
    if (!cam.project(x, y, h)) return;
    // Rivals sliding past the lens fade out instead of smearing across it.
    final shipFade = g._shelf != null && r != g._focus() && g.hasHuman ?
        ((cam.dz-163)/120).clamp(0.0,1.0) : ((cam.dz - 70) / 60).clamp(0.0, 1.0);
    if (shipFade <= 0) return;

    // Soft shadow on the floor (fades as the jet climbs).
    final fl = track.floorAt(y);
    final sh = (1 - (h - fl) / 260).clamp(0.0, 1.0);
    if (sh > 0.05 && (g._shelf!=null || track.course.pieceAt(y) == null) && cam.project(x, y, 1)) {
      final s = cam.ps;
      _fill
        ..shader = null
        ..color = Color.fromRGBO(0, 0, 0, 0.32 * sh * shipFade);
      if (g._shelf != null) {
        final o = Offset(cam.px, cam.py);
        final radius = 63 * s * g._hullScale;
        _fill.shader = ui.Gradient.radial(o, radius, const [Color(0xff04212b),Color(0x0004212b)]);
        canvas.drawCircle(o, radius, _fill);
        _fill.shader = null;
      } else {
        canvas.drawOval(Rect.fromCenter(center: Offset(cam.px, cam.py), width: 80 * s, height: 30 * s), _fill);
      }
    }

    // Distance LOD: small hulls draw the 2.3k-vertex version. Hysteresis
    // (140 / 165 px) so a rival hovering at the threshold can't flicker
    // between models.
    if (!cam.project(x, y, h)) return;
    final px = 12 * modelScale * cam.ps;
    final id = r.loadout.ship.id;
    final wasFar = _farLod[i] ?? false;
    final far = g._shelf!=null
        ? (g.adaptive && g.policy.level>=3) || !(r == g._focus() && (id == ShipId.rov7 || id == ShipId.shadowRay))
        : (wasFar ? px < _farLodPx + 15 : px < _farLodPx - 10);
    _farLod[i] = far;
    final model =
        ShipModel.cached(shipModelAsset(id, far: far)) ??
        ShipModel.cached(shipModelAsset(id)) ??
        ShipModel.instance;
    if (model == null) return;
    final vy = math.max(r.vy, 300.0);
    // Wing-tip light trails (drawn under the hull).
    if(g._shelf!=null){
      g._shelf!.wake(canvas,cam,g._trails[i],g._trailCount[i],r,g._clock,compact:g.adaptive && g.policy.level>=2);
    }else{
      _drawTrails(canvas, i, pv.color);
    }
    final kick = _tridentKick(i);
    _pose
      ..x = x
      ..y = y
      ..h = h
      ..yaw = (r.vx / vy * 1.3).clamp(-0.4, 0.4) + r.tumbleYaw
      ..roll = g._viewRoll(r) + _spinRoll(i) + kick
      ..pitch = g._viewPitch(r) * 0.9 + kick.abs() * .36 + r.tumblePitch + math.sin(g._clock * 1.7 + i) * 0.012
      ..scale = modelScale
      ..time = g._clock + i * 0.37
      ..boosting = r.boosting
      ..firing = r.weaponCooldown > 0.15;
    _look
      ..accent = pv.color.toARGB32()
      ..hull = shipHullColor(r.loadout.ship.id)
      ..alpha = shipFade * (r.cloakTimer > 0 ? 0.35 : 1.0)
      ..flash = (r.hitFlash / 0.45).clamp(0.0, 1.0) * 0.55
      ..fog = _farColor
      ..fogT = math.pow((cam.dz / Cam3D.drawDist).clamp(0.0, 1.0), 0.9).toDouble() * 0.85;
    if(g._shelf!=null){
      _look.fog=0xff115573;
      _look.fogT=(_look.fogT+0.26*(1-_ShelfSection.sun(y))).clamp(0.0,1.0);
    }
    if (!model.draw(canvas, cam, _pose, _look)) return;
    // Afterburners: always lit, a white-hot core inside a pilot-colour flame
    // that stretches back and flickers; boost doubles it.
    final ex = model.exhausts;
    final boost = r.boosting ? 1.0 : 0.0;
    final flick = 0.85 + 0.15 * math.sin(g._clock * 37 + i * 3);
    for (var k = 0; k < ex.length ~/ 3; k++) {
      for (var seg = 0; seg < (g._shelf==null?5:1); seg++) {
        final back = seg * (0.9 + 1.1 * boost);
        if (!model.projectModel(cam, ex[k * 3], ex[k * 3 + 1], ex[k * 3 + 2] - back, _mp)) continue;
        final s = _mp[2] * modelScale;
        if (seg == 0 && _surging(r)) {
          _jet(canvas, model, k, Offset(_mp[0], _mp[1]), s, shipFade, r.surgeTimer);
        }
        final fall = 1 - seg / 5;
        g._glow.add(_mp[0], _mp[1], (0.55 + 0.5 * boost) * s * (0.5 + 0.6 * fall) * flick, pv.color.withValues(alpha: (0.45 + 0.4 * boost) * fall));
        if (seg < 2) g._glow.add(_mp[0], _mp[1], (0.28 + 0.3 * boost) * s * fall, const Color(0xDDFFFFFF));
      }
    }
    if (r.specialActive) _drawSpecialAura(canvas, model, r, x, y, h, pv.color);
    _statuses(canvas, r, x, y, h, shipFade);
    if (_pierced.containsKey(i)) _fracture(canvas,i,x,y,h,shipFade);
    if (i == _lockIdx) _drawLockReticle(canvas, x, y, h);
    _drawHitMarkers(canvas, i, x, y, h);
    if (r.knife > 0.5 && cam.project(x, y, h)) {
      g._glow.add(cam.px, cam.py, 40 * cam.ps, const Color(0x447DF9FF));
    }
    g._glow.flush(canvas);

    final tag = pv.tag;
    if (g._shelf != null && tag != null && r.cloakTimer<=0 && shipFade>.55 &&
        cam.project(x,y,h+42*g._hullScale) && cam.dz>300 && cam.dz<1220) {
      final dx=cam.px-tag.width/2,dy=cam.py-tag.height;
      final box=Rect.fromLTWH(dx-6,dy-2,tag.width+12,tag.height+4);
      canvas.drawRRect(RRect.fromRectAndRadius(box,const Radius.circular(4)),
        _fill..shader=null..color=const Color(0xe0021523));
      // The line under the name is the hull this pilot has left.
      final left=r.breached?0.0:(r.hull/r.maxHull).clamp(0.0,1.0);
      final line=Rect.fromLTWH(dx-3,box.bottom-1.5,tag.width+6,3);
      canvas.drawRect(line,_fill..color=const Color(0xff31485a));
      canvas.drawRect(Rect.fromLTWH(line.left,line.top,line.width*left,line.height),
        _fill..color=left<.3?const Color(0xffff5a4e):pv.color);
      tag.paint(canvas,Offset(dx,dy));
    } else if (g._shelf==null && tag != null && cam.project(x, y, h + 44 * g._hullScale)) {
      tag.paint(canvas, Offset(cam.px - tag.width / 2, cam.py - tag.height));
    }
  }

  /// Glow at a model socket (falls back to the hull centre).
  void _socketGlow(ShipModel model, String socket, double x, double y, double h, double radius, Color color) {
    final p = model.sockets[socket];
    final ok = p != null ? model.projectModel(cam, p[0], p[1], p[2], _mp) : cam.project(x, y, h);
    if (!ok) return;
    final px = p != null ? _mp[0] : cam.px, py = p != null ? _mp[1] : cam.py;
    final ps = p != null ? _mp[2] * modelScale : cam.ps;
    g._glow.add(px, py, radius * ps, color);
  }

  /// What an active ship special looks like on the hull, anchored on the
  /// designer's sockets so each effect comes from the right part.
  void _drawSpecialAura(Canvas canvas, ShipModel model, Racer r, double x, double y, double h, Color team) {
    if (!cam.project(x, y, h)) return;
    final s = cam.ps * g._hullScale;
    final pulse = 0.75 + 0.25 * math.sin(g._clock * 18);
    switch (r.shipSpecial) {
      case ShipSpecial.vortexCharge:
        // Glow only: a hard gold oval read as the rejected pickup rings.
        _socketGlow(model, 'Socket_BowRam_VortexOrigin', x, y, h, 12, const Color(0xDDFFD166));
        g._glow.add(cam.px, cam.py, 80 * s * pulse, const Color(0x66FFB054));
      case ShipSpecial.zeroDragWarp:
        _socketGlow(model, 'Socket_Nose_Cavitator', x, y, h, 6, const Color(0xDDFFFFFF));
        _stroke
          ..strokeWidth = 2.5
          ..color = const Color(0x99B18CFF);
        canvas.drawOval(Rect.fromCenter(center: Offset(cam.px, cam.py), width: 104 * s, height: 46 * s), _stroke);
        g._glow.add(cam.px, cam.py, 64 * s, const Color(0x44B18CFF));
      case ShipSpecial.flakCurtain:
        if (r.flakTimer > AbilityTuning.flakInterval * 0.6) {
          _socketGlow(model, 'Socket_CannonPod_Left', x, y, h, 5, const Color(0xEEFFB054));
          _socketGlow(model, 'Socket_CannonPod_Right', x, y, h, 5, const Color(0xEEFFB054));
        }
      case ShipSpecial.empMaelstrom:
        _socketGlow(model, 'Socket_EMP_Origin_360', x, y, h, 12 * pulse, const Color(0xAA6FE3FF));
        _socketGlow(model, 'Socket_Capacitor_Left', x, y, h, 5, const Color(0xDDFFFFFF));
        _socketGlow(model, 'Socket_Capacitor_Right', x, y, h, 5, const Color(0xDDFFFFFF));
      case ShipSpecial.sonarConcussion:
        _socketGlow(model, 'Socket_Sonar_Nose', x, y, h, 10 * pulse, const Color(0xCC7DF9FF));
      case ShipSpecial.shkvalSalvo:
        _socketGlow(model, 'Socket_BowHatch_Pivot', x, y, h, 6, const Color(0xCCFF8A3C));
      case ShipSpecial.magWinch:
        _socketGlow(model, 'Socket_Harpoon_Muzzle', x, y, h, 5, team.withValues(alpha: 0.9));
        g._glow.add(cam.px, cam.py, 54 * s, team.withValues(alpha: 0.25));
      case ShipSpecial.acousticGhost:
        g._glow.add(cam.px, cam.py, 70 * s, const Color(0x22B6E8FF));
    }
  }

  // ------------------------------------------------------- power-ups

  /// Outside the Shelf the item is rolled on
  /// collection (placement odds), so the pod cycles through all eight.
  bool _drawCapsule(Canvas canvas, double x, double y, double h, int index, bool ready) {
    final clock = g._clock;
    final cyc = clock * 1.1 + index * 2.7;
    final p = PowerUp.values[cyc.floor() % PowerUp.values.length];
    final swap = 1 - (cyc - cyc.floor()).clamp(0.0, 0.18) / 0.18;
    if (!cam.project(x,y,h)) return false;
    if(ready && p!=PowerUp.slipwarpSurge && PickupRelic.icon(p)!=null){
      canvas.save();
      canvas.translate(cam.px,cam.py);
      canvas.scale(.54*cam.ps);
      PickupRelic.render(canvas,p,math.sin(clock*2+index));
      canvas.restore();
      return true;
    }
    final r = (37 + 5 * swap) * cam.ps;
    canvas.drawImageRect(CombatMarks.image(p), const Rect.fromLTWH(0,0,160,160),
        Rect.fromCircle(center: Offset(cam.px,cam.py),radius:r),
        Paint()..filterQuality=FilterQuality.medium..color=Color.fromRGBO(255,255,255, ready ? 1 : .14));
    return true;
  }

  /// Projectiles as their real models, nose along the flight path.
  bool _drawShotModel(Canvas canvas, Shot sh) {
    final (PowerUp p, PowerUpPart part, double radius) = switch (sh.type) {
      WeaponType.tridentBolt => (PowerUp.apexTrident, PowerUpPart.bolt, 46.0),
      WeaponType.cavitationTorpedo => (PowerUp.apexTrident, PowerUpPart.bolt, 44.0),
      WeaponType.bioluminescentSwarm => (PowerUp.stingerSwarm, PowerUpPart.missile, 28.0),
      WeaponType.vortexTowHarpoon => (PowerUp.pulsenetHook, PowerUpPart.claw, 22.0),
      _ => (PowerUp.apexTrident, PowerUpPart.capsule, 0.0),
    };
    if (radius == 0) return false;
    _missile(canvas, sh, p, part, radius);
    return true;
  }

  void _drawModelFx(Canvas canvas, _ModelFx f) {
    final t = ((g._clock - f.born) / f.life).clamp(0.0, 1.0);
    var x = f.x, y = f.y, h = f.h;
    final yaw = f.yaw ?? f.born * 7.0 + (g._clock - f.born) * 1.5, pitch = 0.0;
    if (f.follow >= 0) {
      x = _rx(f.follow);
      y = _ry(f.follow);
      h = _rh(f.follow);
    } else if (f.from >= 0 && f.to >= 0) {
      _sonar(canvas, f.from, f.to, t);
      return;
    }
    if (f.impact) {
      _burst(canvas, f, x, y, h, t);
      return;
    }
    // Legacy ship specials use their authored meshes.
    final ease = Curves.easeOutCubic.transform(t);
    final r = f.r0 + (f.r1 - f.r0) * ease;
    // Long effects (special auras) hold, then fade over their last 30 %.
    final fade = f.from >= 0 ? 1.0 : (f.life > 1 ? ((1 - t) / 0.3).clamp(0.0, 1.0) : (1 - t) * (1 - t));
    _part(canvas, f.p, f.part, x, y, h, r, yaw: yaw, pitch: pitch, alpha: fade, glow: fade * 1.4, flash: (1 - t) * 0.6);
  }

  /// Fading ribbons behind both wing tips (history kept by the game).
  void _drawTrails(Canvas canvas, int i, Color color) {
    final hist = g._trails[i];
    final n = g._trailCount[i];
    if (n < 2) return;
    for (var side = 0; side < 2; side++) {
      Offset? prev;
      for (var k = 0; k < n; k++) {
        final o = k * 6 + side * 3;
        if (!cam.project(hist[o], hist[o + 1], hist[o + 2])) {
          prev = null;
          continue;
        }
        final p = Offset(cam.px, cam.py);
        if (prev != null) {
          final a = (1 - k / n) * 0.32;
          _stroke
            ..strokeWidth = math.max(0.8, 1.4 * cam.ps)
            ..strokeCap = StrokeCap.round
            ..blendMode = BlendMode.plus
            ..color = color.withValues(alpha: a);
          canvas.drawLine(prev, p, _stroke);
        }
        prev = p;
      }
    }
    _stroke.blendMode = BlendMode.srcOver;
  }

  // ------------------------------------------------------- set pieces

  /// Start / finish arch: two massive carved pillars and a lintel standing on
  /// the seabed, the banner set into the lintel, countdown lights beneath.
  void _drawStartGate(Canvas cv, double y) {
    canvas = cv;
    final cxl = track.lineXAt(y);
    final l = cxl - 300, r = cxl + 300;
    const pw = 46.0, depth = 40.0, lintelLo = 286.0, top = 350.0;
    final dz = y - cam.y;
    final stone = Color.lerp(const Color(0xFF9FB4BE), _pal.rim, 0.15)!;
    _box(l - pw, l + pw, y - depth, y + depth, 0, top, stone, dz);
    _box(r - pw, r + pw, y - depth, y + depth, 0, top, stone, dz);
    _box(l + pw, r - pw, y - depth * 0.8, y + depth * 0.8, lintelLo, top - 10, stone, dz);
    _flushGeometry(cv, _rockPaint);
    final sim = g.sim;
    final go = sim.phase != RacePhase.countdown;
    final yf = y - depth - 1;
    const teal = Color(0xFF7DF9FF);
    final pulse = 0.7 + 0.3 * math.sin(g._clock * 3);
    _seam(l + pw, yf, 0, l + pw, yf, lintelLo, teal, pulse);
    _seam(r - pw, yf, 0, r - pw, yf, lintelLo, teal, pulse);
    _seam(l + pw, yf, lintelLo, r - pw, yf, lintelLo, DescentColors.gold, pulse);
    // Banner on the lintel face.
    if (cam.project(l + pw + 20, yf, top - 18)) {
      final ax = cam.px, ay = cam.py;
      if (cam.project(r - pw - 20, yf, lintelLo + 8)) {
        final rect = Rect.fromPoints(Offset(ax, ay), Offset(cam.px, cam.py));
        if (rect.isFinite && rect.width > 4) {
          final banner = g.art.gateBanner;
          final bw = rect.width * 0.5;
          final bh = math.min(bw * banner.height / banner.width, rect.height * 0.9);
          cv.drawImageRect(banner, Rect.fromLTWH(0, 0, banner.width.toDouble(), banner.height.toDouble()), Rect.fromCenter(center: rect.center, width: bh * banner.width / banner.height, height: bh), _sprite);
        }
      }
    }
    // Countdown lights under the lintel: red, red, red → all green on DIVE.
    final lit = sim.phase == RacePhase.countdown ? (3 - sim.countdown.ceil()).clamp(0, 3) : 3;
    for (var k = 0; k < 3; k++) {
      final lx = cxl + (k - 1) * 110.0;
      if (!cam.project(lx, yf, lintelLo - 16)) continue;
      final s = cam.ps;
      final on = go || k < lit;
      final c = go ? const Color(0xFF3CF5B6) : (on ? const Color(0xFFFF4D5E) : const Color(0xFF3A1418));
      _fill
        ..shader = null
        ..color = c;
      cv.drawCircle(Offset(cam.px, cam.py), 16 * s, _fill);
      if (on) g._glow.add(cam.px, cam.py, 80 * s, c.withValues(alpha: 0.9));
    }
    // Light curtain across the arch until the dive.
    if (!go && cam.project(l + pw, yf, 0)) {
      final lx0 = cam.px, ly0 = cam.py;
      if (cam.project(r - pw, yf, lintelLo)) {
        _fill
          ..shader = ui.Gradient.linear(Offset(0, cam.py), Offset(0, ly0), const [Color(0x307DF9FF), Color(0x057DF9FF)])
          ..blendMode = BlendMode.plus;
        cv.drawRect(Rect.fromPoints(Offset(lx0, ly0), Offset(cam.px, cam.py)), _fill);
        _fill
          ..shader = null
          ..blendMode = BlendMode.srcOver;
      }
    }
    g._glow.flush(cv);
  }

  /// The Lantern: a sun-bright portal over the finish line, rays and rings.
  void _drawLantern(Canvas canvas) {
    final y = track.finishY;
    final lx = track.lineXAt(y);
    const ch = 170.0;
    if (!cam.project(lx, y + 60, ch)) return;
    final s = cam.ps;
    final cx = cam.px, cy = cam.py;
    final clock = g._clock;
    for (var k = 0; k < 12; k++) {
      final a = k / 12 * math.pi * 2 + clock * 0.15;
      final len = 1100 * s;
      _path
        ..reset()
        ..moveTo(cx, cy)
        ..lineTo(cx + math.cos(a - 0.06) * len, cy + math.sin(a - 0.06) * len)
        ..lineTo(cx + math.cos(a + 0.06) * len, cy + math.sin(a + 0.06) * len)
        ..close();
      _add.shader = ui.Gradient.radial(Offset(cx, cy), len, const [Color(0x40FFD98A), Color(0x00FFD98A)]);
      canvas.drawPath(_path, _add);
    }
    _add.shader = null;
    g._glow.add(cx, cy, 480 * s, const Color(0x99FFC14D));
    g._glow.add(cx, cy, 200 * s, const Color(0xFFFFF4D6));
    g._glow.flush(canvas);
    final ring = g.art.weapons[WeaponType.hydroShockNova]!;
    final src = Rect.fromLTWH(0, 0, ring.width.toDouble(), ring.height.toDouble());
    for (final (r, spin) in const [(380.0, 0.35), (280.0, -0.55), (170.0, 0.9)]) {
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(clock * spin);
      canvas.drawImageRect(ring, src, Rect.fromCenter(center: Offset.zero, width: r * s, height: r * s), _goldRing);
      canvas.restore();
    }
    final l = track.leftAt(y), rr = track.rightAt(y);
    if (cam.project(l, y, 2)) {
      final ax = cam.px, ay = cam.py;
      if (cam.project(rr, y, 2)) {
        _stroke
          ..strokeWidth = math.max(2.0, 10 * s)
          ..color = Color.fromRGBO(255, 225, 150, 0.6 + 0.3 * math.sin(clock * 6));
        canvas.drawLine(Offset(ax, ay), Offset(cam.px, cam.py), _stroke);
      }
    }
  }

  // ------------------------------------------------- floor & air effects

  void _floorEffects(Canvas canvas) {
    final clock = g._clock;

    // Siphonophore current ribbons drifting through the water. (They draw
    // over everything: inside a road structure only nearby ones, or one on
    // the road beyond the exit would show through the rock.)
    for (final cr in track.currents) {
      if (_rigid.isNotEmpty && _near(cr.y0) - cam.y > 900) continue;
      final ya = math.max(_near(cr.y0), cam.y + Cam3D.nearPlane);
      final off = _near(cr.y0) - cr.y0;
      final yb = math.min(cr.y1 + off, cam.y + Cam3D.drawDist * 0.6);
      if (ya >= yb) continue;
      _path.reset();
      var first = true;
      for (var y = ya; y <= yb; y += 30) {
        final ly = y - off;
        if (!cam.project(cr.xAt(ly), y, cr.hAt(ly))) continue;
        if (first) {
          _path.moveTo(cam.px, cam.py);
          first = false;
        } else {
          _path.lineTo(cam.px, cam.py);
        }
      }
      // The ocean's accent light (cyan in the sunlit seas, embers in the
      // volcanic ones).
      final glowC = Color.lerp(const Color(0xFF78F0FF), _pal.lichen, track.course.id == OceanId.sunlitShelf ? 0.0 : 0.85)!;
      for (final (w, a) in const [(26.0, 0.08), (10.0, 0.18), (3.0, 0.6)]) {
        _stroke
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round
          ..blendMode = BlendMode.plus
          ..color = glowC.withValues(alpha: a);
        canvas.drawPath(_path, _stroke);
      }
      _stroke.blendMode = BlendMode.srcOver;
      final len = cr.y1 - cr.y0;
      for (var k = 0; k < 12; k++) {
        final ly = cr.y0 + ((clock * 600 + k * len / 12) % len);
        final y = ly + off;
        if (y < ya || y > yb || !cam.project(cr.xAt(ly), y, cr.hAt(ly))) continue;
        g._glow.add(cam.px, cam.py, 16 * cam.ps, glowC.withValues(alpha: 0.8));
      }
    }

    _drawCables(canvas);
  }

  void _drawCables(Canvas canvas) {
    final sim = g.sim;
    // Braided plasma tethers: hook / harpoon in flight, then the tow line.
    for (final tt in sim.tethers) {
      if (!tt.active) continue;
      _tether(canvas, _rx(tt.owner), _ry(tt.owner) + 40, _rh(tt.owner), _rx(tt.target), _ry(tt.target) - 40, _rh(tt.target));
    }
    for (final sh in sim.shots) {
      if (!sh.active || sh.type != WeaponType.vortexTowHarpoon) continue;
      _tether(canvas, _rx(sh.owner), _ry(sh.owner) + 40, _rh(sh.owner), sh.x, sh.y, sh.h);
    }
    g._glow.flush(canvas);
  }

  void _drawSnow(Canvas canvas) {
    var nn = 0, nf = 0;
    for (var i = 0; i < _snowN; i++) {
      final x = _snow[i * 3] + math.sin(g._clock * 0.5 + i) * 6;
      final y = _snow[i * 3 + 1];
      final h = _snow[i * 3 + 2];
      if (!cam.project(x, y, h)) continue;
      if (cam.px < -10 || cam.px > cam.w + 10 || cam.py < -10 || cam.py > cam.hgt + 10) continue;
      if (cam.dz < 450) {
        _snowNear[nn * 2] = cam.px;
        _snowNear[nn * 2 + 1] = cam.py;
        nn++;
      } else {
        _snowFar[nf * 2] = cam.px;
        _snowFar[nf * 2 + 1] = cam.py;
        nf++;
      }
    }
    canvas.drawRawPoints(ui.PointMode.points, Float32List.sublistView(_snowFar, 0, nf * 2), _snowPaintFar);
    canvas.drawRawPoints(ui.PointMode.points, Float32List.sublistView(_snowNear, 0, nn * 2), _snowPaintNear);
  }
}

/// A sea giant gliding high over the course.
class _Creature3D {
  _Creature3D(this.name, this.y, this.h, this.x0, this.dir, this.speed, this.size, this.rot, this.flip);
  final bool flip;
  final String name;
  final double y;
  final double h;
  final double x0;
  final double dir;
  final double speed;
  final double size;
  final double rot;
}

/// One short-lived power-up model effect (see `_Trench3D.spawnFx`).
class _ModelFx {
  _ModelFx(this.p, this.part, this.x, this.y, this.h, this.born, this.life, this.r0, this.r1, this.follow, this.from, this.to,
      this.yaw, this.impact);
  final PowerUp p;
  final PowerUpPart part;
  final double x, y, h, born, life, r0, r1;
  final int follow, from, to;
  final double? yaw;
  final bool impact;
}

class _HitMarker {
  _HitMarker(this.racer, this.color);
  final int racer;
  final Color color;
  double born = 0;
  String label = '';
  late TextPainter painter;

  void set(String text, double now) {
    label = text;
    born = now;
    painter = TextPainter(
      text: TextSpan(
        text: text,
        style: GoogleFonts.exo2(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          fontStyle: FontStyle.italic,
          color: color,
          shadows: const [Shadow(color: Color(0xCC000000), blurRadius: 4, offset: Offset(0, 2))],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }
}
