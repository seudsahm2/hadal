import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:material_ui/material_ui.dart';

/// HADAL "Abyss Arcade" design system: chunky pressable buttons, outlined
/// display type, ribbon panels and resource chips (playtest #1 UI redesign).
abstract final class HUi {
  // Surfaces
  static const Color ocean = Color(0xFF0B4F7A);
  static const Color oceanDeep = Color(0xFF062A45);
  static const Color night = Color(0xFF041726);
  static const Color rim = Color(0xFF6FE3FF);
  static const Color ink = Color(0xFF041A2C);

  // Accents
  static const Color gold = Color(0xFFFFD25A);
  static const Color goldDeep = Color(0xFFF59E0B);
  static const Color goldLip = Color(0xFFA85A06);
  static const Color teal = Color(0xFF34E1C8);
  static const Color tealDeep = Color(0xFF0F9C88);
  static const Color tealLip = Color(0xFF0A5D52);
  static const Color coral = Color(0xFFFF7A6B);
  static const Color coralDeep = Color(0xFFE0453A);
  static const Color coralLip = Color(0xFF8E241C);
  static const Color steel = Color(0xFF3C6A92);
  static const Color steelDeep = Color(0xFF214A6E);
  static const Color steelLip = Color(0xFF102C45);
  static const Color white = Color(0xFFF7FBFF);
  static const Color mist = Color(0xFFB7D6EA);
  static const Color lumen = Color(0xFF3CF5B6);

  static TextStyle display(double size, {Color color = white}) =>
      GoogleFonts.lilitaOne(fontSize: size, color: color, height: 1.0, letterSpacing: 0.5);

  static TextStyle body(double size, {Color color = white, FontWeight weight = FontWeight.w700}) =>
      GoogleFonts.nunito(fontSize: size, color: color, fontWeight: weight, height: 1.3);

  static void tap() {
    HadalAudioEngine.instance.playSfx(HadalSfx.uiTap, minGapMs: 60);
  }
}

/// Bold outlined game type (fill + dark stroke + soft drop shadow).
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
    final sw = strokeWidth ?? (size / 7).clamp(2.0, 7.0);
    final base = HUi.display(size);
    return Stack(
      children: [
        Text(
          text,
          textAlign: align,
          maxLines: maxLines,
          style: base.copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = sw
              ..strokeJoin = StrokeJoin.round
              ..color = stroke,
            shadows: [Shadow(color: Colors.black.withValues(alpha: 0.45), offset: Offset(0, sw * 0.7), blurRadius: 2)],
          ),
        ),
        Text(
          text,
          textAlign: align,
          maxLines: maxLines,
          style: gradient == null
              ? base.copyWith(color: color)
              : base.copyWith(
                  foreground: Paint()
                    ..shader = gradient!.createShader(Rect.fromLTWH(0, 0, size * text.length * 0.6, size)),
                ),
        ),
      ],
    );
  }
}

enum ChunkyTone { gold, teal, coral, steel }

/// Physical-feeling button: raised face over a darker lip; sinks when pressed.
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

class _ChunkyButtonState extends State<ChunkyButton> {
  bool _down = false;

  (Color, Color, Color) get _colors => switch (widget.tone) {
    ChunkyTone.gold => (HUi.gold, HUi.goldDeep, HUi.goldLip),
    ChunkyTone.teal => (HUi.teal, HUi.tealDeep, HUi.tealLip),
    ChunkyTone.coral => (HUi.coral, HUi.coralDeep, HUi.coralLip),
    ChunkyTone.steel => (HUi.steel, HUi.steelDeep, HUi.steelLip),
  };

  @override
  Widget build(BuildContext context) {
    final (top, bottom, lip) = _colors;
    const lipH = 7.0;
    final press = _down ? lipH - 2 : 0.0;
    final fs = widget.fontSize ?? widget.height * 0.40;
    return Opacity(
      opacity: widget.enabled ? 1 : 0.5,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: widget.enabled
            ? (_) {
                setState(() => _down = false);
                HapticFeedback.lightImpact();
                HUi.tap();
                widget.onTap();
              }
            : null,
        child: SizedBox(
          height: widget.height + lipH,
          child: Stack(
            children: [
              // Lip (the button's "thickness").
              Positioned(
                left: 0,
                right: 0,
                top: lipH,
                bottom: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: lip,
                    borderRadius: BorderRadius.circular(widget.height * 0.32),
                    boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 10, offset: Offset(0, 4))],
                  ),
                ),
              ),
              AnimatedPositioned(
                duration: const Duration(milliseconds: 60),
                left: 0,
                right: 0,
                top: press,
                height: widget.height,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(widget.height * 0.32),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color.lerp(top, Colors.white, 0.18)!, top, bottom],
                      stops: const [0.0, 0.45, 1.0],
                    ),
                    border: Border.all(color: Color.lerp(top, Colors.white, 0.55)!, width: 2),
                  ),
                  child: Stack(
                    children: [
                      // Glossy top highlight.
                      Positioned(
                        left: 10,
                        right: 10,
                        top: 4,
                        height: widget.height * 0.36,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(widget.height * 0.25),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.white.withValues(alpha: 0.38), Colors.white.withValues(alpha: 0.0)],
                            ),
                          ),
                        ),
                      ),
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.leading != null) ...[widget.leading!, const SizedBox(width: 10)],
                              if (widget.icon != null) ...[
                                Icon(widget.icon, color: HUi.white, size: fs * 1.1, shadows: const [Shadow(color: HUi.ink, blurRadius: 3, offset: Offset(0, 2))]),
                                const SizedBox(width: 10),
                              ],
                              Flexible(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    FittedBox(fit: BoxFit.scaleDown, child: HText(widget.label, size: fs, stroke: lip)),
                                    if (widget.sublabel != null)
                                      Text(
                                        widget.sublabel!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: HUi.body(fs * 0.38, color: Colors.white.withValues(alpha: 0.92), weight: FontWeight.w800),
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
            ],
          ),
        ),
      ),
    );
  }
}

/// Big round mode button with art and an outlined label underneath.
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
                Container(
                  width: s,
                  height: s,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(
                      center: Alignment(-0.3, -0.4),
                      colors: [Color(0xFF2A8BC4), HUi.ocean, HUi.oceanDeep],
                      stops: [0.0, 0.55, 1.0],
                    ),
                    border: Border.all(color: HUi.rim, width: 3),
                    boxShadow: const [
                      BoxShadow(color: Color(0x99000000), blurRadius: 12, offset: Offset(0, 6)),
                      BoxShadow(color: Color(0x446FE3FF), blurRadius: 18),
                    ],
                  ),
                  child: ClipOval(child: Padding(padding: EdgeInsets.all(s * 0.14), child: widget.child)),
                ),
                if (widget.badge != null)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: HUi.coralDeep,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: HText(widget.badge!, size: 13, stroke: HUi.coralLip),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            HText(widget.label, size: 17),
          ],
        ),
      ),
    );
  }
}

/// Resource pill (icon overlapping the left edge, bold value).
class ResourceChip extends StatelessWidget {
  const ResourceChip({super.key, required this.icon, required this.value, this.onTap, this.progress});

  final Widget icon;
  final String value;
  final VoidCallback? onTap;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        height: 42,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.centerLeft,
          children: [
            Container(
              margin: const EdgeInsets.only(left: 18),
              padding: const EdgeInsets.fromLTRB(26, 0, 14, 0),
              height: 34,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(17),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF0D3F63), Color(0xFF07243B)],
                ),
                border: Border.all(color: HUi.rim.withValues(alpha: 0.8), width: 2),
                boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6, offset: Offset(0, 3))],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HText(value, size: 17, strokeWidth: 3),
                  if (progress != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: SizedBox(
                        width: 64,
                        height: 4,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: progress,
                            backgroundColor: const Color(0x44FFFFFF),
                            valueColor: const AlwaysStoppedAnimation(HUi.gold),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(width: 40, height: 40, child: icon),
          ],
        ),
      ),
    );
  }
}

/// Panel with a raised ribbon header plate (e.g. "VICTORY!").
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
    final (top, bottom, lip) = switch (tone) {
      ChunkyTone.gold => (HUi.gold, HUi.goldDeep, HUi.goldLip),
      ChunkyTone.teal => (HUi.teal, HUi.tealDeep, HUi.tealLip),
      ChunkyTone.coral => (HUi.coral, HUi.coralDeep, HUi.coralLip),
      ChunkyTone.steel => (HUi.steel, HUi.steelDeep, HUi.steelLip),
    };
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          margin: EdgeInsets.only(top: titleSize * 0.9),
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xF2105A87), Color(0xF20A3557), Color(0xF2072640)],
            ),
            border: Border.all(color: HUi.rim, width: 3),
            boxShadow: const [
              BoxShadow(color: Color(0xAA000000), blurRadius: 22, offset: Offset(0, 10)),
              BoxShadow(color: Color(0x336FE3FF), blurRadius: 24),
            ],
          ),
          child: child,
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: Center(
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: titleSize * 0.9, vertical: titleSize * 0.28),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color.lerp(top, Colors.white, 0.2)!, top, bottom],
                ),
                border: Border.all(color: Color.lerp(top, Colors.white, 0.6)!, width: 2.5),
                boxShadow: [
                  BoxShadow(color: lip, offset: const Offset(0, 5)),
                  const BoxShadow(color: Color(0x88000000), blurRadius: 10, offset: Offset(0, 8)),
                ],
              ),
              child: HText(title, size: titleSize, stroke: lip),
            ),
          ),
        ),
      ],
    );
  }
}

/// Simple framed stat bar (pilot handling, armor, etc.).
class StatBar extends StatelessWidget {
  const StatBar({super.key, required this.label, required this.value, this.color = HUi.gold});
  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 86, child: Text(label, style: HUi.body(13, color: HUi.mist, weight: FontWeight.w800))),
        Expanded(
          child: Container(
            height: 14,
            decoration: BoxDecoration(
              color: const Color(0xFF041A2C),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: const Color(0x556FE3FF)),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: value.clamp(0.05, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.white, 0.35)!]),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Deep-ocean screen background (painted backdrop + gradient wash).
class OceanBackdrop extends StatelessWidget {
  const OceanBackdrop({super.key, required this.child, this.image = 'assets/images/bg_trench_backdrop.png'});
  final Widget child;
  final String image;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(image, fit: BoxFit.cover, cacheWidth: 900),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xCC03121F), Color(0x6603121F), Color(0xE603121F)],
              stops: [0.0, 0.45, 1.0],
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Place medal (1st gold, 2nd silver, 3rd bronze, 4th steel).
class PlaceMedal extends StatelessWidget {
  const PlaceMedal(this.place, {super.key, this.size = 44});
  final int place;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (a, b) = switch (place) {
      1 => (const Color(0xFFFFE27A), const Color(0xFFE0A100)),
      2 => (const Color(0xFFEFF4FA), const Color(0xFF8FA3B8)),
      3 => (const Color(0xFFF5B98A), const Color(0xFFB0602A)),
      _ => (const Color(0xFF7D9BB8), const Color(0xFF3A5772)),
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(center: const Alignment(-0.3, -0.4), colors: [a, b]),
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 6, offset: Offset(0, 3))],
      ),
      child: Center(child: HText('$place', size: size * 0.5, stroke: const Color(0xFF3A2A06))),
    );
  }
}
