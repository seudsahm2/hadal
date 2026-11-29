import 'package:hadal/app/theme/cockpit_glass_panel.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/app/theme/hadal_typography.dart';
import 'package:hadal/features/monetization/ads/ad_service.dart';
import 'package:material_ui/material_ui.dart';

/// Diegetic `"TRANSMISSION RELAY SYNC"` interstitial wrapper (`Phase 15`).
class TransmissionRelayModal extends StatelessWidget {
  const TransmissionRelayModal({super.key, required this.onProceed});

  final VoidCallback onProceed;

  static Future<void> showIfEligible(
    BuildContext context, {
    required bool hasNoAdsLicense,
    required bool isCampaignStage,
    required VoidCallback onComplete,
  }) async {
    final trigger = HadalAdService.instance.shouldTriggerInterstitial(
      hasNoAdsLicense: hasNoAdsLicense,
      isCampaignStage: isCampaignStage,
    );
    if (!trigger) {
      onComplete();
      return;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TransmissionRelayModal(
        onProceed: () async {
          Navigator.of(context).pop();
          await HadalAdService.instance.showInterstitialAd();
          onComplete();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: HadalColors.abyssalVoidTop,
      child: CockpitGlassPanel(
        isActive: true,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.settings_input_antenna_rounded,
              color: HadalColors.sonarGold,
              size: 32,
            ),
            const SizedBox(height: 10),
            Text(
              'TRANSMISSION RELAY SYNC',
              textAlign: TextAlign.center,
              style: HadalTypography.subtitleProtocol,
            ),
            const SizedBox(height: 8),
            Text(
              'Uplinking trench telemetry via surface relay buoy...',
              textAlign: TextAlign.center,
              style: HadalTypography.bodyLore,
            ),
            const SizedBox(height: 16),
            CockpitGlassPanel(
              isActive: true,
              onTap: onProceed,
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'ESTABLISH UPLINK',
                textAlign: TextAlign.center,
                style: HadalTypography.telemetryValue.copyWith(
                  fontSize: 12,
                  color: HadalColors.sonarSpecular,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
