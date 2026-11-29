import 'package:flame/game.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/app/router.dart';
import 'package:hadal/app/theme/cockpit_glass_panel.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/app/theme/hadal_typography.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/features/campaign/presentation/blackbox_archive_sheet.dart';
import 'package:hadal/features/hangar/flame/hangar_backdrop_game.dart';
import 'package:hadal/features/hangar/presentation/hangar_loadout_sheet.dart';
import 'package:hadal/features/monetization/presentation/store_screen.dart';
import 'package:hadal/features/multiplayer/presentation/ranked_queue_modal.dart';
import 'package:hadal/features/profile/domain/player_profile.dart';
import 'package:hadal/features/profile/presentation/player_profile_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Main Menu ("The Bathysphere Hangar") for HADAL: The Trench Protocol.
class HangarDeckScreen extends ConsumerStatefulWidget {
  const HangarDeckScreen({super.key});

  @override
  ConsumerState<HangarDeckScreen> createState() => _HangarDeckScreenState();
}

class _HangarDeckScreenState extends ConsumerState<HangarDeckScreen> {
  late final HangarBackdropGame _backdropGame;

  @override
  void initState() {
    super.initState();
    _backdropGame = HangarBackdropGame();
    HadalAudioEngine.instance.ensureBgmLooping();
  }

  void _openHangarSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HadalColors.abyssalVoidTop,
      builder: (_) => const HangarLoadoutSheet(),
    );
  }

  void _openBlackboxSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HadalColors.abyssalVoidTop,
      builder: (_) => BlackboxArchiveSheet(
        onDeployCampaignLevel: (spec) {
          Navigator.of(context).pushNamed(
            AppRoutes.trenchDeployment,
            arguments: TrenchDeploymentArgs(campaignLevel: spec.level),
          );
        },
      ),
    );
  }

  void _openRankedQueue() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HadalColors.abyssalVoidTop,
      builder: (_) => RankedQueueModal(
        onMatched: (assignment) {
          Navigator.of(context).pushNamed(
            AppRoutes.trenchDeployment,
            arguments: TrenchDeploymentArgs(rankedAssignment: assignment),
          );
        },
      ),
    );
  }

  void _openStoreSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HadalColors.abyssalVoidTop,
      builder: (_) => const StoreScreen(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(playerProfileProvider);
    _backdropGame.setPodAndCosmetic(
      profile.selectedPodHull,
      profile.selectedCosmetic,
    );

    return Scaffold(
      backgroundColor: HadalColors.abyssalVoidBottom,
      body: Stack(
        fit: StackFit.expand,
        children: [
          GameWidget(game: _backdropGame),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildTelemetryHeader(profile),
                  const Spacer(flex: 3),
                  _buildTitleCluster(),
                  const SizedBox(height: 20),
                  CockpitGlassPanel(
                    isActive: true,
                    onTap: () {
                      Navigator.of(context).pushNamed(
                        AppRoutes.trenchDeployment,
                        arguments: TrenchDeploymentArgs(
                          campaignLevel: profile.highestCampaignLevel,
                        ),
                      );
                    },
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.south_rounded,
                          color: HadalColors.sonarGold,
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'DEPLOY BATHYSPHERE // L${profile.highestCampaignLevel.toString().padLeft(2, '0')}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2.0,
                            color: HadalColors.sonarSpecular,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildBayGrid(profile),
                  const SizedBox(height: 8),
                  CockpitGlassPanel(
                    onTap: _openStoreSheet,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.shopping_bag_outlined,
                          size: 15,
                          color: HadalColors.sonarGold,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'SUPPLY BAY // STORE & SALVAGE CRATE',
                          style: HadalTypography.telemetryLabel.copyWith(
                            color: HadalColors.sonarGold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'AEGIS THALASSA  //  VESPERA SALVAGE  //  11,000M',
                    textAlign: TextAlign.center,
                    style: HadalTypography.telemetryLabel,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetryHeader(PlayerProfile profile) {
    return CockpitGlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.asset(
                  'assets/images/photo_1_2026-11-28_23-22-05.jpg',
                  width: 34,
                  height: 34,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LVL ${profile.playerLevel} // ${profile.eloRating} ELO',
                    style: HadalTypography.telemetryLabel,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    profile.selectedPodHull.displayName.toUpperCase(),
                    style: HadalTypography.telemetryValue,
                  ),
                ],
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('SHARDS', style: HadalTypography.telemetryLabel),
                  const SizedBox(height: 2),
                  Text(
                    '${profile.aetherShards}',
                    style: HadalTypography.telemetryValue.copyWith(
                      fontSize: 13,
                      color: HadalColors.aetherOreCore,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 4),
              ValueListenableBuilder<bool>(
                valueListenable: HadalAudioEngine.instance.isMutedNotifier,
                builder: (context, isMuted, _) => IconButton(
                  tooltip: isMuted ? 'Unmute Audio' : 'Mute Audio',
                  onPressed: () async {
                    await HadalAudioEngine.instance.toggleMute();
                    await ref
                        .read(playerProfileProvider.notifier)
                        .setAudioMuted(HadalAudioEngine.instance.isMuted);
                  },
                  icon: Icon(
                    isMuted
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    color: isMuted
                        ? HadalColors.textMuted
                        : HadalColors.sonarGold,
                    size: 20,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTitleCluster() {
    return Column(
      children: [
        Text(
          'HADAL',
          textAlign: TextAlign.center,
          style: HadalTypography.titleDisplay,
        ),
        const SizedBox(height: 6),
        Text(
          'THE TRENCH PROTOCOL',
          textAlign: TextAlign.center,
          style: HadalTypography.subtitleProtocol,
        ),
        const SizedBox(height: 10),
        Text(
          'Mariana Trench // 11,000m. Calibrate sonar, breach the fault '
          'line, and claim the extraction beacon.',
          textAlign: TextAlign.center,
          style: HadalTypography.bodyLore,
        ),
      ],
    );
  }

  Widget _buildBayGrid(PlayerProfile profile) {
    return Row(
      children: [
        Expanded(
          child: _BayModuleTile(
            label: 'BLACKBOX',
            tag: '${profile.highestCampaignLevel}/30',
            icon: Icons.sd_storage_outlined,
            isActive: true,
            onTap: _openBlackboxSheet,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _BayModuleTile(
            label: 'HANGAR',
            tag: 'DECK & POD',
            icon: Icons.tune_rounded,
            isActive: true,
            onTap: _openHangarSheet,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _BayModuleTile(
            label: '1V1 DUEL',
            tag: 'RANKED ELO',
            icon: Icons.wifi_tethering_rounded,
            isActive: true,
            onTap: _openRankedQueue,
          ),
        ),
      ],
    );
  }
}

class _BayModuleTile extends StatelessWidget {
  const _BayModuleTile({
    required this.label,
    required this.tag,
    required this.icon,
    required this.isActive,
    this.onTap,
  });

  final String label;
  final String tag;
  final IconData icon;
  final bool isActive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return CockpitGlassPanel(
      isActive: isActive,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
      child: Column(
        children: [
          Icon(
            icon,
            size: 17,
            color: isActive ? HadalColors.sonarGold : HadalColors.textMuted,
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: HadalTypography.telemetryLabel.copyWith(
              color: isActive
                  ? HadalColors.textPrimary
                  : HadalColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            tag,
            style: HadalTypography.telemetryLabel.copyWith(
              fontSize: 8.5,
              color: isActive ? HadalColors.sonarGold : HadalColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
