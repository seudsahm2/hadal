import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/app/theme/cockpit_glass_panel.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/app/theme/hadal_typography.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/monetization/ads/ad_service.dart';
import 'package:hadal/features/monetization/iap/revenuecat_service.dart';
import 'package:hadal/features/profile/presentation/player_profile_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Diegetic Supply Bay Store & Rewarded Salvage Crate (`Phase 15`).
class StoreScreen extends ConsumerStatefulWidget {
  const StoreScreen({super.key});

  @override
  ConsumerState<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends ConsumerState<StoreScreen> {
  String _statusMsg = '';

  Future<void> _buyProduct(HadalStoreProduct product) async {
    final ok = await RevenueCatService.instance.purchase(product.id);
    if (!mounted) return;
    if (ok) {
      await ref
          .read(playerProfileProvider.notifier)
          .applyPurchasedProduct(product.id);
      setState(() => _statusMsg = 'ACQUIRED: ${product.title}');
    } else {
      setState(() => _statusMsg = 'PURCHASE CANCELLED OR UNAVAILABLE');
    }
  }

  Future<void> _restorePurchases() async {
    final restored = await RevenueCatService.instance.restore();
    if (!mounted) return;
    final ctrl = ref.read(playerProfileProvider.notifier);
    for (final id in restored) {
      await ctrl.applyPurchasedProduct(id);
    }
    setState(
      () => _statusMsg = restored.isEmpty
          ? 'NO PREVIOUS ENTITLEMENTS FOUND'
          : 'RESTORED ${restored.length} ENTITLEMENT(S)',
    );
  }

  Future<void> _decryptSalvageCrate() async {
    final earned = await HadalAdService.instance.showRewardedAd(
      RewardedPlacement.decryptBlackboxFast,
    );
    if (!mounted) return;
    if (earned) {
      await ref.read(playerProfileProvider.notifier).grantBonusShards(75);
      setState(() => _statusMsg = 'CRATE DECRYPTED: +75 AETHER-SHARDS');
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(playerProfileProvider);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'SUPPLY BAY // REQUISITIONS',
                  style: HadalTypography.subtitleProtocol,
                ),
                Text(
                  '${profile.aetherShards} SHD',
                  style: HadalTypography.telemetryValue.copyWith(
                    fontSize: 12,
                    color: HadalColors.aetherOreCore,
                  ),
                ),
              ],
            ),
            if (_statusMsg.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                _statusMsg,
                style: HadalTypography.telemetryLabel.copyWith(
                  color: HadalColors.sonarGold,
                ),
              ),
            ],
            const SizedBox(height: 12),
            CockpitGlassPanel(
              isActive: true,
              onTap: _decryptSalvageCrate,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(
                    Icons.play_circle_outline_rounded,
                    color: HadalColors.aetherOreCore,
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DECRYPT BLACKBOX FAST (AD)',
                          style: HadalTypography.telemetryValue.copyWith(
                            fontSize: 11.5,
                            color: HadalColors.aetherOreCore,
                          ),
                        ),
                        Text(
                          'Watch transmission to claim +75 Aether-Shards',
                          style: HadalTypography.telemetryLabel.copyWith(
                            fontSize: 9,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            for (final product in HadalStoreProduct.catalog) ...[
              _buildProductCard(product, profile),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 6),
            CockpitGlassPanel(
              onTap: _restorePurchases,
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                'RESTORE PURCHASES',
                textAlign: TextAlign.center,
                style: HadalTypography.telemetryLabel,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductCard(HadalStoreProduct product, dynamic profile) {
    final owned =
        (product.id == GameConstants.iapNoAdsLicense &&
            profile.hasNoAdsLicense == true) ||
        (product.id == GameConstants.iapTacticalPack &&
            profile.hasTacticalPack == true) ||
        (product.id == GameConstants.iapSeasonPass &&
            profile.hasSeasonPass == true);

    return CockpitGlassPanel(
      isActive: !owned,
      onTap: owned ? null : () => _buyProduct(product),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.title,
                  style: HadalTypography.telemetryValue.copyWith(
                    fontSize: 12,
                    color: owned
                        ? HadalColors.aetherOreCore
                        : HadalColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  product.subtitle,
                  style: HadalTypography.telemetryLabel.copyWith(
                    fontSize: 9,
                    color: HadalColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            owned ? 'OWNED' : product.priceLabel,
            style: HadalTypography.telemetryValue.copyWith(
              fontSize: 12,
              color: owned ? HadalColors.aetherOreCore : HadalColors.sonarGold,
            ),
          ),
        ],
      ),
    );
  }
}
