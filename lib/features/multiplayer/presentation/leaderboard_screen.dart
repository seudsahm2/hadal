import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/multiplayer/data/leaderboard.dart';
import 'package:hadal/features/multiplayer/domain/pilot_rank.dart';
import 'package:hadal/features/multiplayer/domain/ranked_rules.dart';
import 'package:hadal/features/multiplayer/presentation/online_page.dart';
import 'package:hadal/features/multiplayer/presentation/rank_emblem.dart';
import 'package:material_ui/material_ui.dart';

/// Every pilot against each other, ten lines at a time.
class LeaderboardScreen extends ConsumerStatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  ConsumerState<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends ConsumerState<LeaderboardScreen> {
  BoardQuery ask = (board: Board.points, period: BoardPeriod.all, page: 1);
  bool _hiding = false;

  void _show({Board? board, BoardPeriod? period, int page = 1}) {
    final next = board ?? ask.board;
    setState(
      () => ask = (
        board: next,
        period: next.hasPeriods ? period ?? ask.period : BoardPeriod.all,
        page: page,
      ),
    );
  }

  Future<void> _list(bool listed) async {
    if (_hiding) return;
    _hiding = true;
    var done = true;
    try {
      await ref.read(listPilotProvider)(listed);
    } catch (_) {
      done = false;
    }
    _hiding = false;
    if (!mounted) return;
    ref.invalidate(leaderboardProvider);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            !done
                ? 'That did not work. Check your connection.'
                : listed
                ? 'Other pilots can see you on the leaderboards.'
                : 'You are hidden from every leaderboard.',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final loaded = ref.watch(leaderboardProvider(ask));
    final listed = loaded.valueOrNull?.listed;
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
                  HText('Leaderboards', size: 28),
                  SizedBox(height: 4),
                  HLabel('Quick Battle and Ranked  ·  Everyone', size: 10),
                ],
              ),
            ),
            if (listed != null) ...[
              Text(
                listed ? 'You are visible' : 'You are hidden',
                style: HUi.body(12, color: HUi.mist),
              ),
              const SizedBox(width: 10),
              Semantics(
                button: true,
                label: listed ? 'Hide me' : 'Show me',
                child: HIconButton(
                  icon: listed
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded,
                  size: 38,
                  onTap: () => _list(!listed),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 160,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, b) in Board.values.indexed) ...[
                      if (i > 0) const SizedBox(height: 8),
                      Expanded(
                        child: _Choice(
                          b.label,
                          size: 14,
                          selected: b == ask.board,
                          onTap: () => _show(board: b),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 32,
                      child: ask.board.hasPeriods
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (final (i, p)
                                    in BoardPeriod.values.indexed) ...[
                                  if (i > 0) const SizedBox(width: 8),
                                  Expanded(
                                    child: _Choice(
                                      p.label,
                                      size: 12,
                                      selected: p == ask.period,
                                      onTap: () => _show(period: p),
                                    ),
                                  ),
                                ],
                              ],
                            )
                          : Center(
                              child: Text(
                                'Pilots join after $placementRaces Ranked '
                                'races',
                                style: HUi.body(12, color: HUi.mist),
                              ),
                            ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: loaded.when(
                        skipLoadingOnRefresh: false,
                        data: (s) => s == null
                            ? const _Note(
                                'Fly your first Quick Battle\n'
                                'to see how pilots compare.',
                              )
                            : _Page(
                                ask.board,
                                s,
                                onPage: (page) => _show(page: page),
                              ),
                        loading: () => const Center(
                          child: SizedBox.square(
                            dimension: 26,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: HUi.teal,
                            ),
                          ),
                        ),
                        error: (_, _) => _Note(
                          'The leaderboard could not be loaded.\n'
                          'Check your connection.',
                          onRetry: () =>
                              ref.invalidate(leaderboardProvider(ask)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice(
    this.label, {
    required this.size,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final double size;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: HSurface(
      cut: 8,
      accent: selected ? HUi.teal : HUi.rim,
      selected: selected,
      dim: !selected,
      onTap: selected ? null : onTap,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: HUi.body(size, color: selected ? HUi.white : HUi.mist),
          ),
        ),
      ),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text, {this.onRetry});
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text, textAlign: TextAlign.center, style: HUi.body(15)),
        if (onRetry case final retry?) ...[
          const SizedBox(height: 14),
          SizedBox(
            width: 220,
            child: ChunkyButton(
              label: 'TRY AGAIN',
              tone: ChunkyTone.teal,
              height: 50,
              fontSize: 16,
              onTap: retry,
            ),
          ),
        ],
      ],
    ),
  );
}

class _Page extends StatelessWidget {
  const _Page(this.board, this.standings, {required this.onPage});
  final Board board;
  final Standings standings;
  final void Function(int page) onPage;

  static const _half = 5;

  @override
  Widget build(BuildContext context) {
    final s = standings;
    return Column(
      children: [
        Expanded(
          child: s.rows.isEmpty
              ? _Note(
                  board.hasPeriods
                      ? 'Nobody is here yet.\nThe first race takes the lead.'
                      : 'No pilot has a rank yet.',
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _column(s.rows.take(_half))),
                    const SizedBox(width: 10),
                    Expanded(child: _column(s.rows.skip(_half))),
                  ],
                ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 36,
          child: Row(
            children: [
              Expanded(child: _mine()),
              if (s.pages > 1) ...[
                _turn(
                  Icons.chevron_left_rounded,
                  'Page before',
                  s.page > 1 ? s.page - 1 : null,
                ),
                SizedBox(
                  width: 96,
                  child: Text(
                    '${s.page} of ${s.pages}',
                    textAlign: TextAlign.center,
                    style: HUi.body(13),
                  ),
                ),
                _turn(
                  Icons.chevron_right_rounded,
                  'Next page',
                  s.page < s.pages ? s.page + 1 : null,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Where this pilot stands, on whatever page. A tap goes there.
  Widget _mine() {
    final s = standings, me = s.me;
    if (me == null) {
      return Text(
        s.listed == false
            ? 'You are hidden from the leaderboards.'
            : 'You are not on this board yet.',
        style: HUi.body(12, color: HUi.mist),
      );
    }
    final here = me.page == s.page;
    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        button: !here,
        child: HSurface(
          cut: 8,
          accent: HUi.teal,
          onTap: here ? null : () => onPage(me.page),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: SizedBox(
            height: 36,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Your place: ${me.place}',
                  style: HUi.body(13, color: HUi.teal),
                ),
                const SizedBox(width: 10),
                Text(board.show(me.value), style: HUi.body(12)),
                if (!here) ...[
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.my_location_rounded,
                    size: 15,
                    color: HUi.teal,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _turn(IconData icon, String label, int? page) => Semantics(
    button: true,
    enabled: page != null,
    label: label,
    child: Opacity(
      opacity: page == null ? 0.3 : 1,
      child: IgnorePointer(
        ignoring: page == null,
        child: HIconButton(icon: icon, size: 34, onTap: () => onPage(page!)),
      ),
    ),
  );

  Widget _column(Iterable<StandingRow> rows) => Column(
    children: [
      for (final row in rows)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: _line(row),
          ),
        ),
      // Lines keep their height on a short page.
      for (var i = rows.length; i < _half; i++) const Spacer(),
    ],
  );

  Widget _line(StandingRow row) => HSurface(
    cut: 7,
    accent: row.me ? HUi.teal : HUi.rim,
    selected: row.me,
    dim: !row.me,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Row(
      children: [
        SizedBox(
          width: 38,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${row.place}',
              style: HUi.body(15, color: row.place == 1 ? HUi.gold : HUi.mist),
            ),
          ),
        ),
        if (board == Board.points) ...[
          RankEmblem(PilotRank.of(row.value.toInt()), size: 24),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                row.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: HUi.body(13, color: row.me ? HUi.teal : HUi.white),
              ),
              if (row.ship case final ship?)
                Text(
                  ship.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: HUi.body(9, color: HUi.mist),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(board.short(row.value), style: HUi.body(13)),
      ],
    ),
  );
}
