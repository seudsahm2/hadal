import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/sim/race_rules.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/multiplayer/data/pilot_profile.dart';

/// This pilot beside another one. Races with friends count only in [together].
class PilotComparison {
  PilotComparison.fromJson(Map<String, dynamic> json)
    : this._(
        json['me'] as Map<String, dynamic>,
        json['them'] as Map<String, dynamic>,
        json['together'] as Map<String, dynamic>,
      );
  PilotComparison._(
    Map<String, dynamic> me,
    Map<String, dynamic> them,
    Map<String, dynamic> both,
  ) : myName = me['name'] as String? ?? 'You',
      theirName = them['name'] as String,
      me = PilotProfile.fromJson(me),
      them = PilotProfile.fromJson(them),
      together = (
        races: both['races'] as int,
        me: both['me'] as int,
        them: both['them'] as int,
      );

  final String myName, theirName;
  final PilotProfile me, them;

  /// Races of both, and who was ahead in how many. The rest were ties.
  final ({int races, int me, int them}) together;
}

/// By the name of the other pilot. Null when there is none, or they hide.
final pilotComparisonProvider = FutureProvider.autoDispose
    .family<PilotComparison?, String>((ref, name) async {
      final client = HadalSupabaseClient.instance.clientOrNull;
      if (client?.auth.currentUser == null) throw StateError('Not connected');
      final json = await client!
          .rpc<Map<String, dynamic>?>(
            'compare_pilots',
            params: {'p_name': name, 'p_rules': raceRules},
          )
          .timeout(const Duration(seconds: 10));
      return json == null ? null : PilotComparison.fromJson(json);
    });
