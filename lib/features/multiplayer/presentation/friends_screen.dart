import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/multiplayer/data/friends.dart';
import 'package:hadal/features/multiplayer/data/rivals.dart';
import 'package:hadal/features/multiplayer/domain/pilot_name.dart';
import 'package:hadal/features/multiplayer/domain/pilot_rank.dart';
import 'package:hadal/features/multiplayer/presentation/online_page.dart';
import 'package:hadal/features/multiplayer/presentation/pilot_menu.dart';
import 'package:hadal/features/multiplayer/presentation/rank_emblem.dart';
import 'package:material_ui/material_ui.dart';

enum _List {
  friends('Friends'),
  requests('Requests'),
  rivals('Rivals'),
  recent('Recent pilots'),
  blocked('Blocked');

  const _List(this.label);
  final String label;
}

/// Friends, requests, marked rivals, recent and blocked pilots.
class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({
    super.key,
    required this.onInvite,
    required this.onCompare,
  });

  /// Race with this friend.
  final void Function(String name) onInvite;
  final void Function(String name) onCompare;

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  _List list = _List.friends;
  int page = 1;

  Future<void> _add() async {
    final said = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(
        ask: (name) => ref.read(friendsProvider.notifier).act('ask_friend', {
          'p_name': name,
        }),
        closed: (text) {
          if (mounted) tellPilot(context, text);
        },
      ),
    );
    if (said != null && mounted) tellPilot(context, said);
  }

  Future<void> _drop(String name, String said) =>
      actOnFriend(context, ref, 'drop_friend', {'p_name': name}, (_) => said);

  Future<void> _answer(String name, bool yes) => actOnFriend(
    context,
    ref,
    'answer_friend',
    {'p_name': name, 'p_yes': yes},
    (answer) =>
        answer == 'declined' ? 'Request removed.' : askedText(name, answer),
  );

  Widget _button(IconData icon, String label, VoidCallback onTap) => Semantics(
    button: true,
    label: label,
    child: HIconButton(icon: icon, size: 32, onTap: onTap),
  );

  Widget _moreButton(String name, {bool friend = false}) => _button(
    Icons.more_horiz_rounded,
    'More about $name',
    () => openPilotMenu(
      context,
      ref,
      name,
      onCompare: friend ? () => widget.onCompare(name) : null,
    ),
  );

  /// Everybody who is marked now. The scores follow, or are missing without a
  /// connection.
  List<Rival> _rivals(FriendsHome home) {
    final known = ref.watch(rivalsProvider).valueOrNull?.all ?? const [];
    final names = {for (final r in known) r.name};
    return [
      for (final r in known)
        if (home.rivals.contains(r.name)) r,
      for (final name in home.rivals)
        if (!names.contains(name)) Rival(name, races: null),
    ];
  }

  void _show(_List l) {
    setState(() {
      list = l;
      page = 1;
    });
    if (l != _List.rivals) return;
    if (ref.read(rivalsProvider).hasError) ref.invalidate(rivalsProvider);
    unawaited(ref.read(rivalsProvider.notifier).look());
  }

  List<_Row> _rows(FriendsHome home) => switch (list) {
    _List.friends => [
      for (final f in home.friends)
        _Row(
          f.name,
          detail: f.now.label,
          accent: switch (f.now) {
            Presence.here => HUi.lumen,
            Presence.racing => HUi.gold,
            Presence.away => HUi.mist,
          },
          points: f.points,
          buttons: [
            _button(
              Icons.sports_score_rounded,
              'Invite ${f.name}',
              () => widget.onInvite(f.name),
            ),
            _moreButton(f.name, friend: true),
          ],
        ),
    ],
    _List.requests => [
      for (final name in home.asking)
        _Row(
          name,
          detail: 'Asks to be friends',
          accent: HUi.lumen,
          buttons: [
            _button(
              Icons.check_rounded,
              'Accept $name',
              () => _answer(name, true),
            ),
            _button(
              Icons.close_rounded,
              'Decline $name',
              () => _answer(name, false),
            ),
            _moreButton(name),
          ],
        ),
      for (final name in home.waiting)
        _Row(
          name,
          detail: 'Waiting for an answer',
          buttons: [
            _button(
              Icons.close_rounded,
              'Take back the request to $name',
              () => _drop(name, 'Request taken back.'),
            ),
          ],
        ),
    ],
    _List.rivals => [
      for (final r in _rivals(home))
        _Row(
          r.name,
          detail: switch (r) {
            Rival(:final beaten?) =>
              'Beat your best time: ${beaten.toStringAsFixed(2)} s',
            Rival(races: null) => 'Your rival',
            Rival(races: 0) => 'No race together yet',
            _ =>
              'You ${r.me}  ·  Them ${r.them}  ·  '
                  '${r.races == 1 ? '1 race' : '${r.races} races'}',
          },
          accent: r.beaten == null ? HUi.mist : HUi.gold,
          buttons: [
            _button(
              Icons.compare_arrows_rounded,
              'Side by side with ${r.name}',
              () => widget.onCompare(r.name),
            ),
            _moreButton(r.name),
          ],
        ),
    ],
    _List.recent => [
      for (final name in home.recent)
        _Row(
          name,
          detail: 'Raced you lately',
          buttons: [
            _button(
              Icons.person_add_alt_1_rounded,
              'Ask $name',
              () => askFriend(context, ref, name),
            ),
            _moreButton(name),
          ],
        ),
    ],
    _List.blocked => [
      for (final name in home.blocked)
        _Row(
          name,
          detail: 'Blocked',
          buttons: [
            _button(
              Icons.lock_open_rounded,
              'Unblock $name',
              () => blockPilot(context, ref, name, false),
            ),
          ],
        ),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final loaded = ref.watch(friendsProvider);
    final home = loaded.valueOrNull;
    ref.listen(rivalsProvider, (_, next) {
      if (list == _List.rivals && next.hasValue) {
        unawaited(ref.read(rivalsProvider.notifier).look());
      }
    });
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
                  HText('Friends', size: 28),
                  SizedBox(height: 4),
                  HLabel('Race together', size: 10),
                ],
              ),
            ),
            if (home?.named == true)
              SizedBox(
                width: 170,
                child: ChunkyButton(
                  label: 'ADD FRIEND',
                  icon: Icons.person_add_alt_1_rounded,
                  tone: ChunkyTone.teal,
                  height: 42,
                  fontSize: 13,
                  onTap: _add,
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: loaded.hasError && home == null
              ? OnlineNote(
                  'Your friends could not be loaded.\nCheck your connection.',
                  onRetry: () => ref.invalidate(friendsProvider),
                )
              : home == null
              ? const OnlineWait()
              : !home.named
              ? OnlineNote(askedText('', null))
              : _lists(home),
        ),
      ],
    );
  }

  static const _perPage = 8;

  Widget _lists(FriendsHome home) {
    final news = rivalNews(context, ref);
    final rows = _rows(home);
    final pages = rows.isEmpty ? 1 : (rows.length + _perPage - 1) ~/ _perPage;
    // The list may have become shorter meanwhile.
    final now = page.clamp(1, pages);
    final shown = rows.skip((now - 1) * _perPage).take(_perPage).toList();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 160,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, l) in _List.values.indexed) ...[
                if (i > 0) const SizedBox(height: 8),
                Expanded(
                  child: OnlineChoice(
                    switch (l) {
                      _List.friends when home.friends.isNotEmpty =>
                        '${l.label}  ${home.friends.length}',
                      _List.requests when home.asking.isNotEmpty =>
                        '${l.label}  ${home.asking.length}',
                      _List.rivals when news > 0 => '${l.label}  $news',
                      _ => l.label,
                    },
                    size: 14,
                    selected: l == list,
                    onTap: () => _show(l),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: rows.isEmpty
              ? OnlineNote(switch (list) {
                  _List.friends =>
                    'No friends yet.\nAdd one by pilot name, or look at '
                        'recent pilots.',
                  _List.requests => 'No open requests.',
                  _List.rivals =>
                    'No rivals yet.\nMark a pilot in the menu beside their '
                        'name, and hear when they beat your best time.',
                  _List.recent => 'Pilots you race appear here.',
                  _List.blocked => 'You have not blocked anybody.',
                })
              : Column(
                  children: [
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final i in const [0, 1]) ...[
                            if (i > 0) const SizedBox(width: 10),
                            Expanded(child: _column(shown.skip(i * 4).take(4))),
                          ],
                        ],
                      ),
                    ),
                    if (pages > 1)
                      SizedBox(
                        height: 40,
                        child: Align(
                          alignment: Alignment.bottomRight,
                          child: OnlinePager(
                            now,
                            pages,
                            onPage: (p) => setState(() => page = p),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _column(Iterable<_Row> rows) => Column(
    children: [
      for (final row in rows)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: row,
          ),
        ),
      for (var i = rows.length; i < 4; i++) const Spacer(),
    ],
  );
}

class _Row extends ConsumerWidget {
  const _Row(
    this.name, {
    required this.detail,
    required this.buttons,
    this.accent = HUi.mist,
    this.points,
  });
  final String name, detail;
  final List<Widget> buttons;
  final Color accent;
  final int? points;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(friendsBusyProvider).contains(name);
    return IgnorePointer(
      ignoring: busy,
      child: Opacity(opacity: busy ? .5 : 1, child: _surface(busy)),
    );
  }

  Widget _surface(bool busy) => HSurface(
    cut: 8,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Row(
      children: [
        if (points case final points?) ...[
          RankEmblem(PilotRank.of(points), size: 28),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(name, style: HUi.body(15)),
              ),
              Text(
                busy ? 'One moment…' : detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: HUi.body(10, color: accent),
              ),
            ],
          ),
        ),
        for (final b in buttons) ...[const SizedBox(width: 6), b],
      ],
    ),
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.ask, required this.closed});
  final Future<String?> Function(String name) ask;

  /// Told the answer when the pilot did not wait for it here.
  final void Function(String text) closed;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  String name = '';
  String? error;
  bool sending = false;

  /// Stays open until the answer is there, so a wrong name can be corrected.
  Future<void> _send() async {
    if (sending) return;
    final wanted = name.trim();
    if (!validPilotName(wanted)) {
      return setState(() => error = 'That is not a pilot name');
    }
    setState(() {
      sending = true;
      error = null;
    });
    var sent = false;
    String said;
    try {
      final answer = await widget.ask(wanted);
      sent = answer == 'sent' || answer == 'friends';
      said = askedText(wanted, answer);
    } catch (_) {
      said = offlineText;
    }
    if (!mounted) return widget.closed(said);
    if (sent) return Navigator.pop(context, said);
    setState(() {
      sending = false;
      error = said;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Add a friend'),
    content: TextField(
      autofocus: true,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        labelText: 'Pilot name',
        errorText: error,
        errorMaxLines: 2,
        helperText: 'Exactly as it is written in the game.',
      ),
      onChanged: (v) => name = v,
      onSubmitted: (_) => _send(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('CANCEL'),
      ),
      FilledButton(
        onPressed: sending ? null : _send,
        child: Text(sending ? 'SENDING…' : 'ASK'),
      ),
    ],
  );
}
