import 'package:hadal/core/ui/tap_gate.dart';

import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hadal/features/descent/render/descent_palette.dart';
import 'package:hadal/features/descent/render/powerup_fx.dart';
import 'package:hadal/features/descent/render/combat_marks.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:material_ui/material_ui.dart';

abstract final class DescentType {
  static TextStyle display(
    double size, {
    Color color = DescentColors.text,
    double spacing = 4,
  }) => GoogleFonts.exo2(
    fontSize: size,
    fontWeight: FontWeight.w700,
    letterSpacing: spacing,
    color: color,
    height: 1.0,
  );

  static TextStyle label(
    double size, {
    Color color = DescentColors.textDim,
    double spacing = 2.2,
  }) => GoogleFonts.exo2(
    fontSize: size,
    fontWeight: FontWeight.w700,
    letterSpacing: spacing,
    color: color,
  );

  static TextStyle mono(
    double size, {
    Color color = DescentColors.text,
    FontWeight weight = FontWeight.w600,
  }) => GoogleFonts.jetBrainsMono(
    fontSize: size,
    fontWeight: weight,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static TextStyle body(double size, {Color color = DescentColors.text}) =>
      GoogleFonts.inter(fontSize: size, color: color, height: 1.45);
}

/// Dark glass panel (no BackdropFilter — blur over a live game costs battery).
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor = const Color(0x3367E8F9),
    this.radius = 18,
    this.color = const Color(0xCC061019),
  });

  final Widget child;
  final EdgeInsets padding;
  final Color borderColor;
  final double radius;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Primary call-to-action with a press-scale animation and haptic tick.
class DescentButton extends StatefulWidget {
  const DescentButton({
    super.key,
    required this.label,
    required this.onTap,
    this.sublabel,
    this.primary = false,
    this.icon,
    this.enabled = true,
    this.height = 64,
  });

  final String label;
  final String? sublabel;
  final VoidCallback onTap;
  final bool primary;
  final IconData? icon;
  final bool enabled;
  final double height;

  @override
  State<DescentButton> createState() => _DescentButtonState();
}

class _DescentButtonState extends State<DescentButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final primary = widget.primary;
    final fg = primary ? const Color(0xFF1A1003) : DescentColors.text;
    return Opacity(
      opacity: widget.enabled ? 1 : 0.45,
      child: GestureDetector(
        onTapDown: widget.enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: widget.enabled
            ? (_) {
                setState(() => _down = false);
                if (!TapGate.accept()) return;
                HapticFeedback.selectionClick();
                widget.onTap();
              }
            : null,
        child: AnimatedScale(
          scale: _down ? 0.96 : 1,
          duration: const Duration(milliseconds: 90),
          child: Container(
            height: widget.height,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: primary
                  ? const LinearGradient(
                      colors: [Color(0xFFFFE08A), Color(0xFFF5A623)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              color: primary ? null : const Color(0xB3081620),
              border: Border.all(
                color: primary
                    ? const Color(0xFFFFF1C9)
                    : const Color(0x4467E8F9),
              ),
              boxShadow: primary
                  ? const [BoxShadow(color: Color(0x66F5A623), blurRadius: 24)]
                  : null,
            ),
            child: Row(
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, color: fg, size: 22),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.label,
                        style: DescentType.display(
                          primary ? 22 : 18,
                          color: fg,
                          spacing: 3,
                        ),
                      ),
                      if (widget.sublabel != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          widget.sublabel!,
                          style: DescentType.label(
                            11,
                            color: primary
                                ? const Color(0xAA1A1003)
                                : DescentColors.textDim,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: fg.withValues(alpha: 0.7),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The same silhouette stays face-on on the course, in the slot and in the guide.
class ItemIcon extends StatelessWidget {
  const ItemIcon(this.item, {super.key, this.size = 40, this.animate = false});
  final PowerUp item;
  final double size;
  final bool animate;

  static String actionLabel(PowerUp item) => switch (item) {
    PowerUp.apexTrident || PowerUp.stingerSwarm => 'FIRE',
    PowerUp.helixNova => 'BLAST',
    PowerUp.forceAegis => 'GUARD',
    PowerUp.anchorVortex => 'DROP',
    PowerUp.slipwarpSurge => 'SURGE',
    PowerUp.sonarDisruptor => 'JAM',
    PowerUp.pulsenetHook => 'HOOK',
  };

  static Color colorOf(PowerUp p) => PowerUpFx.glow(p);

  @override
  Widget build(BuildContext context) {
    final icon = RawImage(
      image: CombatMarks.image(item),
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
    );
    if (!animate) return icon;
    return TweenAnimationBuilder<double>(
      key: ValueKey(item),
      tween: Tween(begin: 0.68, end: 1.0),
      curve: Curves.easeOutBack,
      duration: const Duration(milliseconds: 320),
      builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
      child: icon,
    );
  }
}

class LumenChip extends StatelessWidget {
  const LumenChip(this.amount, {super.key});
  final int amount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 12, 4),
      decoration: BoxDecoration(
        color: const Color(0xAA061019),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x5534F5B0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/images/aether_ore.png',
            width: 22,
            height: 22,
            cacheWidth: 64,
          ),
          const SizedBox(width: 6),
          Text(
            '$amount',
            style: DescentType.mono(14, color: DescentColors.lumen),
          ),
        ],
      ),
    );
  }
}

String formatRaceTime(double seconds) {
  final m = seconds ~/ 60;
  final s = seconds - m * 60;
  return m > 0
      ? '$m:${s.toStringAsFixed(2).padLeft(5, '0')}'
      : s.toStringAsFixed(2);
}

String ordinal(int n) => switch (n) {
  1 => '1ST',
  2 => '2ND',
  3 => '3RD',
  _ => '${n}TH',
};
