import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/ai/ai_tier_profile.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';
import 'package:hadal/features/multiplayer/data/hadal_auth_service.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/multiplayer/data/matchmaking_repository.dart';
import 'package:hadal/features/multiplayer/domain/matchmaking_state.dart';
import 'package:hadal/features/multiplayer/presentation/ranked_queue_modal.dart';
import 'package:hadal/features/profile/domain/player_profile.dart';
import 'package:material_ui/material_ui.dart';

class _MockMatchmakingGateway implements MatchmakingGateway {
  _MockMatchmakingGateway({this.returnAfterPolls = 1});

  final int returnAfterPolls;
  int pollCount = 0;
  bool cancelled = false;

  @override
  Future<RankedMatchAssignment?> pollMatch({
    required PlayerProfile profile,
    required int waitSeconds,
    required bool allowBotFallback,
  }) async {
    pollCount++;
    if (pollCount >= returnAfterPolls) {
      return const RankedMatchAssignment(
        matchId: 'match-test-01',
        mapSeed: 777888,
        rivalCallsign: 'PILOT-RIVAL',
        rivalPodHull: PodHullId.aegisBastion,
        rivalElo: 1020,
        isBotFallback: false,
        aiTier: WardenAiTier.tier2Enforcer,
      );
    }
    return null;
  }

  @override
  Future<void> cancelQueue() async {
    cancelled = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 13 — Supabase Auth, ELO Matchmaking & Offline-Safe Sync', () {
    test('HadalSupabaseClient & AuthService initialize safely offline without throwing', () async {
      await HadalSupabaseClient.instance.initialize();
      expect(HadalSupabaseClient.instance.isOnlineReady, isFalse);

      final uid = await SupabaseHadalAuthService.instance
          .ensureSignedInAnonymously();
      expect(uid, isNull);
    });

    test('ELO matchmaking window widens ±150 + 50 per 5s wait and parses Edge payload', () {
      expect(MatchmakingState.computeEloWindow(0), 150);
      expect(MatchmakingState.computeEloWindow(4), 150);
      expect(MatchmakingState.computeEloWindow(5), 200);
      expect(MatchmakingState.computeEloWindow(10), 250);
      expect(MatchmakingState.computeEloWindow(15), 300);

      final assignment = RankedMatchAssignment.fromEdgePayload(
        {
          'matchId': 'uuid-123',
          'mapSeed': 998877,
          'isBotFallback': false,
          'rivalProfile': {
            'callsign': 'DEPTH-HUNTER',
            'elo_rating': 1140,
            'selected_pod_id': 'pod_specter_mk4',
          },
        },
        playerElo: 1100,
      );
      expect(assignment.matchId, 'uuid-123');
      expect(assignment.mapSeed, 998877);
      expect(assignment.rivalPodHull, PodHullId.specterMk4);
      expect(assignment.isBotFallback, isFalse);
    });

    test('Cloud profile sync payload excludes competitive ELO & Shards (RLS guard)', () {
      const profile = PlayerProfile(
        aetherShards: 9999,
        eloRating: 2500,
        selectedPodId: 'pod_specter_mk4',
      );
      final payload = SupabaseHadalAuthService.buildCloudLoadoutPayload(
        userId: 'user-1',
        profile: profile,
      );
      expect(payload['id'], 'user-1');
      expect(payload['selected_pod_id'], 'pod_specter_mk4');
      expect(payload.containsKey('elo_rating'), isFalse);
      expect(payload.containsKey('aether_shards'), isFalse);
    });

    testWidgets('RankedQueueModal displays sonar scan and invokes onMatched', (tester) async {
      final mockGateway = _MockMatchmakingGateway(returnAfterPolls: 2);
      RankedMatchAssignment? matched;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: RankedQueueModal(
                gateway: mockGateway,
                onMatched: (a) => matched = a,
              ),
            ),
          ),
        ),
      );

      expect(
        find.textContaining('SCANNING TRENCH FREQUENCIES'),
        findsOneWidget,
      );

      // Advance 1s timer for second poll -> match found
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(matched?.matchId, 'match-test-01');
      expect(matched?.mapSeed, 777888);
    });
  });
}
