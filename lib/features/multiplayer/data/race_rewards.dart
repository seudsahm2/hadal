import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/progress/save_sync.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';

/// One race as the database saved it for this pilot.
class RaceSummary {
  const RaceSummary({
    required this.lumen,
    required this.balance,
    required this.races,
    required this.wins,
    this.best,
    this.rating,
  });
  RaceSummary.fromJson(Map<String, dynamic> json)
    : lumen = json['lumen'] as int,
      balance = json['balance'] as int,
      races = json['races'] as int,
      wins = json['wins'] as int,
      best = (json['best'] as num?)?.toDouble(),
      rating = switch (json['rating']) {
        {
          'before': final int before,
          'after': final int after,
          'races': final int races,
        } =>
          (before: before, after: after, races: races),
        _ => null,
      };

  /// Paid for this race, and everything won online so far.
  final int lumen, balance;
  final int races, wins;

  /// The best time before this race, over the same laps and rules.
  final double? best;

  /// What a ranked race did to the rating, and how many there were so far.
  final ({int before, int after, int races})? rating;
}

enum RewardStage {
  saving,

  /// Taking longer than usual. The race host keeps trying for hours.
  late,
  saved,
}

typedef RaceReward = ({RewardStage stage, RaceSummary? summary});

/// Reads the saved race. Null while the host has not saved it yet.
typedef LoadRaceSummary = Future<RaceSummary?> Function(String raceId);

final raceSummaryProvider = Provider<LoadRaceSummary>(
  (ref) => (raceId) async {
    final reply = await HadalSupabaseClient.instance.clientOrNull
        ?.rpc<Map<String, dynamic>?>('race_summary', params: {'p_race': raceId})
        .timeout(const Duration(seconds: 10));
    return reply == null ? null : RaceSummary.fromJson(reply);
  },
);

/// Shows a reward only once the database has it. Asks while the results are on
/// screen, and stops when they close.
class RaceRewards extends AutoDisposeFamilyNotifier<RaceReward, String> {
  static const waits = [300, 700, 1000, 1500, 2500, 4000, 6000];
  static const later = 15000;
  Timer? _timer;
  bool _closed = false;

  @override
  RaceReward build(String arg) {
    ref.onDispose(() {
      _closed = true;
      _timer?.cancel();
    });
    _ask(0);
    return (stage: RewardStage.saving, summary: null);
  }

  void _ask(int attempt) {
    final wait = attempt < waits.length ? waits[attempt] : later;
    _timer = Timer(Duration(milliseconds: wait), () async {
      RaceSummary? summary;
      try {
        summary = await ref.read(raceSummaryProvider)(arg);
      } catch (_) {
        // No connection. The race is saved by the host, not by this phone.
      }
      if (_closed) return;
      if (summary != null) {
        state = (stage: RewardStage.saved, summary: summary);
        // Brings the new balance into the garage.
        unawaited(ref.read(saveSyncProvider.notifier).sync());
        return;
      }
      if (attempt >= waits.length - 1) {
        state = (stage: RewardStage.late, summary: null);
      }
      _ask(attempt + 1);
    });
  }
}

final raceRewardsProvider = NotifierProvider.autoDispose
    .family<RaceRewards, RaceReward, String>(RaceRewards.new);
