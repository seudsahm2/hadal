import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/app_version.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';
import 'package:hadal/features/multiplayer/data/friends.dart';
import 'package:hadal/features/multiplayer/data/rivals.dart';
import 'package:hadal/features/multiplayer/data/ranked_standing.dart';
import 'package:hadal/features/multiplayer/domain/ranked_rules.dart';
import 'package:hadal/features/multiplayer/presentation/online_page.dart';
import 'package:hadal/features/multiplayer/presentation/pilot_menu.dart';
import 'package:hadal/features/multiplayer/presentation/quick_talk.dart';
import 'package:hadal/features/multiplayer/presentation/rank_emblem.dart';
import 'package:hadal/features/multiplayer/presentation/room_panel.dart';
import 'package:material_ui/material_ui.dart';

/// Before an online race: what to play, then who is waiting. One screen
/// without scrolling on every phone.
class BattleLobby extends StatelessWidget {
  const BattleLobby({
    super.key,
    required this.session,
    required this.pilot,
    required this.waited,
    required this.side,
    required this.onQuick,
    required this.onRanked,
    required this.onPractice,
    required this.onCreate,
    required this.onJoin,
    required this.onProfile,
    required this.onLeaderboards,
    required this.onFriends,
    required this.onInvited,
    required this.onRetry,
    required this.onLeave,
  });

  /// Null until the pilot chooses something.
  final BattleSession? session;
  final String pilot;

  /// How long this pilot has been searching.
  final Duration waited;

  /// The ship to fly, or the code of a private room.
  final Widget side;
  final VoidCallback onQuick,
      onRanked,
      onPractice,
      onCreate,
      onJoin,
      onProfile,
      onLeaderboards,
      onFriends,
      onRetry;
  final VoidCallback onLeave;

  /// This pilot takes the invite of a friend.
  final void Function(String name, String code) onInvited;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final waiting = s?.stage == BattleStage.queued;
    return OnlinePage(
      children: [
        _Header(this, title: _title),
        const SizedBox(height: 10),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 9,
                child: HSurface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(width: 280, child: side),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 12,
                child: s == null
                    ? _Modes(this)
                    : waiting && s.roomCode.isNotEmpty
                    ? RoomPanel(session: s, onLeave: onLeave)
                    : waiting
                    ? _Waiting(this, s)
                    : _Failed(this, s),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String get _title {
    final s = session;
    if (s == null) return 'Multiplayer';
    if (s.stage != BattleStage.queued) {
      return s.nameConflict ? 'Name taken' : 'Race unavailable';
    }
    if (s.roomCode.isNotEmpty) return s.duel ? '1v1 challenge' : 'Friends only';
    return s.count == 1 ? 'Looking for rivals' : 'Forming the grid';
  }
}

class _Header extends ConsumerWidget {
  const _Header(this.lobby, {required this.title});
  final BattleLobby lobby;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Also while this pilot searches, so that friends see who is here.
    final home = friendsOnScreen(context, ref);
    final inRoom =
        lobby.session?.stage == BattleStage.queued &&
        lobby.session!.roomCode.isNotEmpty;
    return _row(
      news:
          home?.asking.isNotEmpty == true ||
          !inRoom && rivalNews(context, ref) > 0,
      inRoom: inRoom,
    );
  }

  Widget _row({required bool news, required bool inRoom}) => Row(
    children: [
      Semantics(
        button: true,
        label: 'Back',
        child: HIconButton(
          icon: Icons.arrow_back_rounded,
          size: 38,
          onTap: lobby.onLeave,
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HText(title, size: 28),
            const SizedBox(height: 4),
            HLabel(
              'Sunlit Vortex Shelf  ·  ${lobby.session?.lapText ?? '1 lap'}'
              '  ·  Fair class'
              '${switch (lobby.session?.ranked) {
                null => '',
                true => '  ·  Ranked',
                false => '  ·  Unranked',
              }}'
              '${BattleTransport.internet ? '' : '  ·  USB test'}',
              size: 10,
            ),
          ],
        ),
      ),
      if (lobby.session case final s?) TalkButton(s),
      if (lobby.session == null || inRoom)
        Semantics(
          button: true,
          label: inRoom ? 'Invite friends' : 'Friends',
          child: Badge(
            isLabelVisible: news,
            backgroundColor: HUi.coral,
            child: HIconButton(
              icon: inRoom
                  ? Icons.person_add_alt_1_rounded
                  : Icons.group_rounded,
              size: 38,
              onTap: lobby.onFriends,
            ),
          ),
        ),
      if (lobby.session == null) ...[
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: 'Leaderboards',
          child: HIconButton(
            icon: Icons.leaderboard_rounded,
            size: 38,
            onTap: lobby.onLeaderboards,
          ),
        ),
        const SizedBox(width: 16),
        Semantics(
          button: true,
          label: 'Pilot profile',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: lobby.onProfile,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    children: [
                      Text(
                        lobby.pilot.isEmpty ? 'Choose pilot name' : lobby.pilot,
                        style: HUi.body(15, color: HUi.teal),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.person_rounded,
                        size: 17,
                        color: HUi.teal,
                      ),
                    ],
                  ),
                  Text('v$appVersion', style: HUi.body(9, color: HUi.mist)),
                ],
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

/// Nothing chosen yet.
class _Modes extends ConsumerWidget {
  const _Modes(this.lobby);
  final BattleLobby lobby;

  Widget _ranked(BuildContext context, WidgetRef ref, double height) {
    final standing = ref.watch(rankedStandingProvider).valueOrNull;
    final open = standing?.open ?? true;
    final rank = open ? standing?.rank : null;
    return ChunkyButton(
      label: 'RANKED',
      sublabel: standing?.label ?? 'Race for points',
      leading: rank == null ? null : RankEmblem(rank, size: 34),
      icon: rank != null
          ? null
          : open
          ? Icons.emoji_events_rounded
          : Icons.lock_rounded,
      tone: open ? ChunkyTone.teal : ChunkyTone.steel,
      height: height,
      fontSize: 17,
      onTap: open
          ? lobby.onRanked
          : () => ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(rankedLater(standing!.missing)),
                  duration: const Duration(seconds: 2),
                ),
              ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        flex: 5,
        child: LayoutBuilder(
          builder: (_, box) => ChunkyButton(
            label: 'QUICK BATTLE',
            sublabel: 'Race 2–6 pilots online',
            icon: Icons.bolt_rounded,
            height: box.maxHeight,
            fontSize: 24,
            onTap: lobby.onQuick,
          ),
        ),
      ),
      const SizedBox(height: 10),
      Expanded(
        flex: 4,
        child: LayoutBuilder(
          builder: (_, box) => Row(
            children: [
              Expanded(child: _ranked(context, ref, box.maxHeight)),
              const SizedBox(width: 10),
              Expanded(
                child: ChunkyButton(
                  label: 'PRACTICE',
                  sublabel: 'No waiting',
                  icon: Icons.sports_esports_rounded,
                  tone: ChunkyTone.steel,
                  height: box.maxHeight,
                  fontSize: 17,
                  onTap: lobby.onPractice,
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      ..._friends(context, ref),
    ],
  );

  /// Private rooms, or the way into the one a friend waits in.
  List<Widget> _friends(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(friendsBusyProvider);
    final invite = friendsOnScreen(
      context,
      ref,
    )?.invites.where((i) => !busy.contains(i.name)).firstOrNull;
    if (invite != null) {
      return [
        HLabel(
          '${invite.name} invites you to a race',
          size: 10,
          color: HUi.gold,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: ChunkyButton(
                label: 'JOIN',
                icon: Icons.sports_score_rounded,
                height: 52,
                fontSize: 14,
                onTap: () => lobby.onInvited(invite.name, invite.code),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ChunkyButton(
                label: 'NOT NOW',
                tone: ChunkyTone.steel,
                height: 52,
                fontSize: 14,
                onTap: () => actOnFriend(context, ref, 'dismiss_invite', {
                  'p_name': invite.name,
                }, (_) => 'Invite put away.'),
              ),
            ),
          ],
        ),
      ];
    }
    return [
      const HLabel('Play with friends', size: 10),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: ChunkyButton(
              label: 'CREATE ROOM',
              icon: Icons.add_rounded,
              tone: ChunkyTone.teal,
              height: 52,
              fontSize: 14,
              onTap: lobby.onCreate,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ChunkyButton(
              label: 'JOIN ROOM',
              icon: Icons.key_rounded,
              tone: ChunkyTone.steel,
              height: 52,
              fontSize: 14,
              onTap: lobby.onJoin,
            ),
          ),
        ],
      ),
    ];
  }
}

String clockText(int seconds) =>
    '${seconds ~/ 60}:${'${seconds % 60}'.padLeft(2, '0')}';

class _Waiting extends StatelessWidget {
  const _Waiting(this.lobby, this.session);
  final BattleLobby lobby;
  final BattleSession session;

  /// What happens next. The host decides it, this only says it.
  String get _next {
    final s = session;
    if (s.reconnecting) return 'Connection lost. Returning to the search…';
    if (s.startsIn case final left?) {
      return left > 0 ? 'Race starts in $left s' : 'Race starts now';
    }
    return s.regrouped
        ? 'The others left before the start'
        : 'Waiting for a second pilot';
  }

  @override
  Widget build(BuildContext context) {
    final s = session;
    final mayStart = s.count >= 2 && s.lobbyEnabled && !s.reconnecting;
    final facts = [
      'Waiting ${clockText(lobby.waited.inSeconds)}',
      // Only what the host has seen lately, never a guess.
      if (s.count == 1 && s.usualWait != null)
        'Usually ${clockText(s.usualWait!.inSeconds)}',
      if (s.lobbyPing case final ms?) '$ms ms',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: HSurface(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (var row = 0; row < 3; row++)
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _Seat(s, row * 2, own: lobby.pilot)),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _Seat(s, row * 2 + 1, own: lobby.pilot),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(_next, textAlign: TextAlign.center, style: HUi.body(16)),
        const SizedBox(height: 2),
        Text(
          facts.join('   ·   '),
          textAlign: TextAlign.center,
          style: HUi.body(12, color: HUi.mist),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            if (mayStart) ...[
              Expanded(
                flex: 5,
                child: ChunkyButton(
                  label: s.voted ? 'UNDO VOTE' : 'START NOW',
                  sublabel: '${s.votes} of ${s.count} agree',
                  height: 56,
                  fontSize: 15,
                  onTap: s.startNow,
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: 6,
              child: ChunkyButton(
                label: 'PRACTICE',
                sublabel: 'The search goes on',
                tone: ChunkyTone.teal,
                height: 56,
                fontSize: 15,
                onTap: lobby.onPractice,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 4,
              child: ChunkyButton(
                label: 'CANCEL',
                tone: ChunkyTone.steel,
                height: 56,
                fontSize: 14,
                onTap: lobby.onLeave,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Seat extends ConsumerWidget {
  const _Seat(this.session, this.index, {required this.own});
  final BattleSession session;
  final int index;
  final String own;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final taken = index < session.count;
    final name = taken ? session.nameAt(index) : 'Open seat';
    final mine = taken && name == own;
    return PilotTap(
      taken && !mine ? name : null,
      child: Row(
        children: [
          Icon(
            taken ? Icons.person_rounded : Icons.person_outline_rounded,
            size: 20,
            color: taken ? HUi.teal : HUi.mist.withValues(alpha: .5),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: PilotLine(
              name: Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: HUi.body(
                        14,
                        color: !taken
                            ? HUi.mist.withValues(alpha: .6)
                            : mine
                            ? HUi.teal
                            : HUi.white,
                      ),
                    ),
                  ),
                  if (mine) Text('  YOU', style: HUi.body(10, color: HUi.teal)),
                ],
              ),
              said: taken
                  ? saidBy(context, ref, session, index, own: mine)
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed(this.lobby, this.session);
  final BattleLobby lobby;
  final BattleSession session;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: HSurface(
          accent: HUi.coral,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Center(
            child: Text(
              session.error,
              textAlign: TextAlign.center,
              style: HUi.body(16),
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      ChunkyButton(
        label: session.nameConflict ? 'RENAME & RETRY' : 'RETRY',
        icon: Icons.refresh_rounded,
        height: 58,
        fontSize: 17,
        onTap: lobby.onRetry,
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: ChunkyButton(
              label: 'JOIN ROOM',
              icon: Icons.key_rounded,
              tone: ChunkyTone.steel,
              height: 50,
              fontSize: 13,
              onTap: lobby.onJoin,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ChunkyButton(
              label: 'PRACTICE',
              icon: Icons.sports_esports_rounded,
              tone: ChunkyTone.steel,
              height: 50,
              fontSize: 13,
              onTap: lobby.onPractice,
            ),
          ),
        ],
      ),
    ],
  );
}

/// A small line in the practice race about the search behind it.
class SearchStatus extends StatefulWidget {
  const SearchStatus(this.session, {super.key});
  final BattleSession session;

  @override
  State<SearchStatus> createState() => _SearchStatusState();
}

class _SearchStatusState extends State<SearchStatus> {
  final _since = Stopwatch()..start();
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final text = switch (s.stage) {
      BattleStage.queued when s.reconnecting =>
        'Connection lost. Returning to the search…',
      BattleStage.queued when s.count > 1 =>
        '${s.count} pilots  ·  race starts in ${s.startsIn ?? 0} s',
      BattleStage.queued =>
        'Searching for rivals  ${clockText(_since.elapsed.inSeconds)}',
      BattleStage.failed => 'Search stopped. Leave practice to try again',
      _ => 'Rivals found',
    };
    return IgnorePointer(
      child: Semantics(
        liveRegion: s.count > 1,
        child: Text(
          text,
          style: HUi.body(
            11,
            color:
                s.stage == BattleStage.queued && s.count > 1 && !s.reconnecting
                ? HUi.gold
                : HUi.white.withValues(alpha: .8),
          ).copyWith(shadows: const [Shadow(blurRadius: 5)]),
        ),
      ),
    );
  }
}
