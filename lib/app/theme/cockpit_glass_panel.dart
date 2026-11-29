import 'package:material_ui/material_ui.dart';
import 'package:hadal/app/theme/hadal_colors.dart';

/// Diegetic bathysphere instrument panel.
///
/// Implements `VISUAL_DESIGN_BIBLE.md` Section 2:
/// `#0B131C` at 85% opacity with a `1px` `#263849` metallic bezel border
/// (or `#F5B041` Sonar Gold border when active/interactive).
class CockpitGlassPanel extends StatelessWidget {
  const CockpitGlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.isActive = false,
    this.onTap,
    this.borderRadius = 4.0,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool isActive;
  final VoidCallback? onTap;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final borderColor = isActive
        ? HadalColors.sonarGold
        : HadalColors.cockpitBezel;

    final panel = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: HadalColors.cockpitGlass,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: borderColor,
          width: isActive ? 1.5 : 1.0,
        ),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: HadalColors.sonarGold.withValues(alpha: 0.14),
                  blurRadius: 16,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: child,
    );

    if (onTap == null) {
      return panel;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(borderRadius),
        splashColor: HadalColors.sonarGold.withValues(alpha: 0.18),
        highlightColor: HadalColors.sonarGold.withValues(alpha: 0.08),
        child: panel,
      ),
    );
  }
}
