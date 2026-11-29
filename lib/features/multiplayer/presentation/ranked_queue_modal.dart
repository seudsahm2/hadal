import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/app/theme/cockpit_glass_panel.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/app/theme/hadal_typography.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/multiplayer/data/matchmaking_repository.dart';
import 'package:hadal/features/multiplayer/domain/matchmaking_state.dart';
import 'package:hadal/features/profile/presentation/player_profile_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Diegetic Sonar-Sweep Ranked 1v1 Matchmaking Modal (`Phase 13`).
///
/// Polls `matchmake-elo` with widening `±150 ELO` (+50/5s) and falls back
/// cleanly to a Tier-matched WARDEN-AI match after 15s (or immediately offline).
class RankedQueueModal extends ConsumerStatefulWidget {
  const RankedQueueModal({
    super.key,
    required this.onMatched,
    this.gateway,
  });

  final ValueChanged<RankedMatchAssignment> onMatched;
  final MatchmakingGateway? gateway;

  @override
  ConsumerState<RankedQueueModal> createState() => _RankedQueueModalState();
}

class _RankedQueueModalState extends ConsumerState<RankedQueueModal>
    with SingleTickerProviderStateMixin {
  late final MatchmakingGateway _gateway =
      widget.gateway ?? SupabaseMatchmakingRepository();
  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  Timer? _pollTimer;
  int _elapsedSec = 0;
  int _eloWindow = MatchmakingState.baseEloWindow;
  MatchmakingStatus _status = MatchmakingStatus.searching;
  bool _isPolling = false;

  @override
  void initState() {
    super.initState();
    HadalAudioEngine.instance.playSfx(HadalSfx.sonarPing);
    _pollOnce();
    _pollTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _status != MatchmakingStatus.searching) return;
      setState(() {
        _elapsedSec++;
        _eloWindow = MatchmakingState.computeEloWindow(_elapsedSec);
      });
      _pollOnce();
    });
  }

  Future<void> _pollOnce() async {
    if (_isPolling || !mounted || _status != MatchmakingStatus.searching) return;
    _isPolling = true;
    try {
      final profile = ref.read(playerProfileProvider);
      final allowFallback =
          !HadalSupabaseClient.instance.isOnlineReady ||
          _elapsedSec >= MatchmakingState.botFallbackTimeoutSec;
      final assignment = await _gateway.pollMatch(
        profile: profile,
        waitSeconds: _elapsedSec,
        allowBotFallback: allowFallback,
      );
      if (!mounted) return;
      if (assignment != null) {
        _status = MatchmakingStatus.matched;
        _pollTimer?.cancel();
        Navigator.of(context).pop();
        widget.onMatched(assignment);
      }
    } finally {
      _isPolling = false;
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _pulseController.dispose();
    if (_status == MatchmakingStatus.searching) {
      _gateway.cancelQueue();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isOnline = HadalSupabaseClient.instance.isOnlineReady;
    final profile = ref.watch(playerProfileProvider);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'RANKED 1V1 // MATCHMAKING',
                  style: HadalTypography.subtitleProtocol,
                ),
                Text(
                  isOnline ? 'ONLINE' : 'OFFLINE-SAFE',
                  style: HadalTypography.telemetryLabel.copyWith(
                    color: isOnline
                        ? HadalColors.aetherOreCore
                        : HadalColors.sonarGold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Center(
              child: AnimatedBuilder(
                animation: _pulseController,
                builder: (context, _) => Container(
                  width: 78,
                  height: 78,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: HadalColors.sonarGold.withValues(
                        alpha: 1.0 - _pulseController.value * 0.75,
                      ),
                      width: 2.0,
                    ),
                    color: HadalColors.sonarGold.withValues(alpha: 0.08),
                  ),
                  child: const Icon(
                    Icons.wifi_tethering_rounded,
                    size: 34,
                    color: HadalColors.sonarGold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'SCANNING TRENCH FREQUENCIES... ±$_eloWindow ELO',
              textAlign: TextAlign.center,
              style: HadalTypography.telemetryValue.copyWith(
                fontSize: 12,
                color: HadalColors.sonarSpecular,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'PILOT ELO ${profile.eloRating} // ELAPSED ${_elapsedSec}S (BOT FALLBACK AT 15S)',
              textAlign: TextAlign.center,
              style: HadalTypography.telemetryLabel,
            ),
            const SizedBox(height: 18),
            CockpitGlassPanel(
              onTap: () {
                _status = MatchmakingStatus.cancelled;
                _gateway.cancelQueue();
                Navigator.of(context).pop();
              },
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'ABORT QUEUE',
                textAlign: TextAlign.center,
                style: HadalTypography.telemetryLabel.copyWith(
                  color: HadalColors.thermalBreachCore,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
