import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/sim/race_rules.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/multiplayer/domain/pilot_rank.dart';
import 'package:hadal/features/multiplayer/domain/race_awards.dart';
import 'package:hadal/features/multiplayer/domain/ranked_rules.dart';

/// Everything a pilot did online, worked out from the races the host saved.
class PilotProfile {
  const PilotProfile({
    this.races = 0,
    this.finished = 0,
    this.wins = 0,
    this.best,
    this.counts = const RaceCounts(),
    this.ship,
    this.rating,
    this.world,
    this.recent = const [],
  });

  PilotProfile.fromJson(Map<String, dynamic> json)
    : races = json['races'] as int,
      finished = json['finished'] as int,
      wins = json['wins'] as int,
      best = (json['best'] as num?)?.toDouble(),
      counts = RaceCounts(
        passes: json['passes'] as int,
        hits: json['hits'] as int,
        taken: json['taken'] as int,
        breaches: json['breaches'] as int,
        escapes: json['escapes'] as int,
      ),
      ship = shipNamed(json['ship']),
      rating = switch (json['rating']) {
        final Map<String, dynamic> r => ProfileRating.fromJson(r),
        _ => null,
      },
      // Not from a database older than this app.
      world = switch (json['world']) {
        final Map<String, dynamic> w => WorldPlace(
          w['place'] as int,
          w['of'] as int,
        ),
        _ => null,
      },
      // Only the pilot sees these.
      recent = [
        for (final race in json['recent'] as List? ?? const [])
          PastRace.fromJson(race as Map<String, dynamic>),
      ];

  /// Started, finished and won. Cancelled races do not count.
  final int races, finished, wins;

  /// From 0 to 1. Null before the first race.
  double? get winRate => races == 0 ? null : wins / races;

  /// The best time over one lap under the rules of this app.
  final double? best;
  final RaceCounts counts;

  /// Flown most often. Null for a new pilot, or a ship this app does not know.
  final ShipSpec? ship;

  /// Null before the first ranked race.
  final ProfileRating? rating;

  /// By ranked points. Null without a rank, and for a hidden pilot.
  final WorldPlace? world;

  /// The last races, newest first.
  final List<PastRace> recent;
}

/// A place among all pilots with a rank.
class WorldPlace {
  const WorldPlace(this.place, this.of);
  final int place, of;

  /// Among a hundred pilots or fewer everyone would be in it.
  bool get top100 => of > 100 && place <= 100;

  String get label =>
      top100 ? 'Top 100  ·  No. $place' : 'World No. $place of $of';
}

class ProfileRating {
  const ProfileRating({
    required this.now,
    required this.races,
    this.peak,
    this.streak = 0,
  });
  ProfileRating.fromJson(Map<String, dynamic> json)
    : now = json['now'] as int,
      races = json['races'] as int,
      peak = json['peak'] as int?,
      streak = json['streak'] as int;

  final int now, races;

  /// The highest rating since the placement races. Null during them.
  final int? peak;

  /// Ranked wins in a row.
  final int streak;

  /// Null during the placement races.
  PilotRank? get rank => races < placementRaces ? null : PilotRank.of(now);
}

class PastRace {
  const PastRace({
    required this.mode,
    required this.at,
    this.ship,
    this.place,
    this.time,
    this.points,
    this.forfeit = false,
  });
  PastRace.fromJson(Map<String, dynamic> json)
    : mode = json['mode'] as String,
      at = DateTime.parse(json['at'] as String),
      ship = shipNamed(json['ship']),
      place = json['place'] as int?,
      time = (json['time'] as num?)?.toDouble(),
      points = json['points'] as int?,
      forfeit = json['status'] == 'forfeit';

  final String mode;
  final DateTime at;
  final ShipSpec? ship;

  /// Null unless the pilot finished.
  final int? place;
  final double? time;

  /// What a ranked race did to the rating.
  final int? points;
  final bool forfeit;

  String get modeLabel => switch (mode) {
    'quick' => 'Quick Battle',
    'private' => 'With friends',
    'ranked' => 'Ranked',
    _ => 'Race',
  };
}

/// Null for a ship this app does not know.
ShipSpec? shipNamed(Object? id) =>
    ShipSpec.all.where((s) => s.id.name == id).firstOrNull;

final pilotProfileProvider = FutureProvider.autoDispose<PilotProfile>((
  ref,
) async {
  final client = HadalSupabaseClient.instance.clientOrNull;
  if (client == null) throw StateError('Not connected');
  // Nobody has raced online on this phone yet.
  if (client.auth.currentUser == null) return const PilotProfile();
  final json = await client
      .rpc<Map<String, dynamic>>(
        'pilot_profile',
        params: {'p_rules': raceRules},
      )
      .timeout(const Duration(seconds: 10));
  return PilotProfile.fromJson(json);
});
