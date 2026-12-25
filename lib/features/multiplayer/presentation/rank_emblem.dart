import 'dart:math' as math;

import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/multiplayer/domain/pilot_rank.dart';
import 'package:material_ui/material_ui.dart';

/// The badge of a rank, drawn so that it stays sharp at every size. Higher
/// ranks carry more fins at the side and are told apart by shape, not only by
/// colour.
class RankEmblem extends StatelessWidget {
  const RankEmblem(this.rank, {super.key, this.size = 40, this.shine = 0});
  final PilotRank rank;
  final double size;

  /// Light passing over the badge, from 0 to 1. None at either end.
  final double shine;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${rank.label} rank',
    child: CustomPaint(
      size: Size.square(size),
      painter: _EmblemPainter(rank, shine),
    ),
  );
}

const _metal = {
  PilotRank.reef: Color(0xFF93A9BC),
  PilotRank.current: Color(0xFF62B9EC),
  PilotRank.trench: Color(0xFF2FD0BE),
  PilotRank.abyss: Color(0xFF6C8BFF),
  PilotRank.kraken: HUi.violet,
  PilotRank.leviathan: Color(0xFFFF7180),
  PilotRank.elite: HUi.gold,
  PilotRank.sovereign: Color(0xFFFFF0C2),
};

class _EmblemPainter extends CustomPainter {
  const _EmblemPainter(this.rank, this.shine);
  final PilotRank rank;
  final double shine;

  static Path _shield(double inset) {
    final i = inset;
    return Path()
      ..moveTo(50, 6 + i * 1.2)
      ..lineTo(80 - i, 20 + i * .6)
      ..lineTo(76 - i, 64)
      ..lineTo(50, 95 - i * 1.4)
      ..lineTo(24 + i, 64)
      ..lineTo(20 + i, 20 + i * .6)
      ..close();
  }

  static void _wave(Path p, double y, [double w = 20]) => p
    ..moveTo(50 - w, y)
    ..cubicTo(50 - w * .5, y - 11, 50 - w * .4, y - 11, 50, y)
    ..cubicTo(50 + w * .4, y + 11, 50 + w * .5, y + 11, 50 + w, y);

  static void _notch(Path p, double y, [double w = 18, double deep = 18]) => p
    ..moveTo(50 - w, y)
    ..lineTo(50, y + deep)
    ..lineTo(50 + w, y);

  /// The sign inside, as lines or as a filled shape.
  (Path, bool) get _sign {
    final p = Path();
    switch (rank) {
      case PilotRank.reef:
        _wave(p, 48);
      case PilotRank.current:
        _wave(p, 38);
        _wave(p, 56, 17);
      case PilotRank.trench:
        _wave(p, 33);
        _notch(p, 50);
      case PilotRank.abyss:
        _notch(p, 26, 19);
        _notch(p, 41, 16, 16);
        _notch(p, 56, 11, 12);
      case PilotRank.kraken:
        p
          ..moveTo(50, 26)
          ..lineTo(50, 74);
        for (final s in [-1.0, 1.0]) {
          p
            ..moveTo(50 + 5 * s, 28)
            ..cubicTo(50 + 9 * s, 52, 50 + 25 * s, 50, 50 + 19 * s, 36)
            ..moveTo(50 + 3 * s, 50)
            ..cubicTo(50 + 8 * s, 70, 50 + 20 * s, 66, 50 + 15 * s, 57);
        }
      case PilotRank.leviathan:
        // Open jaws.
        p
          ..moveTo(30, 28)
          ..lineTo(70, 28)
          ..lineTo(66, 48)
          ..lineTo(59, 36)
          ..lineTo(50, 52)
          ..lineTo(41, 36)
          ..lineTo(34, 48)
          ..close()
          ..moveTo(35, 60)
          ..lineTo(43, 68)
          ..lineTo(50, 58)
          ..lineTo(57, 68)
          ..lineTo(65, 60)
          ..lineTo(50, 80)
          ..close();
        return (p, true);
      case PilotRank.elite:
        for (var i = 0; i < 8; i++) {
          final r = i.isEven ? 26.0 : 9.0, a = i * math.pi / 4 - math.pi / 2;
          final x = 50 + r * math.cos(a) * .85, y = 49 + r * math.sin(a);
          i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
        }
        p.close();
        return (p, true);
      case PilotRank.sovereign:
        // A crown over a spearhead.
        p
          ..moveTo(29, 27)
          ..lineTo(40, 38)
          ..lineTo(50, 21)
          ..lineTo(60, 38)
          ..lineTo(71, 27)
          ..lineTo(66, 51)
          ..lineTo(34, 51)
          ..close()
          ..moveTo(38, 58)
          ..lineTo(62, 58)
          ..lineTo(50, 81)
          ..close();
        return (p, true);
    }
    return (p, false);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    final metal = _metal[rank]!;
    final dark = Color.lerp(metal, HUi.night, .62)!;
    final light = Color.lerp(metal, Colors.white, .45)!;
    const box = Rect.fromLTWH(0, 0, 100, 100);
    final steel = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [light, metal, dark],
      stops: const [0, .45, 1],
    ).createShader(box);

    // One pair of fins for every second rank.
    for (var i = 0; i < rank.index ~/ 2; i++) {
      final y = 27.0 + i * 14, reach = 17.0 - i * 3;
      for (final s in [-1.0, 1.0]) {
        canvas.drawPath(
          Path()
            ..moveTo(50 + 29 * s, y)
            ..lineTo(50 + (31 + reach) * s, y - 9)
            ..lineTo(50 + (28 + reach * .55) * s, y + 9)
            ..lineTo(50 + 28 * s, y + 10)
            ..close(),
          Paint()..shader = steel,
        );
      }
    }
    final outer = _shield(0);
    canvas
      ..drawPath(outer, Paint()..shader = steel)
      ..drawPath(
        _shield(5),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(metal, HUi.night, .72)!, HUi.night],
          ).createShader(box),
      );
    final (sign, filled) = _sign;
    canvas.drawPath(
      sign,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [light, metal],
        ).createShader(box)
        ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    if (shine <= 0 || shine >= 1) return;
    final x = -40 + 180 * shine;
    canvas
      ..clipPath(outer)
      ..drawPath(
        Path()
          ..moveTo(x, 0)
          ..lineTo(x + 18, 0)
          ..lineTo(x - 12, 100)
          ..lineTo(x - 30, 100)
          ..close(),
        Paint()..color = Colors.white.withValues(alpha: .55),
      );
  }

  @override
  bool shouldRepaint(_EmblemPainter old) =>
      old.rank != rank || old.shine != shine;
}
