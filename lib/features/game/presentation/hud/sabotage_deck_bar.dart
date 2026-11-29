import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/app/theme/hadal_typography.dart';
import 'package:hadal/features/game/domain/sabotage_module.dart';
import 'package:material_ui/material_ui.dart';

/// Diegetic 3-Slot Sabotage Deck HUD (`SabotageDeckHud`).
///
/// Positioned at the bottom-center console with `#0D1520` riveted cockpit
/// glass frames, glowing `#F5B041` Reactor pip costs, and each module's
/// standalone PNG icon rendered with `BlendMode.screen` so pure `#000000`
/// backgrounds vanish seamlessly. Supports upward swipe or tap-to-launch.
class SabotageDeckHud extends StatelessWidget {
  const SabotageDeckHud({
    super.key,
    required this.equippedDeck,
    required this.reactorUnits,
    required this.onLaunchSlot,
  });

  final List<SabotageModuleId> equippedDeck;
  final double reactorUnits;
  final ValueChanged<int> onLaunchSlot;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List<Widget>.generate(equippedDeck.length, (index) {
        final spec = SabotageRegistry.of(equippedDeck[index]);
        final isReady = reactorUnits >= spec.reactorCost;
        return Padding(
          padding: EdgeInsets.only(right: index < equippedDeck.length - 1 ? 4 : 0),
          child: _SabotageBlueprintChip(
            spec: spec,
            isReady: isReady,
            onLaunch: () => onLaunchSlot(index),
          ),
        );
      }),
    );
  }
}

class _SabotageBlueprintChip extends StatefulWidget {
  const _SabotageBlueprintChip({
    required this.spec,
    required this.isReady,
    required this.onLaunch,
  });

  final SabotageModuleSpec spec;
  final bool isReady;
  final VoidCallback onLaunch;

  @override
  State<_SabotageBlueprintChip> createState() => _SabotageBlueprintChipState();
}

class _SabotageBlueprintChipState extends State<_SabotageBlueprintChip> {
  double _dragAccumulatedY = 0.0;

  @override
  Widget build(BuildContext context) {
    final borderColor = widget.isReady
        ? HadalColors.sonarGold
        : HadalColors.cockpitBezel;

    return GestureDetector(
      onTap: widget.isReady ? widget.onLaunch : null,
      onVerticalDragStart: (_) => _dragAccumulatedY = 0.0,
      onVerticalDragUpdate: (details) {
        _dragAccumulatedY += details.delta.dy;
      },
      onVerticalDragEnd: (_) {
        if (widget.isReady && _dragAccumulatedY < -18.0) {
          widget.onLaunch();
        }
      },
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 140),
        opacity: widget.isReady ? 1.0 : 0.45,
        child: Container(
          width: 44,
          height: 62,
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xD90D1520),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: borderColor,
              width: widget.isReady ? 1.5 : 1.0,
            ),
            boxShadow: widget.isReady
                ? [
                    BoxShadow(
                      color: HadalColors.sonarGold.withValues(alpha: 0.20),
                      blurRadius: 10,
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Reactor pip cost row
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List<Widget>.generate(
                  widget.spec.barCost,
                  (_) => Container(
                    width: 6,
                    height: 3,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(
                      color: widget.isReady
                          ? HadalColors.sonarGold
                          : HadalColors.textMuted,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
              ),
              // Full-detail sabotage card artwork (JPG)
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  width: 34,
                  height: 24,
                  child: Image.asset(
                    widget.spec.assetPath,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Icon(
                      Icons.bolt_rounded,
                      size: 20,
                      color: widget.isReady
                          ? HadalColors.sonarGold
                          : HadalColors.textMuted,
                    ),
                  ),
                ),
              ),
              Text(
                widget.spec.shortLabel,
                style: HadalTypography.telemetryLabel.copyWith(
                  fontSize: 8,
                  color: widget.isReady
                      ? HadalColors.sonarSpecular
                      : HadalColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
