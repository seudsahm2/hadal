import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/multiplayer/domain/pilot_rank.dart';
import 'package:hadal/features/multiplayer/domain/ranked_rules.dart';

/// Where this pilot stands before a ranked race, as the database saved it.
class RankedStanding {
  const RankedStanding({required this.finished, this.rating, this.races = 0});

  /// Finished Quick Battles, counted up to [rankedAfter].
  final int finished;

  /// Null before the first ranked race.
  final int? rating;
  final int races;

  bool get open => finished >= rankedAfter;

  int get missing => rankedAfter - finished;

  /// Short, because it stands on a button.
  String get label => !open
      ? '$missing ${missing == 1 ? 'battle' : 'battles'} left'
      : rating == null
      ? 'Race for points'
      : races < placementRaces
      ? 'Placement $races of $placementRaces'
      : '$rating points';

  /// Null during the placement races, and while nobody knows the rating.
  PilotRank? get rank =>
      rating == null || races < placementRaces ? null : PilotRank.of(rating!);
}

/// Null while it is unknown. The host decides anyway, so a phone that cannot
/// read it may still ask for a ranked race.
final rankedStandingProvider = FutureProvider.autoDispose<RankedStanding?>((
  ref,
) async {
  final client = HadalSupabaseClient.instance.clientOrNull;
  if (client == null) return null;
  final pilot = client.auth.currentUser?.id;
  // Nobody has raced online on this phone yet.
  if (pilot == null) return const RankedStanding(finished: 0);
  final (races, rating) = await (
    client
        .from('race_seats')
        .select('race_id,races!inner(mode)')
        .eq('pilot_id', pilot)
        .eq('status', 'finished')
        .eq('races.mode', 'quick')
        .limit(rankedAfter),
    client
        .from('pilot_ratings')
        .select('rating,races')
        .eq('pilot_id', pilot)
        .maybeSingle(),
  ).wait.timeout(const Duration(seconds: 10));
  final raced = rating?['races'] as int? ?? 0;
  return RankedStanding(
    finished: races.length,
    rating: raced == 0 ? null : (rating!['rating'] as num).round(),
    races: raced,
  );
});
