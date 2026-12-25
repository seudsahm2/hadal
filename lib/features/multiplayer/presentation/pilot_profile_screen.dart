import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/ui/descent_ui_kit.dart' show ordinal;
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/multiplayer/data/pilot_profile.dart';
import 'package:hadal/features/multiplayer/domain/race_awards.dart';
import 'package:hadal/features/multiplayer/domain/ranked_rules.dart';
import 'package:hadal/features/multiplayer/presentation/online_page.dart';
import 'package:hadal/features/multiplayer/presentation/rank_emblem.dart';
import 'package:material_ui/material_ui.dart';

/// What a pilot has done online: rank, numbers and the last races.
class PilotProfileScreen extends ConsumerStatefulWidget {
  const PilotProfileScreen({
    super.key,
    required this.name,
    required this.onRename,
  });
  final String name;

  /// Asks for another name and answers with the one that counts now.
  final Future<String> Function() onRename;

  @override
  ConsumerState<PilotProfileScreen> createState() => _PilotProfileScreenState();
}

class _PilotProfileScreenState extends ConsumerState<PilotProfileScreen> {
  late String name = widget.name;

  Future<void> _rename() async {
    final now = await widget.onRename();
    if (mounted) setState(() => name = now);
  }

  @override
  Widget build(BuildContext context) {
    final loaded = ref.watch(pilotProfileProvider);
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HText(name, size: 28, maxLines: 1),
                  const SizedBox(height: 4),
                  const HLabel('Pilot profile  ·  Online races', size: 10),
                ],
              ),
            ),
            Semantics(
              button: true,
              label: 'Change pilot name',
              child: HIconButton(
                icon: Icons.edit_rounded,
                size: 38,
                onTap: _rename,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: loaded.when(
            skipLoadingOnRefresh: false,
            data: _Record.new,
            loading: () => const Center(
              child: SizedBox.square(
                dimension: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: HUi.teal,
                ),
              ),
            ),
            error: (_, _) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Your races could not be loaded.\nCheck your connection.',
                    textAlign: TextAlign.center,
                    style: HUi.body(15),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: 220,
                    child: ChunkyButton(
                      label: 'TRY AGAIN',
                      tone: ChunkyTone.teal,
                      height: 50,
                      fontSize: 16,
                      onTap: () => ref.invalidate(pilotProfileProvider),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Record extends StatelessWidget {
  const _Record(this.profile);
  final PilotProfile profile;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(flex: 8, child: _Standing(profile)),
      const SizedBox(width: 14),
      Expanded(
        flex: 14,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 9, child: _Numbers(profile)),
            const SizedBox(height: 10),
            Expanded(flex: 11, child: _Recent(profile.recent)),
          ],
        ),
      ),
    ],
  );
}

/// The rank and the ship flown most.
class _Standing extends StatelessWidget {
  const _Standing(this.profile);
  final PilotProfile profile;

  @override
  Widget build(BuildContext context) {
    final rating = profile.rating, rank = rating?.rank, ship = profile.ship;
    return HSurface(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        children: [
          Row(
            children: [
              if (rank != null)
                RankEmblem(rank, size: 54)
              else
                const Icon(
                  Icons.emoji_events_rounded,
                  size: 40,
                  color: HUi.mist,
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: HText(rank?.label ?? 'No rank yet', size: 19),
                    ),
                    const SizedBox(height: 3),
                    Text(switch (rating) {
                      null => 'Race Ranked to earn one',
                      ProfileRating(rank: null) =>
                        'Placement ${rating.races} of $placementRaces',
                      _ => '${rating.now} points',
                    }, style: HUi.body(12, color: HUi.teal)),
                    if (rating?.peak case final peak?)
                      Text(
                        'Highest: $peak points',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: HUi.body(11, color: HUi.mist),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (rating != null && rating.streak > 1)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${rating.streak} ranked wins in a row',
                style: HUi.body(12, color: HUi.gold),
              ),
            ),
          const SizedBox(height: 6),
          Expanded(
            child: ship == null
                ? Center(
                    child: Text(
                      'Your most flown ship\nappears here',
                      textAlign: TextAlign.center,
                      style: HUi.body(12, color: HUi.mist),
                    ),
                  )
                : Image.asset(
                    'assets/images/${ship.sprite}',
                    fit: BoxFit.contain,
                  ),
          ),
          if (ship != null) ...[
            const SizedBox(height: 4),
            const HLabel('Most flown', size: 9),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(ship.name, style: HUi.body(14)),
            ),
          ],
        ],
      ),
    );
  }
}

class _Numbers extends StatelessWidget {
  const _Numbers(this.profile);
  final PilotProfile profile;

  @override
  Widget build(BuildContext context) {
    final p = profile, c = p.counts;
    final rows = [
      [
        ('Races', '${p.races}'),
        ('Wins', '${p.wins}'),
        (
          'Win rate',
          p.races == 0 ? '–' : '${(100 * p.wins / p.races).round()}%',
        ),
        ('Best time', p.best == null ? '–' : '${p.best!.toStringAsFixed(2)} s'),
      ],
      [
        (RaceAward.overtaker.label, '${c.passes}'),
        ('Hits landed', '${c.hits}'),
        ('Hits taken', '${c.taken}'),
        ('Escapes', '${c.escapes}'),
      ],
    ];
    return HSurface(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        children: [
          for (final row in rows)
            Expanded(
              child: Row(
                children: [
                  for (final (label, value) in row)
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          children: [
                            Text(value, style: HUi.body(18)),
                            HLabel(label, size: 9),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Days as the pilot counts them, by the calendar of the phone.
String raceDay(DateTime at, DateTime now) {
  final then = at.toLocal();
  final days = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(then.year, then.month, then.day)).inDays;
  return switch (days) {
    // A phone whose clock is behind sees a race from tomorrow.
    <= 0 => 'Today',
    1 => 'Yesterday',
    _ => '$days days ago',
  };
}

class _Recent extends StatelessWidget {
  const _Recent(this.races);
  final List<PastRace> races;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return HSurface(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: races.isEmpty
          ? Center(
              child: Text(
                'Your last races appear here after a Quick Battle.',
                style: HUi.body(13, color: HUi.mist),
              ),
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final race in races)
                  Flexible(
                    child: SizedBox(
                      height: 30,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(width: 420, child: _line(race, now)),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _line(PastRace race, DateTime now) {
    final points = race.points;
    return Row(
      children: [
        SizedBox(
          width: 46,
          child: Text(
            race.place == null ? '–' : ordinal(race.place!).toLowerCase(),
            style: HUi.body(
              14,
              color: race.place == 1
                  ? HUi.gold
                  : race.place == null
                  ? HUi.mist
                  : HUi.white,
            ),
          ),
        ),
        SizedBox(width: 104, child: Text(race.modeLabel, style: HUi.body(12))),
        Expanded(
          child: Text(
            raceDay(race.at, now),
            style: HUi.body(12, color: HUi.mist),
          ),
        ),
        if (points != null)
          SizedBox(
            width: 50,
            child: Text(
              points > 0 ? '+$points' : '$points',
              textAlign: TextAlign.right,
              style: HUi.body(12, color: points < 0 ? HUi.coral : HUi.lumen),
            ),
          ),
        SizedBox(
          width: 96,
          child: Text(
            race.time != null
                ? '${race.time!.toStringAsFixed(2)} s'
                : race.forfeit
                ? 'Left the race'
                : 'Not finished',
            textAlign: TextAlign.right,
            style: HUi.body(
              12,
              color: race.time == null ? HUi.mist : HUi.white,
            ),
          ),
        ),
      ],
    );
  }
}
