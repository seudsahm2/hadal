import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hadal/features/descent/render/descent_palette.dart';
import 'package:hadal/features/descent/render/powerup_fx.dart';
import 'package:hadal/features/descent/render/ship_model.dart';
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

/// Power-up icon: the power-up's own device model (the pod's contents),
/// rendered live by the game's 3D renderer. The role glyph stands in until
/// the model is loaded (first frame, or if the asset fails).
class ItemIcon extends StatefulWidget {
  const ItemIcon(this.item, {super.key, this.size = 40, this.spin = false});
  final PowerUp item;
  final double size;

  /// Slow turntable spin (HUD); static 3/4 view otherwise (menus, tests).
  final bool spin;

  /// The model's signature glow colour.
  static Color colorOf(PowerUp p) => PowerUpFx.glow(p);

  static IconData glyphOf(PowerUp p) => switch (p) {
    PowerUp.apexTrident => Icons.navigation_rounded,
    PowerUp.stingerSwarm => Icons.scatter_plot_rounded,
    PowerUp.helixNova => Icons.flare_rounded,
    PowerUp.forceAegis => Icons.shield_rounded,
    PowerUp.anchorVortex => Icons.anchor_rounded,
    PowerUp.slipwarpSurge => Icons.fast_forward_rounded,
    PowerUp.sonarDisruptor => Icons.graphic_eq_rounded,
    PowerUp.pulsenetHook => Icons.phishing_rounded,
  };

  @override
  State<ItemIcon> createState() => _ItemIconState();
}

class _ItemIconState extends State<ItemIcon> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _time = ValueNotifier(0);
  ShipModel? _model;

  String get _asset => PowerUpFx.asset(widget.item, PowerUpPart.core);

  void _load() {
    final asset = _asset;
    _model = ShipModel.cached(asset);
    if (_model != null) return;
    ShipModel.loadAsset(asset).then((m) {
      if (mounted && _asset == asset) setState(() => _model = m);
    }, onError: (Object _) {});
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => _time.value = d.inMicroseconds / 1e6);
    _load();
    if (widget.spin) _ticker.start();
  }

  @override
  void didUpdateWidget(ItemIcon old) {
    super.didUpdateWidget(old);
    if (old.item != widget.item) _load();
    if (widget.spin && !_ticker.isActive) _ticker.start();
    if (!widget.spin && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ItemIcon.colorOf(widget.item);
    final m = _model;
    if (m == null) {
      return Icon(
        ItemIcon.glyphOf(widget.item),
        size: widget.size * 0.82,
        color: c,
        shadows: [Shadow(color: c.withValues(alpha: 0.7), blurRadius: widget.size * 0.25)],
      );
    }
    return SizedBox.square(
      dimension: widget.size,
      child: RepaintBoundary(
        child: CustomPaint(painter: _CapsulePainter(m, _time, c)),
      ),
    );
  }
}

class _CapsulePainter extends CustomPainter {
  _CapsulePainter(this.model, this.time, this.glow) : super(repaint: time);
  final ShipModel model;
  final ValueNotifier<double> time;
  final Color glow;

  static final ModelCam _cam = ModelCam();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final s = size.shortestSide;
    final t = time.value;
    canvas.drawCircle(
      size.center(Offset.zero),
      s * 0.42,
      Paint()
        ..color = glow.withValues(alpha: 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.16),
    );
    // The device's bounding sphere fills ~92 % of the box.
    const dist = 130.0, camH = 22.0, radius = 40.0;
    final focal = s * 0.46 * dist / radius;
    _cam
      ..x = 0
      ..y = -dist
      ..h = camH
      ..focal = focal
      ..cx = size.width / 2
      ..horizon = size.height / 2 - camH * focal / dist
      ..near = 1;
    PowerUpFx.draw(canvas, _cam, model, x: 0, y: 0, h: 0, radius: radius, yaw: 2.5 + t * 0.9, pitch: 0.25, glowAlpha: 1.2, flash: 0.1);
  }

  @override
  bool shouldRepaint(_CapsulePainter old) => old.model != model || old.glow != glow;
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
