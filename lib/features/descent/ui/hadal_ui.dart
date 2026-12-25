import 'package:hadal/core/ui/tap_gate.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:material_ui/material_ui.dart';

/// HADAL "Abyssal Premium" design system (playtest #5 UI redesign).
///
/// Console-racing presentation: heavy italic display type, slanted panels and
/// buttons with cut corners, layered deep-ocean surfaces with luminous edges,
/// light sweeps, and a living ocean backdrop. Same widget names as before so
/// every screen adopts the new look.
abstract final class HUi {
  // Surfaces
  static const Color ocean = Color(0xFF0E3A5C);
  static const Color oceanDeep = Color(0xFF071E33);
  static const Color night = Color(0xFF030B16);
  static const Color rim = Color(0xFF7FDCF2);
  static const Color ink = Color(0xFF020812);
  static const Color glass = Color(0xE60A1B2E);
  static const Color glassHi = Color(0xF0112B46);

  // Accents
  static const Color gold = Color(0xFFF2C873);
  static const Color goldDeep = Color(0xFFD9993B);
  static const Color goldLip = Color(0xFF7A3A00);
  static const Color teal = Color(0xFF29E3D0);
  static const Color tealDeep = Color(0xFF0A8FB8);
  static const Color tealLip = Color(0xFF033B52);
  static const Color coral = Color(0xFFFF5A6E);
  static const Color coralDeep = Color(0xFFD11A4A);
  static const Color coralLip = Color(0xFF5A0820);
  static const Color steel = Color(0xFF2A4F78);
  static const Color steelDeep = Color(0xFF142C48);
  static const Color steelLip = Color(0xFF07152A);
  static const Color violet = Color(0xFFA77BFF);
  static const Color white = Color(0xFFF4FAFF);
  static const Color mist = Color(0xFF8FA9BF);
  static const Color lumen = Color(0xFF3CF5B6);

  /// Heavy italic racing display face.
  static TextStyle display(double size, {Color color = white}) =>
      GoogleFonts.exo2(
        fontSize: size,
        color: color,
        height: 1.0,
        fontWeight: FontWeight.w900,
        fontStyle: FontStyle.italic,
        letterSpacing: size * 0.02,
      );

  static TextStyle body(
    double size, {
    Color color = white,
    FontWeight weight = FontWeight.w700,
  }) => GoogleFonts.exo2(
    fontSize: size,
    color: color,
    fontWeight: weight.value >= 700 ? FontWeight.w700 : FontWeight.w600,
    height: 1.3,
    letterSpacing: 0.2,
  );

  static void tap() {
    HadalAudioEngine.instance.playSfx(HadalSfx.uiTap, minGapMs: 60);
  }

  /// Slant used by buttons and panels (horizontal offset per unit height).
  static const double slant = 0.18;
}

// ------------------------------------------------------------------- shapes

/// Parallelogram leaning right, with the top-right and bottom-left corners
/// cut: the house shape of every control.
Path slantPath(Size s, {double slant = HUi.slant, double cut = 10}) {
  final w = s.width, h = s.height;
  final dx = h * slant;
  final c = math.min(cut, h * 0.4);
  return Path()
    ..moveTo(dx, 0)
    ..lineTo(w - c, 0)
    ..lineTo(w - dx * c / h, c)
    ..lineTo(w - dx, h)
    ..lineTo(c, h)
    ..lineTo(dx * c / h, h - c)
    ..close();
}

/// Panel outline: rectangle with two diagonal cut corners (top-left and
/// bottom-right), the signature "blade" panel.
Path bladePath(Size s, {double cut = 14}) {
  return Path()
    ..moveTo(cut, 0)
    ..lineTo(s.width, 0)
    ..lineTo(s.width, s.height - cut)
    ..lineTo(s.width - cut, s.height)
    ..lineTo(0, s.height)
    ..lineTo(0, cut)
    ..close();
}

class _PathClipper extends CustomClipper<Path> {
  const _PathClipper(this.build);
  final Path Function(Size) build;
  @override
  Path getClip(Size size) => build(size);
  @override
  bool shouldReclip(_PathClipper old) => true;
}

// --------------------------------------------------------------- typography

/// Display type: heavy italic caps with a crisp shadow and an optional
/// gradient sheen. (Replaces the old cartoon outline.)
class HText extends StatelessWidget {
  const HText(
    this.text, {
    super.key,
    this.size = 24,
    this.color = HUi.white,
    this.stroke = HUi.ink,
    this.strokeWidth,
    this.align = TextAlign.center,
    this.gradient,
    this.maxLines,
  });

  final String text;
  final double size;
  final Color color;
  final Color stroke;
  final double? strokeWidth;
  final TextAlign align;
  final Gradient? gradient;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final base = HUi.display(size);
    final shadows = [
      Shadow(
        color: const Color(0xCC000814),
        offset: Offset(0, size * 0.06),
        blurRadius: size * 0.12,
      ),
      if (color != HUi.white && color != HUi.mist)
        Shadow(color: color.withValues(alpha: 0.22), blurRadius: size * 0.4),
    ];
    final g =
        gradient ??
        LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(color, Colors.white, 0.45)!,
            color,
            Color.lerp(color, const Color(0xFF000000), 0.12)!,
          ],
          stops: const [0.0, 0.55, 1.0],
        );
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => g.createShader(r),
      child: Text(
        text.toUpperCase(),
        textAlign: align,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: base.copyWith(shadows: shadows),
      ),
    );
  }
}

/// Small spaced-out label (section captions, stat names).
class HLabel extends StatelessWidget {
  const HLabel(this.text, {super.key, this.size = 12, this.color = HUi.mist});
  final String text;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: GoogleFonts.exo2(
      fontSize: size,
      color: color,
      fontWeight: FontWeight.w700,
      letterSpacing: size * 0.22,
    ),
  );
}

// ------------------------------------------------------------------ buttons

enum ChunkyTone { gold, teal, coral, steel }

(Color, Color, Color) _toneColors(ChunkyTone t) => switch (t) {
  ChunkyTone.gold => (
    const Color(0xFFF7D894),
    const Color(0xFFCF9440),
    const Color(0xFFFFF4D8),
  ),
  ChunkyTone.teal => (
    const Color(0xFF52D9D0),
    const Color(0xFF15708F),
    const Color(0xFFD2FBF7),
  ),
  ChunkyTone.coral => (
    const Color(0xFFF2737F),
    const Color(0xFFA51D3C),
    const Color(0xFFFFD6DA),
  ),
  ChunkyTone.steel => (
    const Color(0xFF16304A),
    const Color(0xFF0A1726),
    const Color(0xFFB4CADB),
  ),
};

/// Premium slanted button: luminous gradient body, bright edge, a light sweep
/// that glides across it, and a satisfying press (scale + flash).
class ChunkyButton extends StatefulWidget {
  const ChunkyButton({
    super.key,
    required this.label,
    required this.onTap,
    this.tone = ChunkyTone.gold,
    this.icon,
    this.leading,
    this.height = 64,
    this.fontSize,
    this.sublabel,
    this.enabled = true,
  });

  final String label;
  final String? sublabel;
  final VoidCallback onTap;
  final ChunkyTone tone;
  final IconData? icon;
  final Widget? leading;
  final double height;
  final double? fontSize;
  final bool enabled;

  @override
  State<ChunkyButton> createState() => _ChunkyButtonState();
}

class _ChunkyButtonState extends State<ChunkyButton>
    with SingleTickerProviderStateMixin {
  bool _down = false;
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  Timer? _rest;

  /// One sweep, then five quiet seconds. A controller that keeps running makes
  /// the phone draw the whole page again for every picture, even while the
  /// light cannot be seen.
  void _shine() {
    _rest?.cancel();
    _rest = null;
    if (widget.tone == ChunkyTone.steel || !widget.enabled) return;
    _sweep.forward(from: 0).whenComplete(() {
      if (mounted) _rest = Timer(const Duration(seconds: 5), _shine);
    });
  }

  @override
  void initState() {
    super.initState();
    _shine();
  }

  @override
  void didUpdateWidget(ChunkyButton old) {
    super.didUpdateWidget(old);
    if (old.enabled != widget.enabled || old.tone != widget.tone) _shine();
  }

  @override
  void dispose() {
    _rest?.cancel();
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (a, b, edge) = _toneColors(widget.tone);
    final dark = widget.tone == ChunkyTone.steel;
    final fs = widget.fontSize ?? widget.height * 0.3;
    final textColor = widget.tone == ChunkyTone.gold
        ? const Color(0xFF231505)
        : HUi.white;
    Path shape(Size s) => slantPath(s, slant: 0.12, cut: widget.height * 0.16);
    return Opacity(
      opacity: widget.enabled ? 1 : 0.45,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: widget.enabled
            ? (_) {
                setState(() => _down = false);
                if (!TapGate.accept()) return;
                HapticFeedback.lightImpact();
                HUi.tap();
                widget.onTap();
              }
            : null,
        child: AnimatedScale(
          scale: _down ? 0.95 : 1,
          duration: const Duration(milliseconds: 90),
          child: SizedBox(
            height: widget.height,
            child: CustomPaint(
              painter: _GlowPainter(
                shape,
                dark ? const Color(0x00000000) : a.withValues(alpha: 0.22),
              ),
              child: ClipPath(
                clipper: _PathClipper(shape),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: _down
                              ? [Color.lerp(a, Colors.white, 0.25)!, a]
                              : [a, b],
                        ),
                      ),
                    ),
                    // Glass highlight on the upper half.
                    const Align(
                      alignment: Alignment.topCenter,
                      child: FractionallySizedBox(
                        heightFactor: 0.48,
                        widthFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x26FFFFFF), Color(0x00FFFFFF)],
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Light sweep.
                    AnimatedBuilder(
                      animation: _sweep,
                      builder: (_, _) {
                        final t = _sweep.value;
                        if (t == 0 || t == 1) return const SizedBox.shrink();
                        final x = -1.4 + t * 2.8;
                        return DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(x - 0.35, -1),
                              end: Alignment(x + 0.35, 1),
                              colors: const [
                                Color(0x00FFFFFF),
                                Color(0x30FFFFFF),
                                Color(0x00FFFFFF),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    CustomPaint(
                      painter: _EdgePainter(
                        shape,
                        edge.withValues(alpha: dark ? 0.32 : 0.75),
                      ),
                    ),
                    Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.height * 0.45,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.leading != null) ...[
                              widget.leading!,
                              const SizedBox(width: 10),
                            ],
                            if (widget.icon != null) ...[
                              Icon(
                                widget.icon,
                                color: textColor,
                                size: fs * 1.15,
                              ),
                              const SizedBox(width: 10),
                            ],
                            Flexible(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      widget.label.toUpperCase(),
                                      style: HUi.display(fs, color: textColor)
                                          .copyWith(
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: fs * 0.14,
                                            shadows: textColor == HUi.white
                                                ? const [
                                                    Shadow(
                                                      color: Color(0x99000000),
                                                      offset: Offset(0, 2),
                                                      blurRadius: 4,
                                                    ),
                                                  ]
                                                : null,
                                          ),
                                    ),
                                  ),
                                  if (widget.sublabel != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      // Numbers must never be cut off.
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          widget.sublabel!.toUpperCase(),
                                          maxLines: 1,
                                          style: GoogleFonts.exo2(
                                            fontSize: math.max(9.0, fs * 0.34),
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 1.2,
                                            color: textColor.withValues(
                                              alpha: 0.78,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EdgePainter extends CustomPainter {
  _EdgePainter(this.shape, this.color);
  final Path Function(Size) shape;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = shape(size);
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color,
            color.withValues(alpha: color.a * 0.25),
          ],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_EdgePainter old) => old.color != color;
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.shape, this.color);
  final Path Function(Size) shape;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = shape(size);
    canvas.drawPath(
      p.shift(const Offset(0, 6)),
      Paint()
        ..color = const Color(0x8C000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    if (color.a > 0.01) {
      canvas.drawPath(
        p,
        Paint()
          ..color = color.withValues(alpha: color.a * 0.7)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
    }
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.color != color;
}

/// Mode tile: a glowing hexagon with art inside and a caption.
class RoundModeButton extends StatefulWidget {
  const RoundModeButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.size = 86,
    this.badge,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;
  final double size;
  final String? badge;

  @override
  State<RoundModeButton> createState() => _RoundModeButtonState();
}

Path _hexPath(Size s) {
  final w = s.width, h = s.height;
  return Path()
    ..moveTo(w * 0.25, 0)
    ..lineTo(w * 0.75, 0)
    ..lineTo(w, h * 0.5)
    ..lineTo(w * 0.75, h)
    ..lineTo(w * 0.25, h)
    ..lineTo(0, h * 0.5)
    ..close();
}

class _RoundModeButtonState extends State<RoundModeButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) {
        setState(() => _down = false);
        if (!TapGate.accept()) return;
        HapticFeedback.lightImpact();
        HUi.tap();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? 0.92 : 1,
        duration: const Duration(milliseconds: 80),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                SizedBox(
                  width: s * 1.12,
                  height: s,
                  child: CustomPaint(
                    painter: _GlowPainter(
                      _hexPath,
                      HUi.rim.withValues(alpha: _down ? 0.35 : 0.0),
                    ),
                    child: ClipPath(
                      clipper: const _PathClipper(_hexPath),
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFF16406A),
                              Color(0xFF081C33),
                              Color(0xFF040E1C),
                            ],
                          ),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CustomPaint(
                              painter: _EdgePainter(
                                _hexPath,
                                HUi.rim.withValues(alpha: 0.6),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.all(s * 0.2),
                              child: widget.child,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.badge != null)
                  Positioned(
                    right: -6,
                    top: -4,
                    child: _Tag(widget.badge!, HUi.coralDeep),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            HLabel(widget.label, size: 12, color: HUi.white),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: _PathClipper((s) => slantPath(s, cut: 4)),
    child: Container(
      padding: const EdgeInsets.fromLTRB(9, 3, 9, 3),
      color: color,
      child: Text(
        text.toUpperCase(),
        style: HUi.display(11).copyWith(letterSpacing: 1),
      ),
    ),
  );
}

/// Resource readout: slanted dark capsule, glowing icon, bold value.
class ResourceChip extends StatelessWidget {
  const ResourceChip({
    super.key,
    required this.icon,
    required this.value,
    this.onTap,
    this.progress,
  });

  final Widget icon;
  final String value;
  final VoidCallback? onTap;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap == null
          ? null
          : () {
              if (TapGate.accept()) onTap!();
            },
      child: SizedBox(
        height: 38,
        child: ClipPath(
          clipper: _PathClipper((s) => slantPath(s, cut: 8)),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 0, 16, 0),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xEE0E2A45), Color(0xEE07172A)],
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(width: 26, height: 26, child: icon),
                const SizedBox(width: 8),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value, style: HUi.display(17)),
                    if (progress != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: SizedBox(
                          width: 60,
                          height: 3,
                          child: LinearProgressIndicator(
                            value: progress,
                            backgroundColor: const Color(0x33FFFFFF),
                            valueColor: const AlwaysStoppedAnimation(HUi.gold),
                          ),
                        ),
                      ),
                  ],
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.add_circle_rounded,
                    color: HUi.lumen,
                    size: 18,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Blade panel: deep layered glass with cut corners, a luminous gradient
/// edge, and a left-aligned title with an accent bar.
class RibbonPanel extends StatelessWidget {
  const RibbonPanel({
    super.key,
    required this.title,
    required this.child,
    this.tone = ChunkyTone.teal,
    this.padding = const EdgeInsets.fromLTRB(16, 34, 16, 16),
    this.titleSize = 30,
  });

  final String title;
  final Widget child;
  final ChunkyTone tone;
  final EdgeInsets padding;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final (a, b, _) = _toneColors(tone);
    final accent = tone == ChunkyTone.steel ? HUi.rim : a;
    final ts = titleSize * 0.82;
    return CustomPaint(
      painter: _GlowPainter(bladePath, const Color(0x00000000)),
      child: ClipPath(
        clipper: const _PathClipper(bladePath),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xF50D1E31), Color(0xF7081524), Color(0xFA050C17)],
            ),
          ),
          child: Stack(
            children: [
              // Soft accent light pooling from the top-left.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-0.9, -1.1),
                      radius: 1.1,
                      colors: [
                        accent.withValues(alpha: 0.07),
                        accent.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(painter: _BladeEdge(accent, b)),
              ),
              // Hairline under the title.
              Positioned(
                left: 26,
                right: 26,
                top: ts + 24,
                child: Container(
                  height: 1,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        accent.withValues(alpha: 0.45),
                        const Color(0x14FFFFFF),
                        const Color(0x00FFFFFF),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(top: ts + 26),
                child: Padding(
                  padding: padding.copyWith(top: math.max(6, padding.top - 26)),
                  child: child,
                ),
              ),
              Positioned(
                left: 26,
                top: 14,
                right: 16,
                child: Row(
                  children: [
                    Container(
                      width: 3,
                      height: ts * 0.9,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [a, b],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: HText(
                        title,
                        size: ts,
                        align: TextAlign.left,
                        maxLines: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BladeEdge extends CustomPainter {
  _BladeEdge(this.a, this.b);
  final Color a;
  final Color b;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      bladePath(size),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            a.withValues(alpha: 0.7),
            const Color(0x1FFFFFFF),
            const Color(0x33FFFFFF),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_BladeEdge old) => old.a != a;
}

/// Segmented stat bar.
class StatBar extends StatelessWidget {
  const StatBar({
    super.key,
    required this.label,
    required this.value,
    this.color = HUi.gold,
  });
  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    return Row(
      children: [
        SizedBox(width: 96, child: HLabel(label, size: 11)),
        Expanded(
          child: LayoutBuilder(
            builder: (_, c) {
              const n = 12;
              final w = (c.maxWidth - (n - 1) * 3) / n;
              return Row(
                children: [
                  for (var i = 0; i < n; i++) ...[
                    if (i > 0) const SizedBox(width: 3),
                    Transform(
                      transform: Matrix4.skewX(-0.3),
                      child: Container(
                        width: w,
                        height: 6,
                        decoration: BoxDecoration(
                          color: (i + 0.5) / n <= v
                              ? Color.lerp(color, Colors.white, i / n * 0.25)
                              : const Color(0x1AFFFFFF),
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Living deep-ocean backdrop for every menu: painted trench, drifting
/// caustic light, god rays, rising particles and a cinematic grade.
class OceanBackdrop extends StatefulWidget {
  const OceanBackdrop({
    super.key,
    required this.child,
    this.image = 'assets/images/bg_trench_backdrop.png',
  });
  final Widget child;
  final String image;

  @override
  State<OceanBackdrop> createState() => _OceanBackdropState();
}

class _OceanBackdropState extends State<OceanBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 40),
  )..repeat();

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: HUi.night),
        Opacity(
          opacity: 0.85,
          child: Image.asset(widget.image, fit: BoxFit.cover, cacheWidth: 900),
        ),
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _t,
            builder: (_, _) => CustomPaint(painter: _OceanFx(_t.value * 40)),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x9903101E), Color(0x2203101E), Color(0xDD020812)],
              stops: [0.0, 0.42, 1.0],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              radius: 1.05,
              colors: [Color(0x00000000), Color(0xAA000308)],
              stops: [0.55, 1.0],
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _OceanFx extends CustomPainter {
  _OceanFx(this.t);
  final double t;

  static double _h(int i, int s) {
    var x = (i * 374761393 + s * 668265263) & 0x7fffffff;
    x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff;
    return (x & 0xffff) / 65535.0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // God rays.
    final ray = Paint()..blendMode = BlendMode.plus;
    for (var i = 0; i < 6; i++) {
      final x = w * (0.08 + i * 0.17) + math.sin(t * 0.25 + i * 1.9) * w * 0.04;
      final a = 0.05 + 0.03 * math.sin(t * 0.5 + i);
      ray.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color.fromRGBO(140, 235, 255, a), const Color(0x0000FFFF)],
      ).createShader(Rect.fromLTWH(0, 0, w, h * 0.8));
      final p = Path()
        ..moveTo(x, 0)
        ..lineTo(x + w * 0.07, 0)
        ..lineTo(x + w * 0.16, h * 0.85)
        ..lineTo(x + w * 0.04, h * 0.85)
        ..close();
      canvas.drawPath(p, ray);
    }
    // Rising particles.
    final dot = Paint();
    for (var i = 0; i < 46; i++) {
      final depth = 0.3 + _h(i, 3) * 0.7;
      final x = (_h(i, 1) * w + math.sin(t * 0.6 + i) * 14) % w;
      final y = h - ((_h(i, 2) * h + t * 14 * depth) % (h + 20));
      dot.color = Color.fromRGBO(190, 245, 255, 0.10 + 0.25 * depth);
      canvas.drawCircle(Offset(x, y), 0.8 + 2.2 * depth, dot);
    }
  }

  @override
  bool shouldRepaint(_OceanFx old) => old.t != t;
}

/// Place badge: slanted plate in medal colours.
class PlaceMedal extends StatelessWidget {
  const PlaceMedal(this.place, {super.key, this.size = 44});
  final int place;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (a, b) = switch (place) {
      1 => (const Color(0xFFFFE27A), const Color(0xFFE09000)),
      2 => (const Color(0xFFF2F7FC), const Color(0xFF8CA2B8)),
      3 => (const Color(0xFFFFC08F), const Color(0xFFB0602A)),
      _ => (const Color(0xFF5D7D9C), const Color(0xFF2A4560)),
    };
    final dark = place <= 3;
    return SizedBox(
      width: size * 1.15,
      height: size,
      child: CustomPaint(
        painter: _GlowPainter(
          _hexPath,
          a.withValues(alpha: place == 1 ? 0.6 : 0.25),
        ),
        child: ClipPath(
          clipper: const _PathClipper(_hexPath),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [a, b],
              ),
            ),
            child: Center(
              child: Text(
                '$place',
                style: HUi.display(
                  size * 0.52,
                  color: dark ? const Color(0xFF201200) : HUi.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ surfaces

/// Blade-shaped card: layered deep glass, luminous gradient edge, optional
/// accent wash and "selected" glow. The building block for tiles and rows.
class HSurface extends StatelessWidget {
  const HSurface({
    super.key,
    required this.child,
    this.accent = HUi.rim,
    this.colors,
    this.cut = 14,
    this.padding = EdgeInsets.zero,
    this.selected = false,
    this.dim = false,
    this.onTap,
  });

  final Widget child;
  final Color accent;
  final List<Color>? colors;
  final double cut;
  final EdgeInsets padding;
  final bool selected;
  final bool dim;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    Path shape(Size s) => bladePath(s, cut: cut);
    final fill =
        colors ??
        (dim
            ? const [Color(0xCC0A1626), Color(0xCC050C17)]
            : const [Color(0xEE10243A), Color(0xF0091729), Color(0xF4060E1A)]);
    final body = CustomPaint(
      painter: _GlowPainter(
        shape,
        accent.withValues(alpha: selected ? 0.3 : 0.0),
      ),
      child: ClipPath(
        clipper: _PathClipper(shape),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: fill.length == 1 ? [fill[0], fill[0]] : fill,
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-1, -1.2),
                      radius: 1.3,
                      colors: [
                        accent.withValues(
                          alpha: dim ? 0.02 : (selected ? 0.14 : 0.06),
                        ),
                        accent.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _BladeEdge2(
                    shape,
                    accent.withValues(
                      alpha: dim ? 0.22 : (selected ? 0.95 : 0.5),
                    ),
                  ),
                ),
              ),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );
    if (onTap == null) return body;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (!TapGate.accept()) return;
        HapticFeedback.selectionClick();
        HUi.tap();
        onTap!();
      },
      child: body,
    );
  }
}

class _BladeEdge2 extends CustomPainter {
  _BladeEdge2(this.shape, this.c);
  final Path Function(Size) shape;
  final Color c;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      shape(size),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            c,
            c.withValues(alpha: c.a * 0.22),
            c.withValues(alpha: c.a * 0.45),
          ],
          stops: const [0.0, 0.6, 1.0],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_BladeEdge2 old) => old.c != c;
}

/// Small slanted icon button (back, close, info).
class HIconButton extends StatefulWidget {
  const HIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.size = 48,
    this.accent = HUi.rim,
    this.danger = false,
  });
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final Color accent;
  final bool danger;

  @override
  State<HIconButton> createState() => _HIconButtonState();
}

class _HIconButtonState extends State<HIconButton> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final a = widget.danger ? HUi.coral : widget.accent;
    Path shape(Size s) => slantPath(s, cut: s.height * 0.26);
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) {
        setState(() => _down = false);
        if (!TapGate.accept()) return;
        HapticFeedback.lightImpact();
        HUi.tap();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? 0.9 : 1,
        duration: const Duration(milliseconds: 80),
        child: SizedBox(
          width: widget.size * 1.2,
          height: widget.size,
          child: CustomPaint(
            painter: _GlowPainter(shape, const Color(0x00000000)),
            child: ClipPath(
              clipper: _PathClipper(shape),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: widget.danger
                        ? const [Color(0xFFE0284E), Color(0xFF6A0A22)]
                        : const [Color(0xF0132A42), Color(0xF0081525)],
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(
                      painter: _EdgePainter(shape, a.withValues(alpha: 0.7)),
                    ),
                    Icon(
                      widget.icon,
                      color: HUi.white,
                      size: widget.size * 0.48,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Slanted tag / pill (class labels, counters, prices).
class HPill extends StatelessWidget {
  const HPill({
    super.key,
    required this.child,
    this.color = HUi.rim,
    this.filled = false,
    this.padding = const EdgeInsets.fromLTRB(12, 5, 14, 5),
  });
  final Widget child;
  final Color color;
  final bool filled;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    Path shape(Size s) => slantPath(s, cut: math.min(8.0, s.height * 0.3));
    return CustomPaint(
      painter: filled
          ? _GlowPainter(shape, color.withValues(alpha: 0.12))
          : null,
      child: ClipPath(
        clipper: _PathClipper(shape),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: filled
                  ? [
                      Color.lerp(color, Colors.white, 0.2)!,
                      color,
                      Color.lerp(color, Colors.black, 0.3)!,
                    ]
                  : const [Color(0xE60E2440), Color(0xE6061322)],
            ),
          ),
          child: CustomPaint(
            painter: filled
                ? null
                : _EdgePainter(shape, color.withValues(alpha: 0.75)),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}
