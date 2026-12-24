part of 'descent_game.dart';

/// Bell and subumbrella are shared across the shoal. Only the soft tissue
/// and extended fishing tentacles need to move independently per frame.
class _CrownJelly {
  static final _bell = _makeBell();
  final _filaments = Path(), _ribbons = Path();
  final _ink = Paint()..strokeCap = StrokeCap.round;

  final _membrane = Paint()..filterQuality = FilterQuality.low;
  static ui.Image _makeBell() {
    final recorder = ui.PictureRecorder();
    final cv = Canvas(recorder)
      ..translate(160, 180)
      ..scale(94.0);
    final paint = Paint();
    const white = Color(0xffe2faff);
    void lens(Rect box, List<Color> colors) {
      paint
        ..style = PaintingStyle.fill
        ..shader = ui.Gradient.radial(
          box.center,
          box.width * .52,
          colors,
          const [0, .56, 1],
        );
      cv.drawOval(box, paint);
    }

    lens(const Rect.fromLTRB(-1.62, -1.87, 1.62, 1.37), const [
      Color(0x9bff78c2),
      Color(0x446451ef),
      Color(0x004352ed),
    ]);
    lens(const Rect.fromLTRB(-.95, -.33, .95, .43), const [
      Color(0xd5ff936b),
      Color(0xdcab387e),
      Color(0x998259e3),
    ]);
    final shell = Path()
      ..moveTo(-1, .04)
      ..cubicTo(-1.06, -1.29, .98, -1.4, 1, .04)
      ..cubicTo(.78, .35, -.78, .35, -1, .04);
    paint.shader = ui.Gradient.radial(
      const Offset(-.17, -.15),
      1.18,
      const [
        Color(0x39467adb),
        Color(0x815945b2),
        Color(0xa7938cfa),
        Color(0xe5ffc1e7),
        Color(0xcd9afcff),
      ],
      const [0, .48, .65, .84, 1],
    );
    cv.drawPath(shell, paint);
    cv.save();
    cv.clipPath(shell);
    for (var j = -6; j <= 6; j++) {
      final x = j / 6;
      final vein = Path()
        ..moveTo(.06, -.94)
        ..cubicTo(x * .68, -.92, 1.1 * x, -.46, x, .3 - .22 * x * x);
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = .016
        ..shader = ui.Gradient.linear(
          const Offset(0, -.9),
          const Offset(0, .27),
          const [Color(0xa7e7fffd), Color(0x308bd4ff), Color(0xe6ffd9ff)],
          const [0, .53, 1],
        );
      cv.drawPath(vein, paint);
    }
    paint
      ..shader = null
      ..style = PaintingStyle.fill;
    for (var i = 0; i < 87; i++) {
      final a = i * 2.39996, r = .95 * math.sqrt((i + .5) / 87);
      paint.color = i % 4 == 0 ? white : const Color(0x85fff4fc);
      cv.drawCircle(
        Offset(r * math.cos(a), -.16 + .8 * r * math.sin(a)),
        .004 + .009 * (i % 3),
        paint,
      );
    }
    cv.restore();
    for (final s in [-1.0, 1.0]) {
      for (var j = 0; j < 2; j++) {
        cv.save();
        cv.translate(s * (.12 + j * .195), -.31 + j * .12);
        cv.rotate(s * (.46 + j * .25));
        lens(const Rect.fromLTRB(-.18, -.185, .18, .185), const [
          Color(0xbcf26379),
          Color(0xffffc49a),
          Color(0x0dff658a),
        ]);
        cv.restore();
      }
    }
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = .019
      ..shader = null
      ..color = const Color(0xc5c8f6ff);
    cv.drawPath(shell, paint);
    for (var i = 0; i < 18; i++) {
      final x = (i - 9) / 9.0;
      final h = .20 - .18 * x * x;
      paint
        ..strokeWidth = .032
        ..color = const Color(0xf5ffcae1);
      cv.drawPath(
        Path()
          ..moveTo(x, h)
          ..quadraticBezierTo(x + .051, h + .102, x + .112, h - .039 * x),
        paint,
      );
    }
    paint
      ..style = PaintingStyle.fill
      ..color = white;
    cv.drawOval(const Rect.fromLTRB(-.46, -.803, -.25, -.728), paint);
    final pic = recorder.endRecording();
    final image = pic.toImageSync(320, 320);
    pic.dispose();
    return image;
  }

  void draw(Canvas cv, double time, int index, double pixels) {
    final a = time * 3.22 + index * 2.3;
    final thrust = math.sin(a);
    final wide = .96 - .115 * thrust;
    cv.save();
    cv.rotate(.14 * math.sin(a * .41));
    if (pixels > 3) {
      _filaments.reset();
      _ribbons.reset();
      for (var i = -7; i <= 7; i++) {
        final x = i * .126;
        final root = wide * x;
        final len =
            .85 + (.44 + .86 * math.cos(i * 11.38)) * .48 + .72 * (1 - x.abs());
        final path = i.abs() < 3 ? _ribbons : _filaments;
        path.moveTo(root, .015);
        for (var j = 1; j <= 9; j++) {
          final u = j / 9;
          final sway =
              math.sin(a - 5 * u + i * .85) * .19 +
              math.sin(a * 1.7 - u * 13 + i) * .056;
          path.lineTo(
            root * (1 - .25 * u) + u * sway,
            .02 + u * len + .036 * math.cos(a - u * 6),
          );
        }
      }
      _ink
        ..style = PaintingStyle.stroke
        ..shader = null
        ..strokeWidth = .025
        ..color = const Color(0xb8fec0d9);
      cv.drawPath(_filaments, _ink);
      _ink
        ..strokeWidth = .104
        ..color = const Color(0xacce73dc);
      cv.drawPath(_ribbons, _ink);
      _ink
        ..strokeWidth = .042
        ..color = const Color(0xfaffa994);
      cv.drawPath(_ribbons, _ink);
    }
    cv.scale(wide, 1 + .11 * thrust);
    cv.drawImageRect(
      _bell,
      const Rect.fromLTWH(0, 0, 320, 320),
      const Rect.fromLTWH(-160 / 94, -180 / 94, 320 / 94, 320 / 94),
      _membrane,
    );
    cv.restore();
  }
}
