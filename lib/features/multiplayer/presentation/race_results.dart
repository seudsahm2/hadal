import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/race_rewards.dart';
import 'package:hadal/features/multiplayer/domain/pilot_rank.dart';
import 'package:hadal/features/multiplayer/domain/race_awards.dart';
import 'package:hadal/features/multiplayer/domain/ranked_rules.dart';
import 'package:hadal/features/multiplayer/presentation/rank_emblem.dart';
import 'package:hadal/features/multiplayer/presentation/victory_card.dart';
import 'package:material_ui/material_ui.dart';

/// The end of an online race. One screen without scrolling on every phone.
class RaceResults extends StatelessWidget {
  const RaceResults({
    super.key,
    required this.session,
    required this.onAgain,
    required this.onJoinRoom,
    required this.onMenu,
  });
  final BattleSession session;
  final VoidCallback onAgain, onJoinRoom, onMenu;

  RaceAwards? get _awards {
    final counts = session.counts;
    if (counts == null) return null;
    return RaceAwards(counts, [
      for (var i = 0; i < session.count; i++) session.placeOf(i),
    ]);
  }

  void _card(BuildContext context, RaceAwards? awards) {
    final s = session;
    final place = s.placeOf(s.seat);
    showVictoryCard(context, (
      title: s.resultTitle,
      pilot: s.nameAt(s.seat),
      place: place,
      pilots: s.count,
      laps: s.lapText,
      time: place == null ? 'Did not finish' : s.resultTime(s.seat),
      ship: s.roster[s.seat].loadout?.ship ?? ShipSpec.all.first,
      titles: [
        if (awards?.mvp == s.seat) 'MVP',
        for (final MapEntry(key: award, value: seats)
            in awards?.winners.entries ??
                const <MapEntry<RaceAward, List<int>>>[])
          if (seats.contains(s.seat))
            award.counted(award.score(s.counts![s.seat])),
      ],
    ));
  }

  void _stats(BuildContext context) => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('Connection and pace'),
      content: Text(session.metrics.report(session.seed)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('CLOSE'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = session;
    final awards = _awards;
    final won = s.placeOf(s.seat) == 1;
    return LayoutBuilder(
      builder: (context, box) {
        // One layout, scaled to the phone.
        const width = 780.0;
        final height = (width * box.maxHeight / box.maxWidth).clamp(
          340.0,
          460.0,
        );
        return FittedBox(
          child: SizedBox(
            width: width,
            height: height,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.15,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(26, 14, 26, 14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              HText(
                                s.resultTitle,
                                size: 30,
                                color: won ? HUi.gold : HUi.white,
                              ),
                              const SizedBox(height: 4),
                              HLabel(
                                s.photoFinish == null
                                    ? 'Sunlit Vortex Shelf  ·  ${s.lapText}  ·  '
                                          '${s.ranked ? 'Ranked' : 'Unranked'}'
                                    : 'Photo finish  ·  ${s.photoFinish} s',
                                size: 10,
                              ),
                            ],
                          ),
                        ),
                        Semantics(
                          button: true,
                          label: 'Connection and pace',
                          child: HIconButton(
                            icon: Icons.speed_rounded,
                            size: 38,
                            onTap: () => _stats(context),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Semantics(
                          button: true,
                          label: 'Share your race',
                          child: HIconButton(
                            icon: Icons.ios_share_rounded,
                            size: 38,
                            onTap: () => _card(context, awards),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            flex: 11,
                            child: _Standings(s, mvp: awards?.mvp),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            flex: 10,
                            child: Column(
                              children: [
                                Expanded(flex: 11, child: _Reward(s)),
                                if (awards != null) ...[
                                  const SizedBox(height: 10),
                                  Expanded(
                                    flex: 10,
                                    child: _Highlights(s, awards),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _Actions(
                      s,
                      onAgain: onAgain,
                      onJoinRoom: onJoinRoom,
                      onMenu: onMenu,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Standings extends StatelessWidget {
  const _Standings(this.session, {this.mvp});
  final BattleSession session;
  final int? mvp;

  @override
  Widget build(BuildContext context) {
    final s = session;
    return HSurface(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final i in s.order)
            Flexible(
              child: SizedBox(
                height: 38,
                child: Row(
                  children: [
                    SizedBox(
                      width: 34,
                      child: switch (s.placeOf(i)) {
                        final place? => PlaceMedal(place, size: 23),
                        null => Text(
                          '–',
                          textAlign: TextAlign.center,
                          style: HUi.body(15, color: HUi.mist),
                        ),
                      },
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              s.nameAt(i),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: HUi.body(
                                15,
                                color: i == s.seat ? HUi.teal : HUi.white,
                              ),
                            ),
                          ),
                          if (i == s.seat)
                            Text('  YOU', style: HUi.body(10, color: HUi.teal)),
                          if (i == mvp)
                            Text('  MVP', style: HUi.body(10, color: HUi.gold)),
                        ],
                      ),
                    ),
                    if (s.rematchVotes.contains(i))
                      const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: Icon(
                          Icons.replay_rounded,
                          size: 16,
                          color: HUi.gold,
                          semanticLabel: 'Wants a rematch',
                        ),
                      ),
                    if (s.resultGap(i) case final gap?)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Text(gap, style: HUi.body(11, color: HUi.mist)),
                      ),
                    Text(
                      s.resultTime(i),
                      style: HUi.body(
                        14,
                        color: s.placeOf(i) == null ? HUi.mist : HUi.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Reward extends ConsumerWidget {
  const _Reward(this.session);
  final BattleSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = session;
    final reward = s.raceId.isEmpty
        ? null
        : ref.watch(raceRewardsProvider(s.raceId));
    final saved = reward?.summary;
    return HSurface(
      accent: HUi.lumen,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Center(
        child: saved == null
            ? Row(
                children: [
                  if (reward != null)
                    const Padding(
                      padding: EdgeInsets.only(right: 12),
                      child: SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: HUi.lumen,
                        ),
                      ),
                    ),
                  Expanded(
                    child: Text(switch (reward?.stage) {
                      null => 'This server does not save rewards.',
                      RewardStage.late =>
                        'Saving takes longer than usual. Your Lumens arrive '
                            'later, even if you leave now.',
                      _ => 'Saving your race…',
                    }, style: HUi.body(13, color: HUi.mist)),
                  ),
                ],
              )
            : _Saved(s, saved),
      ),
    );
  }
}

class _Saved extends ConsumerWidget {
  const _Saved(this.session, this.summary);
  final BattleSession session;
  final RaceSummary summary;

  String get _record {
    final time = session.times[session.seat], best = summary.best;
    if (time == null) return 'Finish the race to earn Lumens';
    if (best == null) return 'Your time to beat from now on';
    // Below the shown precision there is no visible gain to announce.
    final gain = best - time;
    return gain >= .0005
        ? 'New personal best, ${gain.toStringAsFixed(3)} s faster'
        : 'Personal best ${best.toStringAsFixed(3)} s';
  }

  static String _news(RaceRating rating) {
    final rank = rating.rank;
    if (rank == null) return 'Placement ${rating.races} of $placementRaces';
    if (rating.promoted) {
      return rating.peak == null ? 'Your first rank' : 'New highest rank';
    }
    if (rating.streak > 1) return '${rating.streak} wins in a row';
    return switch (rank.next) {
      final next? => '${next.from - rating.after} to ${next.label}',
      null => 'The highest rank',
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(descentProgressProvider);
    // The balance on this phone may still be from before the race.
    final total = progress.offlineLumen + summary.balance;
    final ship = ShipSpec.all
        .where(
          (s) =>
              s.unlock == ShipUnlockKind.lumen &&
              !progress.ownedShips.contains(s.id),
        )
        .firstOrNull;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Image.asset('assets/images/lumen_crystal.png', height: 26),
            const SizedBox(width: 8),
            Text('+${summary.lumen}', style: HUi.display(27, color: HUi.lumen)),
            const SizedBox(width: 6),
            Text('Lumens', style: HUi.body(13, color: HUi.lumen)),
            const SizedBox(width: 10),
            // The longest rank next to a large reward still has to fit.
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: switch (summary.rating) {
                  final rating? => _Rating(rating),
                  null => Text(
                    '${summary.wins} ${summary.wins == 1 ? 'win' : 'wins'} in '
                    '${summary.races} ${summary.races == 1 ? 'race' : 'races'}',
                    style: HUi.body(12, color: HUi.mist),
                  ),
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(_record, style: HUi.body(13)),
              ),
            ),
            if (summary.rating case final rating?) ...[
              const SizedBox(width: 10),
              Text(
                _news(rating),
                style: HUi.body(
                  11,
                  color: rating.promoted ? HUi.gold : HUi.mist,
                ),
              ),
            ],
          ],
        ),
        if (ship != null) ...[
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: (total / ship.price).clamp(0.0, 1.0),
              minHeight: 4,
              color: HUi.lumen,
              backgroundColor: Colors.white12,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            total >= ship.price
                ? '${ship.name} is ready to unlock in the garage'
                : '${ship.name}  $total / ${ship.price} Lumens',
            style: HUi.body(11, color: HUi.mist),
          ),
        ],
      ],
    );
  }
}

/// The new rating, what this race did to it and the rank it gives.
class _Rating extends StatelessWidget {
  const _Rating(this.rating);
  final RaceRating rating;

  @override
  Widget build(BuildContext context) {
    final change = rating.after - rating.before, rank = rating.rank;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (rank != null) Text(rank.label, style: HUi.body(15)),
            Text.rich(
              TextSpan(
                text: '${rating.after} points  ',
                children: [
                  TextSpan(
                    text: '${change < 0 ? '−' : '+'}${change.abs()}',
                    style: TextStyle(color: change < 0 ? HUi.coral : HUi.gold),
                  ),
                ],
              ),
              style: HUi.body(rank == null ? 15 : 12),
            ),
          ],
        ),
        if (rank != null) ...[
          const SizedBox(width: 8),
          rating.promoted
              ? _Promotion(from: rating.peak, to: rank)
              : RankEmblem(rank, size: _Promotion.size),
        ],
      ],
    );
  }
}

/// The old badge gives way to the new one, once. It stays inside its place in
/// the results and never covers anything.
class _Promotion extends StatefulWidget {
  const _Promotion({required this.from, required this.to});

  /// The highest rating before.
  final int? from;
  final PilotRank to;
  static const size = 38.0;

  @override
  State<_Promotion> createState() => _PromotionState();
}

class _PromotionState extends State<_Promotion>
    with SingleTickerProviderStateMixin {
  late final _show = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  )..forward();

  @override
  void initState() {
    super.initState();
    HadalAudioEngine.instance.playSfx(HadalSfx.lanternTouch);
  }

  @override
  void dispose() {
    _show.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _show,
    builder: (_, _) {
      final t = _show.value;
      if (t < .3) {
        final gone = Curves.easeIn.transform(t / .3);
        return Opacity(
          opacity: 1 - gone,
          child: Transform.scale(
            scale: 1 - .3 * gone,
            child: switch (widget.from) {
              final from? => RankEmblem(
                PilotRank.of(from),
                size: _Promotion.size,
              ),
              null => const SizedBox.square(dimension: _Promotion.size),
            },
          ),
        );
      }
      final come = ((t - .3) / .35).clamp(0.0, 1.0);
      return Opacity(
        opacity: Curves.easeOut.transform(come),
        child: Transform.scale(
          scale: .6 + .4 * Curves.easeOutBack.transform(come),
          child: RankEmblem(
            widget.to,
            size: _Promotion.size,
            shine: ((t - .6) / .4).clamp(0.0, 1.0),
          ),
        ),
      );
    },
  );
}

class _Highlights extends StatelessWidget {
  const _Highlights(this.session, this.awards);
  final BattleSession session;
  final RaceAwards awards;

  static IconData _icon(RaceAward award) => switch (award) {
    RaceAward.overtaker => Icons.keyboard_double_arrow_up_rounded,
    RaceAward.gunner => Icons.gps_fixed_rounded,
    RaceAward.survivor => Icons.shield_outlined,
    RaceAward.escapist => Icons.waves_rounded,
  };

  Widget _tile(RaceAward award) {
    final s = session;
    final seats = awards.winners[award]!;
    final mine = seats.contains(s.seat);
    final color = mine ? HUi.gold : HUi.white;
    return Expanded(
      child: Row(
        children: [
          Icon(
            _icon(award),
            size: 20,
            color: seats.isEmpty ? HUi.steel : (mine ? HUi.gold : HUi.rim),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  award.label,
                  maxLines: 1,
                  style: HUi.body(10, color: HUi.mist),
                ),
                Text(
                  seats.isEmpty
                      ? 'None'
                      : '${award.score(s.counts![seats.first])}  '
                            '${mine
                                ? 'You'
                                : seats.length > 1
                                ? '${seats.length} pilots'
                                : s.nameAt(seats.first)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: HUi.body(13, color: seats.isEmpty ? HUi.mist : color),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => HSurface(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
    child: Column(
      children: [
        for (final pair in const [
          [RaceAward.overtaker, RaceAward.gunner],
          [RaceAward.survivor, RaceAward.escapist],
        ])
          Expanded(child: Row(children: [for (final a in pair) _tile(a)])),
      ],
    ),
  );
}

class _Actions extends StatelessWidget {
  const _Actions(
    this.session, {
    required this.onAgain,
    required this.onJoinRoom,
    required this.onMenu,
  });
  final BattleSession session;
  final VoidCallback onAgain, onJoinRoom, onMenu;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final open = s.rematchOpen;
    return Row(
      children: [
        if (open) ...[
          Expanded(
            flex: 5,
            child: ChunkyButton(
              label: s.wantsRematch ? 'WAITING FOR RIVALS' : 'REMATCH',
              sublabel:
                  '${s.rematchVotes.length} of ${s.rematchHere.length} ready'
                  '${s.ranked ? '  ·  Unranked' : ''}'
                  '  ·  ${s.rematchSeconds}s',
              icon: s.wantsRematch ? Icons.close_rounded : Icons.replay_rounded,
              tone: s.wantsRematch ? ChunkyTone.teal : ChunkyTone.gold,
              height: 50,
              fontSize: 16,
              onTap: () => s.voteRematch(!s.wantsRematch),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          flex: 4,
          child: ChunkyButton(
            label: s.roomCode.isNotEmpty ? 'NEW ROOM' : 'RACE AGAIN',
            icon: Icons.groups_rounded,
            tone: open ? ChunkyTone.steel : ChunkyTone.gold,
            height: 50,
            fontSize: 15,
            onTap: onAgain,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 3,
          child: ChunkyButton(
            label: 'JOIN ROOM',
            tone: ChunkyTone.steel,
            height: 50,
            fontSize: 14,
            onTap: onJoinRoom,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: ChunkyButton(
            label: 'MENU',
            tone: ChunkyTone.steel,
            height: 50,
            fontSize: 14,
            onTap: onMenu,
          ),
        ),
      ],
    );
  }
}
