import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/app/theme/cockpit_glass_panel.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/app/theme/hadal_typography.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/features/campaign/domain/campaign_level.dart';
import 'package:hadal/features/profile/presentation/player_profile_controller.dart';
import 'package:material_ui/material_ui.dart';

/// 30-Level Descent Campaign ("Blackbox Archive") & 15 Lore Logs (`Phase 12`).
class BlackboxArchiveSheet extends ConsumerStatefulWidget {
  const BlackboxArchiveSheet({
    super.key,
    required this.onDeployCampaignLevel,
  });

  final ValueChanged<CampaignLevelSpec> onDeployCampaignLevel;

  @override
  ConsumerState<BlackboxArchiveSheet> createState() =>
      _BlackboxArchiveSheetState();
}

class _BlackboxArchiveSheetState extends ConsumerState<BlackboxArchiveSheet> {
  bool _showLoreTab = false;
  BlackboxLoreLog? _selectedLog;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(playerProfileProvider);

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.78,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'BLACKBOX ARCHIVE // 11,000M',
                    style: HadalTypography.subtitleProtocol,
                  ),
                  Text(
                    '${profile.unlockedLoreLogIds.length}/15 LOGS',
                    style: HadalTypography.telemetryValue.copyWith(
                      fontSize: 12,
                      color: HadalColors.sonarGold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: CockpitGlassPanel(
                      isActive: !_showLoreTab,
                      onTap: () => setState(() => _showLoreTab = false),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        '30-LEVEL CAMPAIGN',
                        textAlign: TextAlign.center,
                        style: HadalTypography.telemetryLabel,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: CockpitGlassPanel(
                      isActive: _showLoreTab,
                      onTap: () => setState(() => _showLoreTab = true),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        '15 LORE LOGS',
                        textAlign: TextAlign.center,
                        style: HadalTypography.telemetryLabel,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _showLoreTab
                    ? _buildLoreList(profile.unlockedLoreLogIds)
                    : _buildCampaignList(profile.highestCampaignLevel),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCampaignList(int highestLevel) {
    return ListView.separated(
      itemCount: CampaignLevelSpec.allLevels.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final spec = CampaignLevelSpec.allLevels[index];
        final isUnlocked = spec.level <= highestLevel;
        final isCleared = spec.level < highestLevel;

        return CockpitGlassPanel(
          isActive: spec.level == highestLevel,
          onTap: isUnlocked
              ? () {
                  Navigator.of(context).pop();
                  widget.onDeployCampaignLevel(spec);
                }
              : null,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                child: Text(
                  'L${spec.level.toString().padLeft(2, '0')}',
                  style: HadalTypography.telemetryValue.copyWith(
                    fontSize: 13,
                    color: isUnlocked
                        ? HadalColors.sonarGold
                        : HadalColors.textMuted,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      spec.title.toUpperCase(),
                      style: HadalTypography.telemetryLabel.copyWith(
                        color: isUnlocked
                            ? HadalColors.textPrimary
                            : HadalColors.textMuted,
                      ),
                    ),
                    Text(
                      '-${spec.targetDepthMeters}M // T${spec.aiTier.tierNumber} AI // +${spec.shardReward} SHD',
                      style: HadalTypography.telemetryLabel.copyWith(
                        fontSize: 8.5,
                        color: HadalColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                isCleared
                    ? Icons.check_circle_rounded
                    : (isUnlocked
                          ? Icons.play_arrow_rounded
                          : Icons.lock_outline_rounded),
                size: 18,
                color: isCleared
                    ? HadalColors.aetherOreCore
                    : (isUnlocked
                          ? HadalColors.sonarGold
                          : HadalColors.textMuted),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLoreList(List<String> unlockedIds) {
    final activeLog = _selectedLog;
    if (activeLog != null) {
      return CockpitGlassPanel(
        isActive: true,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    activeLog.title,
                    style: HadalTypography.telemetryValue.copyWith(
                      fontSize: 12,
                      color: HadalColors.sonarGold,
                    ),
                  ),
                ),
                Text(
                  activeLog.depthTag,
                  style: HadalTypography.telemetryLabel,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: SingleChildScrollView(
                child: Text(
                  activeLog.transcript,
                  style: HadalTypography.bodyLore.copyWith(
                    color: HadalColors.textPrimary,
                    height: 1.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            CockpitGlassPanel(
              onTap: () => setState(() => _selectedLog = null),
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                'BACK TO LOG INDEX',
                textAlign: TextAlign.center,
                style: HadalTypography.telemetryLabel,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      itemCount: BlackboxLoreLog.allLogs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final log = BlackboxLoreLog.allLogs[index];
        final isUnlocked = unlockedIds.contains(log.id);
        return CockpitGlassPanel(
          isActive: isUnlocked,
          onTap: isUnlocked
              ? () {
                  HadalAudioEngine.instance.playSfx(HadalSfx.sonarPing);
                  setState(() => _selectedLog = log);
                }
              : null,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(
                isUnlocked
                    ? Icons.graphic_eq_rounded
                    : Icons.lock_outline_rounded,
                size: 16,
                color: isUnlocked
                    ? HadalColors.sonarGold
                    : HadalColors.textMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isUnlocked
                      ? log.title
                      : 'ENCRYPTED // CLEAR LEVEL ${log.unlockLevel}',
                  style: HadalTypography.telemetryLabel.copyWith(
                    color: isUnlocked
                        ? HadalColors.textPrimary
                        : HadalColors.textMuted,
                  ),
                ),
              ),
              Text(
                log.depthTag,
                style: HadalTypography.telemetryLabel.copyWith(fontSize: 8.5),
              ),
            ],
          ),
        );
      },
    );
  }
}
