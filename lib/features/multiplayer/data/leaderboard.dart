import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/sim/race_rules.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/multiplayer/data/pilot_profile.dart';

/// What pilots are compared by. The database knows the names of these.
enum Board {
  points('Ranked points'),
  wins('Wins'),
  time('Best time'),
  hits('Hits landed');

  const Board(this.label);
  final String label;

  /// Points are what they are now. The others can start again.
  bool get hasPeriods => this != points;

  /// Under the name of the board, which says what is counted.
  String short(num value) => this == time ? show(value) : '$value';

  String show(num value) => switch (this) {
    points => '$value points',
    wins => value == 1 ? '1 win' : '$value wins',
    time => '${value.toStringAsFixed(2)} s',
    hits => value == 1 ? '1 hit' : '$value hits',
  };
}

enum BoardPeriod {
  week('This week'),
  month('This month'),
  all('All time');

  const BoardPeriod(this.label);
  final String label;
}

/// One page of a board.
class Standings {
  const Standings({
    this.page = 1,
    this.pages = 1,
    this.listed,
    this.me,
    this.rows = const [],
  });
  Standings.fromJson(Map<String, dynamic> json)
    : page = json['page'] as int,
      pages = json['pages'] as int,
      listed = json['listed'] as bool?,
      me = switch (json['me']) {
        final Map<String, dynamic> m => (
          place: m['place'] as int,
          value: m['value'] as num,
          page: m['page'] as int,
        ),
        _ => null,
      },
      rows = [
        for (final row in json['rows'] as List)
          StandingRow.fromJson(row as Map<String, dynamic>),
      ];

  final int page, pages;

  /// Whether others see this pilot. Null for one without a name online.
  final bool? listed;

  /// Null when this pilot is not on the board.
  final ({int place, num value, int page})? me;
  final List<StandingRow> rows;
}

class StandingRow {
  const StandingRow({
    required this.place,
    required this.name,
    required this.value,
    this.ship,
    this.me = false,
  });
  StandingRow.fromJson(Map<String, dynamic> json)
    : place = json['place'] as int,
      name = json['name'] as String,
      value = json['value'] as num,
      ship = shipNamed(json['ship']),
      me = json['me'] as bool;

  /// Equal values share a place.
  final int place;
  final String name;
  final num value;

  /// The ship of a best time.
  final ShipSpec? ship;
  final bool me;
}

typedef BoardQuery = ({Board board, BoardPeriod period, int page});

/// Null on a phone that has never raced online.
final leaderboardProvider = FutureProvider.autoDispose
    .family<Standings?, BoardQuery>((ref, ask) async {
      final client = HadalSupabaseClient.instance.clientOrNull;
      if (client == null) throw StateError('Not connected');
      if (client.auth.currentUser == null) return null;
      final json = await client
          .rpc<Map<String, dynamic>>(
            'leaderboard',
            params: {
              'p_board': ask.board.name,
              'p_period': ask.period.name,
              'p_rules': raceRules,
              'p_page': ask.page,
            },
          )
          .timeout(const Duration(seconds: 10));
      return Standings.fromJson(json);
    });

/// Shows this pilot to others, or hides them from every board.
final listPilotProvider = Provider<Future<void> Function(bool listed)>(
  (ref) => (listed) async {
    final client = HadalSupabaseClient.instance.clientOrNull;
    final pilot = client?.auth.currentUser?.id;
    if (client == null || pilot == null) throw StateError('Not connected');
    await client
        .from('battle_names')
        .update({'listed': listed})
        .eq('pilot_id', pilot)
        .timeout(const Duration(seconds: 10));
  },
);
