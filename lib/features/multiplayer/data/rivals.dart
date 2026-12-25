import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/sim/race_rules.dart';
import 'package:hadal/features/multiplayer/data/friends.dart';

/// A pilot this one marked. They are not told.
class Rival {
  const Rival(
    this.name, {
    this.races = 0,
    this.me = 0,
    this.them = 0,
    this.beaten,
  });
  Rival.fromJson(Map<String, dynamic> json)
    : this(
        json['name'] as String,
        races: json['races'] as int,
        me: json['me'] as int,
        them: json['them'] as int,
        beaten: (json['beaten'] as num?)?.toDouble(),
      );
  final String name;

  /// Races of both, null while unknown, and who was ahead in how many. The rest
  /// were ties.
  final int? races;
  final int me, them;

  /// Their best time, when it got past the one of this pilot since they last
  /// looked at their rivals.
  final double? beaten;
}

class Rivals {
  const Rivals({this.all = const [], this.at, this.seen = false});
  final List<Rival> all;

  /// The clock of the database when it answered.
  final String? at;
  final bool seen;

  int get news => seen ? 0 : all.where((r) => r.beaten != null).length;
}

/// The scores against the marked pilots. They cost more than the lists of
/// friends, so they load when something shows them and not every few seconds.
/// A race covers everything that does, so they are new after it.
class RivalsWatch extends AutoDisposeAsyncNotifier<Rivals> {
  @override
  Future<Rivals> build() async {
    final marked = ref.watch(
      friendsProvider.select((h) => h.valueOrNull?.rivals.join('\n') ?? ''),
    );
    if (marked.isEmpty) return const Rivals();
    final json =
        await ref.read(friendCallProvider)('my_rivals', {'p_rules': raceRules})
            as Map?;
    return json == null
        ? const Rivals()
        : Rivals(
            all: [
              for (final r in json['rivals'] as List)
                Rival.fromJson((r as Map).cast<String, dynamic>()),
            ],
            at: json['at'] as String,
          );
  }

  /// The pilot looks at them now. The list stays as it is until it loads again.
  Future<void> look() async {
    final shown = state.valueOrNull;
    if (shown == null || shown.news == 0) return;
    // Before the answer, so that nothing is told twice meanwhile.
    state = AsyncData(Rivals(all: shown.all, at: shown.at, seen: true));
    try {
      await ref.read(friendCallProvider)('see_rivals', {'p_at': shown.at});
    } catch (_) {
      // Told again next time.
    }
  }
}

final rivalsProvider = AsyncNotifierProvider.autoDispose<RivalsWatch, Rivals>(
  RivalsWatch.new,
);

/// How many rivals beat the best time of this pilot, for a widget that may be
/// covered. See [friendsOnScreen].
int rivalNews(BuildContext context, WidgetRef ref) =>
    TickerMode.valuesOf(context).enabled
    ? ref.watch(rivalsProvider).valueOrNull?.news ?? 0
    : 0;

String markedText(String name, String? answer) => switch (answer) {
  'marked' => '$name is your rival. You hear when they beat your best time.',
  'gone' => '$name is not your rival any more.',
  'blocked' => 'You blocked $name. Unblock them first.',
  'full' => 'You have 20 rivals already.',
  _ => '$name has another name now.',
};
