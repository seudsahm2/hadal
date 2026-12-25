part of 'descent_game.dart';

/// Where a guardian comes from: the mouth of a cave, or open water.
typedef GuardianDen = ({double x, double y, double h, bool cave});

/// There is a cave only where rock walls or the wreck stand beside the route.
GuardianDen guardianDen(TrenchTrack track, ReefDragon d) {
  // The jaws wake at the station, so the cave opens behind the head.
  final s = d.station + _ReefGuardian.headLength;
  final p = ((s / 200).floor() * 200.0 + 100) % 41200;
  if (!_ShelfSection.walled(p) && (p < 17800 || p > 18700)) {
    return (x: d.xAt(0), y: d.station, h: d.hAt(0), cave: false);
  }
  final left = track.leftAt(s), right = track.rightAt(s);
  final floor = track.floorAt(s) - 32;
  return (
    // The middle of the hole that _ShelfSection builds.
    x: (left + right) / 2 + d.side * ((right - left) / 2 + 80),
    y: s,
    h: floor + 78 * (track.ceilAt(s) - floor + 44) / 384,
    cave: true,
  );
}

/// How far a guardian is from its swim line, 1 in the cave and 0 beside it,
/// for the part of its body that has come [out] this far. It is on the line
/// before anyone can aim at it, so a shot goes where the jaws are seen.
double guardianAside(double out) {
  final u = (out / 130).clamp(0.0, 1.0);
  return 1 - u * u * (3 - 2 * u);
}

/// What a guardian does to the water: fish that flee its den, silt that
/// bursts out with it, bubbles along its swim and debris where it bites.
///
/// Every speck is worked out from the race clock and the guardian alone.
/// Pilots, spectators and a phone that comes back into the race all see the
/// same water, and nothing is kept between two pictures.
class _GuardianWater {
  static const _puff = 0, _bubble = 1, _fish = 2, _shard = 3, _cell = 64.0;
  static const _room = 72;
  final _place = Float32List(_room * 4), _cut = Float32List(_room * 4);
  final _tint = Int32List(_room);
  final _paint = Paint()..filterQuality = FilterQuality.low;
  late final ui.Image _sheet = _bake();
  int _n = 0;

  /// Around the den: before it wakes, as it breaks out and shortly after.
  void around(Canvas cv, Cam3D c, GuardianDen den, ReefDragon d, double t, double load) {
    final awake = d.wokeAt.isFinite ? t - d.wokeAt : -1.0;
    final y = den.y, rush = awake < 0 ? 0.0 : 1 - math.exp(-2.6 * awake);
    // Loose silt hangs in the still water and is thrown clear by the rush.
    for (var i = 0; i < _count(14, load); i++) {
      final a = hash01(i, 11) * 6.28 + t * .13;
      final r = 40 + 90 * hash01(i, 12) + 170 * rush;
      _add(
        c,
        den.x + math.cos(a) * r,
        y - 20 - 90 * hash01(i, 13) - 60 * rush,
        den.h + math.sin(a) * r * .55,
        4 + 4 * hash01(i, 14),
        a * 2,
        i.isEven ? _shard : _puff,
        0xff86aaa0,
        .55,
      );
    }
    final gone = (awake / 1.5).clamp(0.0, 1.0);
    if (gone < 1) {
      final middle = den.x + (d.xAt(0) - den.x) * (den.cave ? .55 : .2);
      for (var i = 0; i < _count(24, load); i++) {
        final lap = t * (.8 + .5 * hash01(i, 21)) + i * 2.4;
        // Off to either side, a little up or down.
        final away = (i.isEven ? 0 : math.pi) + 1.4 * (hash01(i, 22) - .5);
        final dash = rush * (190 + 210 * hash01(i, 23));
        final co = math.cos(lap), si = math.sin(lap);
        final flee = awake < 0 ? 0.0 : math.min(1.0, awake * 7);
        _add(
          c,
          middle + co * (46 + 34 * hash01(i, 24)) + math.cos(away) * dash,
          y - 70 + si * 40 - dash * .5,
          den.h + 34 + 38 * hash01(i, 25) + 9 * si + math.sin(away) * dash * .7,
          19,
          // They circle calmly, then all turn away from the den at once.
          (si > 0 ? math.pi : 0) * (1 - flee) -
              away * flee +
              .2 * math.sin(t * (12 + 14 * flee) + i),
          _fish,
          i % 3 == 0 ? 0xffd9f4e4 : 0xff9ed3cf,
          1 - gone * gone,
        );
      }
    }
    if (awake >= 0 && awake < 2.6) {
      final fade = 1 - awake / 2.6;
      for (var i = 0; i < _count(16, load); i++) {
        final a = 6.28 * hash01(i, 31), r = rush * (45 + 125 * hash01(i, 32));
        _add(
          c,
          den.x + math.cos(a) * r - (den.cave ? d.side * 90 * rush : 0),
          y - 10 - rush * 130 * hash01(i, 33),
          den.h + math.sin(a) * r * .6 + 16 * awake,
          (30 + 34 * hash01(i, 34)) * (.5 + rush),
          a + awake * .4,
          _puff,
          i % 3 == 0 ? 0xffc6d6bd : 0xff7fa9a4,
          .62 * fade * fade,
        );
      }
    }
    _flush(cv);
  }

  /// Bubbles shed by the swimming body. Each stays where it was born.
  void wake(Canvas cv, Cam3D c, ReefDragon d, double t, double load) {
    final awake = t - d.wokeAt;
    if (awake < 0) return;
    const every = .045, life = 1.1;
    final step = load > .8 ? 2 : 1;
    final newest = (awake / every).floor();
    for (var i = newest - newest % step; i >= 0; i -= step) {
      final born = i * every, old = awake - born;
      if (old > life) break;
      final a = 6.28 * hash01(i, 41);
      final r = 52 + 46 * old;
      _add(
        c,
        d.xAt(born) + math.cos(a) * r,
        d.station - d.swimSpeed * born + 90,
        d.hAt(born) + math.sin(a) * r * .8 + 60 * old,
        5 + 8 * hash01(i, 42),
        0,
        _bubble,
        0xffd3fbff,
        .8 * d.fade * (1 - old / life),
      );
    }
    _flush(cv);
  }

  /// Shards and silt knocked loose where the jaws close.
  void bite(Canvas cv, Cam3D c, ReefDragon d, double t, double load) {
    final old = t - d.strikeAt - ReefDragon.strikeTime * .6;
    if (old < 0 || old > .9) return;
    final then = d.strikeAt - d.wokeAt, out = 1 - math.exp(-4.5 * old);
    final fade = 1 - old / .9;
    for (var i = 0; i < _count(18, load); i++) {
      final a = 6.28 * hash01(i, 51), r = out * (70 + 120 * hash01(i, 52));
      final silt = i % 3 == 0;
      _add(
        c,
        d.xAt(then) + math.cos(a) * r,
        d.station - d.swimSpeed * then - 20 + 60 * out * hash01(i, 53),
        d.hAt(then) + math.sin(a) * r * .8 - (silt ? 0 : 45 * old * old),
        silt ? 26 + 46 * out : 6 + 7 * hash01(i, 54),
        a + old * (silt ? .5 : 9 * hash01(i, 55)),
        silt ? _puff : _shard,
        silt ? 0xffa9c3b6 : 0xffe5dfc2,
        (silt ? .45 : 1) * fade,
      );
    }
    _flush(cv);
  }

  static int _count(int full, double load) => (full * (1 - .6 * load)).round();

  void _add(
    Cam3D c,
    double x,
    double y,
    double h,
    double size,
    double turn,
    int cell,
    int rgb,
    double alpha,
  ) {
    if (_n == _room || alpha <= .02 || !c.project(x, y, h)) return;
    // Thins out before it can fill the picture right in front of the ship.
    final a =
        alpha *
        ((c.dz - 105) / 130).clamp(0.0, 1.0) *
        ((1750 - c.dz) / 350).clamp(0.0, 1.0);
    final scale = 2 * size * c.ps / _cell, pad = size * c.ps * 1.5;
    if (a <= .02 ||
        c.px < -pad ||
        c.px > c.w + pad ||
        c.py < -pad ||
        c.py > c.hgt + pad) {
      return;
    }
    final co = scale * math.cos(turn), si = scale * math.sin(turn);
    final o = _n * 4;
    _place[o] = co;
    _place[o + 1] = si;
    _place[o + 2] = c.px - (co - si) * _cell / 2;
    _place[o + 3] = c.py - (si + co) * _cell / 2;
    _cut[o] = cell * _cell;
    _cut[o + 1] = 0;
    _cut[o + 2] = (cell + 1) * _cell;
    _cut[o + 3] = _cell;
    final fog = ((c.dz - 520) / 1450).clamp(0.0, 1.0);
    _tint[_n++] =
        ((a * 255).round() << 24) |
        (_ReefGuardian.mix(rgb, 0xff1a6681, fog) & 0xffffff);
  }

  void _flush(Canvas cv) {
    if (_n == 0) return;
    cv.drawRawAtlas(
      _sheet,
      Float32List.sublistView(_place, 0, _n * 4),
      Float32List.sublistView(_cut, 0, _n * 4),
      Int32List.sublistView(_tint, 0, _n),
      BlendMode.modulate,
      null,
      _paint,
    );
    _n = 0;
  }

  static ui.Image _bake() {
    final rec = ui.PictureRecorder();
    final cv = Canvas(rec), p = Paint();
    // Silt: a few soft lobes, so that it never reads as a disc.
    for (final (x, y, r, a) in const [
      (32.0, 32.0, 28.0, .5),
      (22.0, 26.0, 17.0, .4),
      (42.0, 24.0, 16.0, .4),
      (38.0, 42.0, 19.0, .4),
      (20.0, 41.0, 15.0, .35),
    ]) {
      final o = Offset(x, y);
      p.shader = ui.Gradient.radial(o, r, [
        Color.fromRGBO(255, 255, 255, a),
        const Color(0x00ffffff),
      ]);
      cv.drawCircle(o, r, p);
    }
    p.shader = null;
    cv
      ..drawCircle(const Offset(96, 32), 23, p..color = const Color(0x52ffffff))
      ..drawCircle(const Offset(87, 23), 6, p..color = const Color(0xffffffff))
      ..drawPath(
        Path()
          ..moveTo(188, 32)
          ..quadraticBezierTo(166, 15, 144, 30)
          ..lineTo(131, 20)
          ..quadraticBezierTo(137, 32, 131, 44)
          ..lineTo(144, 34)
          ..quadraticBezierTo(166, 49, 188, 32)
          ..close(),
        p,
      )
      ..drawCircle(const Offset(178, 29), 2.4, p..color = const Color(0xff10303c))
      ..drawPath(
        Path()
          ..moveTo(201, 38)
          ..lineTo(214, 12)
          ..lineTo(244, 22)
          ..lineTo(250, 44)
          ..lineTo(222, 54)
          ..close(),
        p..color = const Color(0xffffffff),
      )
      ..drawPath(
        Path()
          ..moveTo(201, 38)
          ..lineTo(226, 32)
          ..lineTo(250, 44)
          ..lineTo(222, 54)
          ..close(),
        p..color = const Color(0xff9aa79e),
      );
    final picture = rec.endRecording();
    final image = picture.toImageSync(256, 64);
    picture.dispose();
    return image;
  }
}
