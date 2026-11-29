import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/app/theme/cockpit_glass_panel.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/app/theme/hadal_typography.dart';
import 'package:hadal/features/game/presentation/controllers/match_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Top 44% Rival / WARDEN-AI viewport overlay (`VISUAL_DESIGN_BIBLE.md` §2 & §3).
///
/// Applies the subtle `#38BDF8` 8% cyan-slate tint + `2px` horizontal scanlines
/// over the top 44% so the player never confuses the rival pod with their own,
/// plus the top-right compact telemetry readout (Rival HULL PSI % + DEPTH).
class OpponentHudOverlay extends ConsumerWidget {
  const OpponentHudOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rivalHullPsi = ref.watch(
      matchControllerProvider.select((s) => s.rivalHullPsi),
    );
    final rivalDepth = ref.watch(
      matchControllerProvider.select((s) => s.rivalDepthMeters),
    );
    final rivalLabel = ref.watch(
      matchControllerProvider.select((s) => s.rivalLabel),
    );
    final rivalSonarActive = ref.watch(
      matchControllerProvider.select((s) => s.rivalSonarRevealActive),
    );
    final rivalCapBars = ref.watch(
      matchControllerProvider.select((s) => s.rivalCapacitorBars),
    );
    final rivalLane = ref.watch(
      matchControllerProvider.select((s) => s.rivalLaneLabel),
    );
    final isInterference = ref.watch(
      matchControllerProvider.select((s) => s.isRivalSignalInterference),
    );

    return FractionallySizedBox(
      alignment: Alignment.topCenter,
      heightFactor: 0.44,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 8% cyan-slate tint + 2px scanlines (non-interactive)
          IgnorePointer(
            child: CustomPaint(
              painter: _RivalScanlinePainter(),
            ),
          ),

          if (isInterference)
            Center(
              child: CockpitGlassPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Text(
                  'SIGNAL INTERFERENCE...',
                  style: HadalTypography.telemetryValue.copyWith(
                    fontSize: 12,
                    color: HadalColors.thermalBreachCore,
                  ),
                ),
              ),
            ),

          // Top-Right Compact Rival Telemetry Readout
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.only(top: 10, right: 14),
              child: Align(
                alignment: Alignment.topRight,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    CockpitGlassPanel(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            rivalLabel,
                            style: HadalTypography.telemetryLabel.copyWith(
                              fontSize: 9,
                              color: HadalColors.rivalTelemetryCyan,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'PSI ',
                                style: HadalTypography.telemetryLabel.copyWith(
                                  fontSize: 9,
                                ),
                              ),
                              SizedBox(
                                width: 54,
                                height: 6,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: LinearProgressIndicator(
                                    value: (rivalHullPsi / 100.0).clamp(0.0, 1.0),
                                    backgroundColor: HadalColors.foregroundBasalt,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      rivalHullPsi <= 25
                                          ? HadalColors.thermalBreachCore
                                          : HadalColors.rivalTelemetryCyan,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '$rivalHullPsi%',
                                style: HadalTypography.telemetryValue.copyWith(
                                  fontSize: 11,
                                  color: HadalColors.rivalTelemetryCyan,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '-${rivalDepth}M',
                            style: HadalTypography.telemetryLabel.copyWith(
                              fontSize: 10,
                              color: HadalColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (rivalSonarActive) ...[
                      const SizedBox(height: 6),
                      CockpitGlassPanel(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          'SONAR TRACE: $rivalLane // $rivalCapBars BAR',
                          style: HadalTypography.telemetryLabel.copyWith(
                            fontSize: 9,
                            color: HadalColors.sonarGold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RivalScanlinePainter extends CustomPainter {
  final Paint _tintPaint = Paint()
    ..color = HadalColors.rivalTelemetryCyan.withValues(alpha: 0.08);
  final Paint _scanlinePaint = Paint()
    ..color = const Color(0xFF000000).withValues(alpha: 0.15)
    ..strokeWidth = 1.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _tintPaint);
    for (var y = 0.0; y < size.height; y += 3.0) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), _scanlinePaint);
    }
  }

  @override
  bool shouldRepaint(_RivalScanlinePainter oldDelegate) => false;
}
