import 'dart:math' as math;

import 'package:hadal/features/multiplayer/data/hadal_auth_service.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/multiplayer/domain/matchmaking_state.dart';
import 'package:hadal/features/profile/domain/player_profile.dart';

/// Gateway for ELO matchmaking (`matchmake-elo` Edge Function + offline fallback).
abstract class MatchmakingGateway {
  Future<RankedMatchAssignment?> pollMatch({
    required PlayerProfile profile,
    required int waitSeconds,
    required bool allowBotFallback,
  });

  Future<void> cancelQueue();
}

class SupabaseMatchmakingRepository implements MatchmakingGateway {
  SupabaseMatchmakingRepository({
    HadalSupabaseClient? clientWrapper,
    HadalAuthGateway? authGateway,
  })  : _wrapper = clientWrapper ?? HadalSupabaseClient.instance,
        _auth = authGateway ?? SupabaseHadalAuthService.instance;

  final HadalSupabaseClient _wrapper;
  final HadalAuthGateway _auth;
  final math.Random _rng = math.Random();

  @override
  Future<RankedMatchAssignment?> pollMatch({
    required PlayerProfile profile,
    required int waitSeconds,
    required bool allowBotFallback,
  }) async {
    final client = _wrapper.clientOrNull;
    if (client == null) {
      // Offline-safe immediate Tier-matched WARDEN-AI fallback
      return buildBotFallbackAssignment(
        playerElo: profile.eloRating,
        seed: 208900 + _rng.nextInt(90000),
      );
    }

    try {
      await _auth.ensureSignedInAnonymously();
      await _auth.syncLoadoutToCloud(profile);

      final res = await client.functions.invoke(
        'matchmake-elo',
        body: <String, dynamic>{
          'waitSeconds': waitSeconds,
          'allowBotFallback': allowBotFallback,
        },
      );
      final data = res.data;
      if (data is Map<String, dynamic> && data['status'] == 'matched') {
        return RankedMatchAssignment.fromEdgePayload(
          data,
          playerElo: profile.eloRating,
        );
      }
      return null;
    } catch (_) {
      if (allowBotFallback) {
        return buildBotFallbackAssignment(
          playerElo: profile.eloRating,
          seed: 208900 + _rng.nextInt(90000),
        );
      }
      return null;
    }
  }

  @override
  Future<void> cancelQueue() async {
    final client = _wrapper.clientOrNull;
    final uid = client?.auth.currentUser?.id;
    if (client == null || uid == null) return;
    try {
      await client.from('matchmaking_queue').delete().eq('user_id', uid);
    } catch (_) {}
  }

  static RankedMatchAssignment buildBotFallbackAssignment({
    required int playerElo,
    required int seed,
  }) {
    final tier = RankedMatchAssignment.tierForElo(playerElo);
    return RankedMatchAssignment(
      matchId: 'bot-$seed',
      mapSeed: seed,
      rivalCallsign: 'WARDEN-AI (T${tier.tierNumber})',
      rivalPodHull: tier == RankedMatchAssignment.tierForElo(1300)
          ? RankedMatchAssignment.fromEdgePayload(const {}, playerElo: 1300)
                .rivalPodHull
          : RankedMatchAssignment.fromEdgePayload(const {}, playerElo: 1000)
                .rivalPodHull,
      rivalElo: playerElo,
      isBotFallback: true,
      aiTier: tier,
    );
  }
}
