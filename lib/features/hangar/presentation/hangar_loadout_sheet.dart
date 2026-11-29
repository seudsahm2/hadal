import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/app/theme/cockpit_glass_panel.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/app/theme/hadal_typography.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';
import 'package:hadal/features/game/domain/sabotage_module.dart';
import 'package:hadal/features/hangar/domain/hull_cosmetic.dart';
import 'package:hadal/features/multiplayer/data/hadal_auth_service.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/profile/presentation/player_profile_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Hangar Pod, Cosmetic & 3-Slot Sabotage Deck Builder (`Phase 12`).
class HangarLoadoutSheet extends ConsumerStatefulWidget {
  const HangarLoadoutSheet({super.key});

  @override
  ConsumerState<HangarLoadoutSheet> createState() => _HangarLoadoutSheetState();
}

class _HangarLoadoutSheetState extends ConsumerState<HangarLoadoutSheet> {
  int _activeDeckSlot = 0;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(playerProfileProvider);
    final controller = ref.read(playerProfileProvider.notifier);
    final equippedDeck = profile.equippedDeck;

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
                  'HANGAR BAY // POD & LOADOUT',
                  style: HadalTypography.subtitleProtocol,
                ),
                Text(
                  '${profile.aetherShards} SHARDS',
                  style: HadalTypography.telemetryValue.copyWith(
                    color: HadalColors.aetherOreCore,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('TETHER-CLASS HULLS', style: HadalTypography.telemetryLabel),
            const SizedBox(height: 6),
            for (final hull in PodHullId.values) ...[
              _PodHullCard(
                hull: hull,
                isUnlocked: profile.unlockedPodIds.contains(hull.id),
                isSelected: profile.selectedPodHull == hull,
                aetherShards: profile.aetherShards,
                highestCampaignLevel: profile.highestCampaignLevel,
                onTap: () => controller.selectOrUnlockPod(hull),
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 8),
            Text('HULL COSMETICS', style: HadalTypography.telemetryLabel),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: HullCosmeticSpec.all.map((spec) {
                final unlocked =
                    profile.unlockedCosmeticIds.contains(spec.id.id);
                final selected = profile.selectedCosmetic == spec.id;
                final unlockText = unlocked
                    ? (selected ? 'EQUIPPED' : 'OWNED')
                    : (spec.id == HullCosmeticId.trenchVeteran
                          ? 'LVL 30'
                          : '${spec.shardCost} SHD');
                return SizedBox(
                  width: 168,
                  child: CockpitGlassPanel(
                    isActive: selected,
                    onTap: () => controller.selectOrUnlockCosmetic(spec.id),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: spec.tintColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: spec.rimColor, width: 1.5),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                spec.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: HadalTypography.telemetryLabel.copyWith(
                                  color: selected
                                      ? HadalColors.sonarSpecular
                                      : HadalColors.textPrimary,
                                ),
                              ),
                              Text(
                                unlockText,
                                style: HadalTypography.telemetryLabel.copyWith(
                                  fontSize: 8.5,
                                  color: unlocked
                                      ? HadalColors.aetherOreCore
                                      : HadalColors.sonarGold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Text(
              '3-SLOT SABOTAGE DECK (TAP SLOT THEN MODULE)',
              style: HadalTypography.telemetryLabel,
            ),
            const SizedBox(height: 6),
            Row(
              children: List<Widget>.generate(3, (slot) {
                final spec = SabotageRegistry.of(equippedDeck[slot]);
                final isActive = _activeDeckSlot == slot;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: slot < 2 ? 6 : 0),
                    child: CockpitGlassPanel(
                      isActive: isActive,
                      onTap: () => setState(() => _activeDeckSlot = slot),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 8,
                      ),
                      child: Column(
                        children: [
                          Text(
                            'SLOT ${slot + 1}',
                            style: HadalTypography.telemetryLabel.copyWith(
                              fontSize: 8,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            spec.shortLabel,
                            style: HadalTypography.telemetryValue.copyWith(
                              fontSize: 12,
                              color: isActive
                                  ? HadalColors.sonarGold
                                  : HadalColors.textPrimary,
                            ),
                          ),
                          Text(
                            '${spec.barCost} BAR',
                            style: HadalTypography.telemetryLabel.copyWith(
                              fontSize: 8.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: SabotageModuleId.values.map((id) {
                final spec = SabotageRegistry.of(id);
                final isEquipped = equippedDeck.contains(id);
                return CockpitGlassPanel(
                  isActive: isEquipped,
                  onTap: () => controller.setDeckSlot(_activeDeckSlot, id),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  child: Text(
                    '${spec.name} (${spec.barCost}B)',
                    style: HadalTypography.telemetryLabel.copyWith(
                      color: isEquipped
                          ? HadalColors.sonarSpecular
                          : HadalColors.textSecondary,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Text(
              'CLOUD PILOT IDENTITY',
              style: HadalTypography.telemetryLabel,
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: CockpitGlassPanel(
                    onTap: () => SupabaseHadalAuthService.instance
                        .linkExternalAccount(OAuthProvider.google),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Text(
                      HadalSupabaseClient.instance.isOnlineReady
                          ? 'LINK GOOGLE'
                          : 'LINK GOOGLE (OFFLINE)',
                      textAlign: TextAlign.center,
                      style: HadalTypography.telemetryLabel.copyWith(
                        color: HadalColors.sonarGold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: CockpitGlassPanel(
                    onTap: () => SupabaseHadalAuthService.instance
                        .linkExternalAccount(OAuthProvider.apple),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Text(
                      HadalSupabaseClient.instance.isOnlineReady
                          ? 'LINK APPLE'
                          : 'LINK APPLE (OFFLINE)',
                      textAlign: TextAlign.center,
                      style: HadalTypography.telemetryLabel.copyWith(
                        color: HadalColors.sonarGold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PodHullCard extends StatelessWidget {
  const _PodHullCard({
    required this.hull,
    required this.isUnlocked,
    required this.isSelected,
    required this.aetherShards,
    required this.highestCampaignLevel,
    required this.onTap,
  });

  final PodHullId hull;
  final bool isUnlocked;
  final bool isSelected;
  final int aetherShards;
  final int highestCampaignLevel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final stats = PodHullStats.fromId(hull);
    final reqLevel = PodUnlockRules.requiredCampaignLevel(hull);
    final cost = PodUnlockRules.shardCost(hull);
    final badge = isUnlocked
        ? (isSelected ? 'EQUIPPED' : 'SELECT')
        : 'LVL $reqLevel OR $cost SHD';

    return CockpitGlassPanel(
      isActive: isSelected,
      onTap: onTap,
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.asset(
              'assets/images/${hull.id}.png',
              width: 38,
              height: 48,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Icon(
                Icons.directions_boat_rounded,
                color: HadalColors.sonarGold,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      hull.displayName.toUpperCase(),
                      style: HadalTypography.telemetryValue.copyWith(
                        fontSize: 12,
                        color: isSelected
                            ? HadalColors.sonarGold
                            : HadalColors.textPrimary,
                      ),
                    ),
                    Text(
                      badge,
                      style: HadalTypography.telemetryLabel.copyWith(
                        fontSize: 9,
                        color: isUnlocked
                            ? HadalColors.aetherOreCore
                            : HadalColors.sonarGold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                _StatBar(
                  label: 'THRUST',
                  fraction: (stats.lateralThrustMultiplier / 1.25).clamp(0.2, 1.0),
                ),
                const SizedBox(height: 2),
                _StatBar(
                  label: 'ARMOR',
                  fraction: ((2.0 - stats.damageTakenMultiplier) / 1.3)
                      .clamp(0.2, 1.0),
                ),
                const SizedBox(height: 2),
                _StatBar(
                  label: 'SONAR/LIGHT',
                  fraction: (stats.spotlightConeDegrees / 52.0).clamp(0.2, 1.0),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatBar extends StatelessWidget {
  const _StatBar({required this.label, required this.fraction});

  final String label;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 68,
          child: Text(
            label,
            style: HadalTypography.telemetryLabel.copyWith(fontSize: 8),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 4,
              backgroundColor: HadalColors.foregroundBasalt,
              valueColor: const AlwaysStoppedAnimation<Color>(
                HadalColors.sonarGold,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
