import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/multiplayer/data/friends.dart';
import 'package:hadal/features/multiplayer/data/pilot_comparison.dart';
import 'package:hadal/features/multiplayer/data/pilot_profile.dart';
import 'package:hadal/features/multiplayer/domain/race_awards.dart';
import 'package:hadal/features/multiplayer/presentation/online_page.dart';
import 'package:hadal/features/multiplayer/presentation/pilot_menu.dart';
import 'package:hadal/features/multiplayer/presentation/rank_emblem.dart';
import 'package:material_ui/material_ui.dart';

/// This pilot and another one side by side.
class ComparePilotsScreen extends ConsumerWidget {
  const ComparePilotsScreen({
    super.key,
    required this.name,
    required this.onChallenge,
  });
  final String name;

  /// One against one with this friend.
  final VoidCallback onChallenge;

  /// What this pilot can do now about the other one.
  Widget _next(BuildContext context, WidgetRef ref) {
    final home = friendsOnScreen(context, ref);
    if (home == null || !home.named || home.blocked.contains(name)) {
      return const SizedBox();
    }
    if (ref.watch(friendsBusyProvider).contains(name)) {
      return Text('One moment…', style: HUi.body(12, color: HUi.mist));
    }
    if (home.waiting.contains(name)) {
      return Text('Friend request sent', style: HUi.body(12, color: HUi.mist));
    }
    final friend = home.isFriend(name);
    return SizedBox(
      width: 170,
      child: ChunkyButton(
        label: friend
            ? 'CHALLENGE'
            : home.asking.contains(name)
            ? 'ACCEPT'
            : 'ADD FRIEND',
        icon: friend
            ? Icons.sports_score_rounded
            : Icons.person_add_alt_1_rounded,
        tone: friend ? ChunkyTone.gold : ChunkyTone.teal,
        height: 42,
        fontSize: 13,
        // Asking back is saying yes.
        onTap: friend ? onChallenge : () => askFriend(context, ref, name),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loaded = ref.watch(pilotComparisonProvider(name));
    return OnlinePage(
      children: [
        Row(
          children: [
            Semantics(
              button: true,
              label: 'Back',
              child: HIconButton(
                icon: Icons.arrow_back_rounded,
                size: 38,
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HText('Side by side', size: 28),
                  SizedBox(height: 4),
                  HLabel('Quick Battle and Ranked  ·  All time', size: 10),
                ],
              ),
            ),
            if (loaded.valueOrNull != null) ...[
              _next(context, ref),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: 'More about $name',
                child: HIconButton(
                  icon: Icons.more_horiz_rounded,
                  size: 38,
                  onTap: () => openPilotMenu(context, ref, name),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: loaded.when(
            skipLoadingOnRefresh: false,
            data: (c) => c == null
                ? OnlineNote('$name is not on the leaderboards any more.')
                : _Pair(c),
            loading: () => const OnlineWait(),
            error: (_, _) => OnlineNote(
              'The pilots could not be loaded.\nCheck your connection.',
              onRetry: () => ref.invalidate(pilotComparisonProvider(name)),
            ),
          ),
        ),
      ],
    );
  }
}

class _Pair extends StatelessWidget {
  const _Pair(this.pair);
  final PilotComparison pair;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(flex: 9, child: _Pilot(pair.myName, pair.me, mine: true)),
      const SizedBox(width: 12),
      Expanded(
        flex: 14,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _Numbers(pair.me, pair.them)),
            const SizedBox(height: 10),
            SizedBox(height: 58, child: _Together(pair)),
          ],
        ),
      ),
      const SizedBox(width: 12),
      Expanded(flex: 9, child: _Pilot(pair.theirName, pair.them)),
    ],
  );
}

class _Pilot extends StatelessWidget {
  const _Pilot(this.name, this.profile, {this.mine = false});
  final String name;
  final PilotProfile profile;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final rating = profile.rating, rank = rating?.rank, ship = profile.ship;
    return HSurface(
      accent: mine ? HUi.teal : HUi.rim,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        children: [
          // As wide as the card, so that everything below is centred in it.
          SizedBox(
            width: double.infinity,
            height: 24,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                name,
                style: HUi.body(17, color: mine ? HUi.teal : HUi.white),
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (rank != null)
            RankEmblem(rank, size: 50)
          else
            const Icon(Icons.emoji_events_rounded, size: 50, color: HUi.steel),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: HText(rank?.label ?? 'No rank yet', size: 15),
          ),
          if (rank != null)
            Text('${rating!.now} points', style: HUi.body(12, color: HUi.teal)),
          if (profile.world case final world?)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                world.label,
                style: HUi.body(11, color: world.top100 ? HUi.gold : HUi.mist),
              ),
            ),
          Expanded(
            child: ship == null
                ? const SizedBox()
                : Image.asset(
                    'assets/images/${ship.sprite}',
                    fit: BoxFit.contain,
                    semanticLabel: ship.name,
                  ),
          ),
        ],
      ),
    );
  }
}

class _Numbers extends StatelessWidget {
  const _Numbers(this.me, this.them);
  final PilotProfile me, them;

  @override
  Widget build(BuildContext context) => HSurface(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
    child: Column(
      children: [
        _row('Races', me.races, them.races, better: null),
        _row('Wins', me.wins, them.wins),
        _row(
          'Win rate',
          me.winRate,
          them.winRate,
          show: (v) => '${(100 * v).round()}%',
        ),
        _row(
          'Best time',
          me.best,
          them.best,
          better: (a, b) => a < b,
          show: (v) => '${v.toStringAsFixed(2)} s',
        ),
        _row(RaceAward.overtaker.label, me.counts.passes, them.counts.passes),
        _row('Hits landed', me.counts.hits, them.counts.hits),
        _row('Escapes', me.counts.escapes, them.counts.escapes),
      ],
    ),
  );

  static bool _more(num a, num b) => a > b;

  /// The better one stands out. A value nobody has yet loses to any other.
  Widget _row(
    String label,
    num? mine,
    num? theirs, {
    bool Function(num a, num b)? better = _more,
    String Function(num v)? show,
  }) {
    String text(num? v) => v == null
        ? '–'
        : show == null
        ? '$v'
        : show(v);
    // What reads the same is the same.
    bool ahead(num? a, num? b) =>
        better != null &&
        a != null &&
        text(a) != text(b) &&
        (b == null || better(a, b));
    Widget value(num? a, num? b, TextAlign align) => Expanded(
      child: Text(
        text(a),
        textAlign: align,
        style: HUi.body(15, color: ahead(a, b) ? HUi.gold : HUi.white),
      ),
    );
    return Expanded(
      child: Row(
        children: [
          value(mine, theirs, TextAlign.left),
          HLabel(label, size: 10),
          value(theirs, mine, TextAlign.right),
        ],
      ),
    );
  }
}

class _Together extends StatelessWidget {
  const _Together(this.pair);
  final PilotComparison pair;

  @override
  Widget build(BuildContext context) {
    final t = pair.together;
    return HSurface(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: t.races == 0
              ? Text(
                  'You have not raced each other yet.',
                  style: HUi.body(13, color: HUi.mist),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HLabel(
                      t.races == 1
                          ? 'One race together'
                          : '${t.races} races together',
                      size: 9,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'You ahead ${t.me}  ·  ${pair.theirName} ahead ${t.them}',
                      style: HUi.body(14),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
