import 'package:share_plus/share_plus.dart';
import 'package:hadal/core/app_version.dart';
import 'dart:async';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/multiplayer/domain/pilot_name.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/descent_race_screen.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/multiplayer/data/race_link.dart';
import 'package:hadal/features/multiplayer/data/running_race.dart';
import 'package:hadal/features/multiplayer/data/shelf_account.dart';
import 'package:hadal/features/multiplayer/presentation/race_podium.dart';
import 'package:hadal/features/multiplayer/presentation/race_results.dart';

class ShelfBattleScreen extends ConsumerStatefulWidget {
  const ShelfBattleScreen({
    super.key,
    this.connect,
    this.port = 8787,
    this.back = false,
  });

  /// Straight back to the race that ran when the app was closed.
  final bool back;
  final Future<String?> Function()? connect;
  final int port;
  @override
  ConsumerState<ShelfBattleScreen> createState() => _ShelfBattleScreenState();
}

class _ShelfBattleScreenState extends ConsumerState<ShelfBattleScreen>
    with WidgetsBindingObserver {
  static const mint = Color(0xff89fadd);
  BattleSession? session;
  Timer? refresh;
  final elapsed = Stopwatch();
  bool leaving = false;
  String pilot =
      HadalStorageService.instance.readMap(onlinePilotKey)?['name']
          as String? ??
      '';
  String mode = '';
  bool prompting = false;

  Future<String?> _prompt({bool code = false}) async {
    if (prompting) return null;
    prompting = true;
    var value = code ? '' : pilot;
    String? error;
    try {
      return await showDialog<String>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) {
            void save() {
              final v = code
                  ? value.replaceAll(RegExp(r'\s+'), '').toUpperCase()
                  : value.trim();
              if (code
                  ? !RegExp(r'^[A-Z2-9]{6}$').hasMatch(v)
                  : !validPilotName(v)) {
                update(
                  () => error = code
                      ? 'Enter the six-character code'
                      : 'Use 3–12 letters or digits, _ or -. YOU is reserved.',
                );
                return;
              }
              Navigator.pop(ctx, v);
            }

            return AlertDialog(
              scrollable: true,
              title: Text(code ? 'Join friends' : 'Choose your pilot name'),
              content: TextFormField(
                initialValue: value,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: code
                    ? TextCapitalization.characters
                    : TextCapitalization.none,
                decoration: InputDecoration(
                  labelText: code ? 'Room code' : 'Pilot name',
                  errorText: error,
                  errorMaxLines: 2,
                  helperMaxLines: 3,
                  helperText: code
                      ? 'Ask your host for the code.'
                      : 'Shown to other players. Saved on this device.',
                ),
                onChanged: (v) => value = v,
                onFieldSubmitted: (_) => save(),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('CANCEL'),
                ),
                FilledButton(
                  onPressed: save,
                  child: Text(code ? 'JOIN' : 'SAVE'),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      prompting = false;
    }
  }

  Future<bool> _edit() async {
    final name = await _prompt();
    if (name == null || !mounted || leaving) return false;
    setState(() => pilot = name);
    await HadalStorageService.instance.writeMap(onlinePilotKey, {'name': name});
    return mounted && !leaving;
  }

  Future<void> _choose(String choice) async {
    if (pilot.isEmpty && !(await _edit())) return;
    if (choice == 'join') {
      final code = await _prompt(code: true);
      if (code == null || !mounted || leaving) return;
      choice = code;
    }
    mode = choice;
    await _join();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.back) scheduleMicrotask(() => _join(back: true));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final s = session;
    if (s == null) return;
    final focused = state == AppLifecycleState.resumed;
    s.setActivity(
      focused: focused,
      hidden: !focused && state != AppLifecycleState.inactive,
    );
    _syncRefresh();
    if (focused && mounted) setState(() {});
  }

  final _link = RaceLink();

  void _syncRefresh() {
    final live = session?.stage;
    _link.hold(live == BattleStage.loading || live == BattleStage.racing);
    final state = WidgetsBinding.instance.lifecycleState;
    // Both count seconds on screen.
    if ((live != BattleStage.queued && session?.rematchOpen != true) ||
        (state != null && state != AppLifecycleState.resumed)) {
      refresh?.cancel();
      refresh = null;
      return;
    }
    refresh ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    refresh?.cancel();
    _link.hold(false);
    session?.dispose();
    RunningRace.over();
    super.dispose();
  }

  Future<String?> _account() async {
    final status = await ShelfAccount.instance.connect();
    if (status != ShelfIdentity.guest && status != ShelfIdentity.linked) {
      return null;
    }
    return HadalSupabaseClient
        .instance
        .clientOrNull
        ?.auth
        .currentSession
        ?.accessToken;
  }

  Future<void> _join({bool back = false}) async {
    final old = session;
    if (old != null &&
        old.stage != BattleStage.failed &&
        old.stage != BattleStage.finished) {
      return;
    }
    final s = BattleSession(
      port: widget.port,
      pilotName: pilot,
      invite: mode,
      ship: ref.read(descentProgressProvider).ship,
      returnOnly: back,
    );
    _follow(s);
    try {
      final kept = old != null && await s.continueFrom(old);
      old?.dispose();
      if (kept || !mounted || leaving || session != s) return;
      final token = await (widget.connect ?? _account)();
      if (!mounted || leaving || session != s) return;
      if (s.stage != BattleStage.connecting) return;
      if (token == null) {
        s.fail('Sign-in unavailable. Check your connection or race offline.');
        return;
      }
      await s.join(token);
    } catch (_) {
      s.fail('Could not connect. Please try again.');
    }
  }

  void _follow(BattleSession s) {
    setState(() => session = s);
    s.changed = () {
      if (!mounted || session != s || leaving) return;
      if (s.rematchStarted) {
        final next = BattleSession(
          port: widget.port,
          pilotName: pilot,
          ship: s.ship,
        );
        _follow(next);
        next.enterRematch(s);
        s.dispose();
        return;
      }
      if (s.stage == BattleStage.queued && !elapsed.isRunning) {
        elapsed
          ..reset()
          ..start();
      } else if (s.stage != BattleStage.queued) {
        elapsed.stop();
      }
      if (s.stage == BattleStage.loading) {
        RunningRace.started();
      } else if (s.stage == BattleStage.queued ||
          s.stage == BattleStage.finished ||
          s.stage == BattleStage.failed) {
        RunningRace.over();
      }
      _syncRefresh();
      setState(() {});
    };
  }

  void _exit({bool practice = false}) {
    if (leaving) return;
    if (practice && session?.stage != BattleStage.queued) return;
    leaving = true;
    session?.dispose();
    Navigator.of(context).pop(practice ? true : null);
  }

  @override
  Widget build(BuildContext context) {
    final s = session, stage = s?.stage;
    if (stage == BattleStage.connecting) {
      return BattleLaunch(session: s!, onLeave: _exit);
    }
    if (s != null &&
        (stage == BattleStage.loading || stage == BattleStage.racing)) {
      return Stack(
        fit: StackFit.expand,
        children: [
          DescentRaceScreen(
            key: ObjectKey(s),
            config: RaceConfig(
              seed: s.seed,
              setups: s.roster,
              laps: 1,
              label: 'SHELF BATTLE',
            ),
            preview: true,
            battle: s,
          ),
          if (stage == BattleStage.loading)
            BattleLaunch(session: s, onLeave: _exit),
          if (s.reconnecting)
            const Positioned.fill(
              // The pilot must still be able to leave.
              child: IgnorePointer(
                child: SafeArea(
                  child: Align(
                    alignment: Alignment(0, -.55),
                    child: ColoredBox(
                      color: Color(0xDD021725),
                      child: Padding(
                        padding: EdgeInsets.all(10),
                        child: Text(
                          'Reconnecting…  Controls neutral',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }

    final waiting = stage == BattleStage.queued;
    final busy = waiting || stage == BattleStage.connecting;
    final count = s?.count ?? 0;
    final private = s?.roomCode.isNotEmpty == true;
    final seconds = s?.waitSeconds ?? 0;
    final left = ((count >= 4 ? 5 : 25) - seconds).clamp(0, 25);
    final title = switch (stage) {
      BattleStage.connecting => 'Connecting…',
      BattleStage.queued =>
        private
            ? 'Friends only'
            : count == 1
            ? 'Waiting for a rival'
            : 'Forming the grid',
      BattleStage.failed => s!.nameConflict ? 'Name taken' : 'Race unavailable',
      _ => 'Public race',
    };
    final description = switch (stage) {
      BattleStage.connecting => 'Verifying your pilot and reserving a seat.',
      BattleStage.queued =>
        private
            ? (s!.host
                  ? 'Share your code. Start when your group is ready.'
                  : 'Waiting for the host to start.')
            : count == 1 && s!.regrouped
            ? 'The others left before the start. Looking for new rivals.'
            : count == 1
            ? 'A second pilot is needed. Invite friends using a room from the menu.'
            : 'Auto-start in ${left}s  •  ${s!.votes}/$count voted to start now',
      BattleStage.failed => s!.error,
      _ => 'Find Race groups 2–6 online pilots automatically. No code needed.',
    };
    const actionStyle = TextStyle(color: mint, fontWeight: FontWeight.w700);
    void menu() {
      session?.dispose();
      refresh?.cancel();
      elapsed.stop();
      setState(() {
        session = null;
        mode = '';
      });
    }

    if (stage == BattleStage.finished) {
      return _Water(
        child: RaceEnding(
          key: ObjectKey(s!.times),
          session: s,
          results: RaceResults(
            session: s,
            onAgain: () => _choose(private ? 'create' : ''),
            onJoinRoom: () => _choose('join'),
            onMenu: menu,
          ),
        ),
      );
    }

    return _Water(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: Row(
              children: [
                Expanded(
                  flex: 4,
                  child: Column(
                    children: [
                      const Text(
                        'SUNLIT VORTEX SHELF',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: mint,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                          letterSpacing: 2,
                        ),
                      ),
                      if (waiting && private)
                        RoomInvite(code: s!.roomCode)
                      else ...[
                        const SizedBox(height: 12),
                        // A race that is already waiting keeps its ship.
                        ShipChoice(locked: waiting),
                        const Text(
                          '1 lap  •  Unranked',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xffb6d2dd),
                            fontSize: 12,
                          ),
                        ),
                        if (stage == null)
                          const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Text(
                              'v$appVersion',
                              style: TextStyle(
                                color: Color(0xffa3c6d5),
                                fontSize: 11,
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 28),
                Expanded(
                  flex: 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        BattleTransport.internet
                            ? 'MULTIPLAYER   /   ONLINE'
                            : 'MULTIPLAYER   /   USB TEST',
                        style: TextStyle(
                          color: mint,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.6,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 7),
                      FittedBox(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 31,
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (waiting) ...[
                        Row(
                          children: [
                            for (int i = 0; i < 6; i++)
                              Padding(
                                padding: const EdgeInsets.only(right: 5),
                                child: Icon(
                                  Icons.person_rounded,
                                  size: 20,
                                  color: i < count ? mint : Colors.white24,
                                ),
                              ),
                            Flexible(
                              child: Text(
                                '$count/6  •  ${elapsed.elapsed.inSeconds}s',
                                style: const TextStyle(
                                  color: mint,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                      ],
                      if (waiting && s!.names.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              for (final name in s.names)
                                Text(
                                  name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      if (stage == null)
                        TextButton.icon(
                          onPressed: _edit,
                          icon: const Icon(
                            Icons.edit_rounded,
                            size: 16,
                            color: mint,
                          ),
                          label: Text(
                            pilot.isEmpty ? 'Choose pilot name' : pilot,
                            style: actionStyle,
                          ),
                        ),
                      Text(
                        description,
                        style: const TextStyle(
                          color: Color(0xffc9e4ef),
                          height: 1.35,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (busy)
                        const LinearProgressIndicator(
                          color: mint,
                          minHeight: 2,
                          backgroundColor: Colors.white12,
                        ),
                      FittedBox(
                        child: Row(
                          children: [
                            if (waiting &&
                                count >= 2 &&
                                s!.lobbyEnabled &&
                                (!private || s.host))
                              FilledButton(
                                onPressed: s.startNow,
                                style: FilledButton.styleFrom(
                                  backgroundColor: mint,
                                  foregroundColor: const Color(0xff032132),
                                ),
                                child: Text(
                                  s.voted ? 'UNDO VOTE' : 'START NOW',
                                ),
                              ),
                            if (!busy)
                              FilledButton.icon(
                                onPressed: s?.nameConflict == true
                                    ? () async {
                                        if (await _edit() && mounted) {
                                          await _join();
                                        }
                                      }
                                    : () => _choose(mode),
                                icon: const Icon(Icons.groups_rounded),
                                label: Text(
                                  s?.nameConflict == true
                                      ? 'RENAME & RETRY'
                                      : stage == BattleStage.failed
                                      ? 'RETRY'
                                      : 'FIND RACE',
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: mint,
                                  foregroundColor: const Color(0xff032132),
                                ),
                              ),
                            if (stage == BattleStage.failed)
                              TextButton.icon(
                                onPressed: () => _choose('join'),
                                icon: const Icon(
                                  Icons.key_rounded,
                                  color: mint,
                                  size: 18,
                                ),
                                label: const Text(
                                  'JOIN ROOM',
                                  style: actionStyle,
                                ),
                              ),
                            if (waiting && count == 1)
                              TextButton.icon(
                                onPressed: () => _exit(practice: true),
                                icon: const Icon(Icons.sports_esports_outlined),
                                label: const Text('LEAVE & PRACTICE'),
                                style: TextButton.styleFrom(
                                  foregroundColor: mint,
                                ),
                              ),
                            TextButton(
                              onPressed: stage == BattleStage.failed
                                  ? menu
                                  : _exit,
                              child: Text(
                                busy
                                    ? (private ? 'LEAVE ROOM' : 'CANCEL SEARCH')
                                    : stage == null
                                    ? 'BACK TO DOCK'
                                    : 'MENU',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (stage == null)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'PLAY WITH FRIENDS',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.7,
                            ),
                          ),
                        ),
                      if (stage == null)
                        FittedBox(
                          child: Row(
                            children: [
                              TextButton.icon(
                                onPressed: () => _choose('create'),
                                icon: const Icon(
                                  Icons.add_circle_outline,
                                  color: mint,
                                  size: 18,
                                ),
                                label: const Text(
                                  'CREATE ROOM',
                                  style: actionStyle,
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () => _choose('join'),
                                icon: const Icon(
                                  Icons.key_rounded,
                                  color: mint,
                                  size: 18,
                                ),
                                label: const Text(
                                  'JOIN ROOM',
                                  style: actionStyle,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Water extends StatelessWidget {
  const _Water({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff041623),
    body: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(-.65, -.4),
          radius: 1.2,
          colors: [Color(0xff105976), Color(0xff062538), Color(0xff021421)],
        ),
      ),
      child: SafeArea(child: SizedBox.expand(child: child)),
    ),
  );
}

/// The ship for the next online race, out of those the pilot owns.
class ShipChoice extends ConsumerWidget {
  const ShipChoice({super.key, this.locked = false});
  final bool locked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(descentProgressProvider);
    final owned = [
      for (final s in ShipSpec.all)
        if (progress.ownedShips.contains(s.id)) s,
    ];
    final ship = ShipSpec.of(progress.ship);
    Widget turn(int by, IconData icon, String label) => SizedBox.square(
      dimension: 48,
      child: locked || owned.length < 2
          ? null
          : IconButton(
              tooltip: label,
              icon: Icon(icon, color: const Color(0xff89fadd)),
              onPressed: () => ref
                  .read(descentProgressProvider.notifier)
                  .selectShip(
                    owned[(owned.indexOf(ship) + by) % owned.length].id,
                  ),
            ),
    );
    return Column(
      children: [
        Row(
          children: [
            turn(-1, Icons.chevron_left_rounded, 'Previous ship'),
            Expanded(
              child: Image.asset(
                'assets/images/${ship.sprite}',
                height: 112,
                fit: BoxFit.contain,
              ),
            ),
            turn(1, Icons.chevron_right_rounded, 'Next ship'),
          ],
        ),
        FittedBox(
          child: Text(
            ship.name,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
            ),
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          child: Text(
            'Special: ${ship.special.name}',
            style: HUi.body(12, color: HUi.teal),
          ),
        ),
        const Text(
          'Fair race. Upgrades do not count online',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xffb6d2dd), fontSize: 11),
        ),
      ],
    );
  }
}

class RoomInvite extends StatelessWidget {
  const RoomInvite({super.key, required this.code});
  final String code;

  String get invitation =>
      'Race me in HADAL!\nRoom code: $code\nOpen Multiplayer → Join Room and enter $code before the race starts.';

  Future<void> _action(BuildContext context, bool share) async {
    void notify(String message) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(message),
              duration: const Duration(seconds: 2),
            ),
          );
      }
    }

    if (share) {
      try {
        final box = context.findRenderObject() as RenderBox;
        await SharePlus.instance.share(
          ShareParams(
            text: invitation,
            subject: 'HADAL race invite',
            sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
          ),
        );
        return;
      } catch (_) {
        if (!context.mounted) return;
      }
    }
    try {
      await Clipboard.setData(ClipboardData(text: share ? invitation : code));
      notify(
        share ? 'Sharing unavailable. Invite copied.' : 'Room code copied',
      );
    } catch (_) {
      notify('Could not copy. Show your room code to a friend.');
    }
  }

  @override
  Widget build(BuildContext context) {
    const mint = Color(0xff91ffe8);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 8),
      decoration: BoxDecoration(
        color: const Color(0xff032030),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xff55cbbd)),
      ),
      child: Column(
        children: [
          const Text(
            'ROOM CODE',
            style: TextStyle(
              fontSize: 13,
              letterSpacing: 3,
              fontWeight: FontWeight.w800,
              color: mint,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              code,
              semanticsLabel: code.split('').join(' '),
              style: const TextStyle(
                fontSize: 54,
                fontWeight: FontWeight.w900,
                letterSpacing: 4,
                color: Colors.white,
              ),
            ),
          ),
          const Text(
            'Multiplayer  →  Join Room',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: () => _action(context, false),
                  style: TextButton.styleFrom(foregroundColor: mint),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('COPY'),
                ),
                const SizedBox(width: 6),
                FilledButton.icon(
                  onPressed: () => _action(context, true),
                  style: FilledButton.styleFrom(
                    backgroundColor: mint,
                    foregroundColor: const Color(0xff032030),
                  ),
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: const Text('SHARE'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Opaque until the host starts. Loading the race behind this surface
/// keeps the first gameplay frame and the server-ready handshake intact.
class BattleLaunch extends StatelessWidget {
  const BattleLaunch({super.key, required this.session, required this.onLeave});
  final BattleSession session;
  final VoidCallback onLeave;
  @override
  Widget build(BuildContext context) {
    const ice = Color(0xff95fbe7);
    const small = TextStyle(
      color: ice,
      fontWeight: FontWeight.w800,
      letterSpacing: 2,
      fontSize: 11,
    );
    final connected = session.stage == BattleStage.loading;
    final ready = session.courseReady;
    final title = ready
        ? 'Grid ready'
        : connected
        ? 'Diving in'
        : 'Connecting';
    final note = session.returning || session.returnOnly
        ? 'Returning to your race'
        : ready
        ? 'Waiting for the other pilots'
        : connected
        ? 'Preparing the course'
        : session.waking
        ? 'Starting the race server. This can take a minute'
        : 'Checking your name and reserving a seat';
    return Material(
      color: const Color(0xff02121e),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: .60,
              heightFactor: 1,
              child: Image.asset(
                'assets/images/hadal_logo.jpg',
                fit: BoxFit.cover,
                cacheWidth: 768,
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xff031623),
                  Color(0xff031623),
                  Color(0x00031623),
                ],
                stops: [0, .41, .82],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x77000811),
                  Colors.transparent,
                  Color(0xbb000e1b),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    flex: 6,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: 345,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'HADAL   /   ONLINE BATTLE',
                              style: small,
                            ),
                            const SizedBox(height: 24),
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 42,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -1.3,
                                color: Colors.white,
                              ),
                            ),
                            const Text(
                              'SUNLIT VORTEX SHELF   ·   1 LAP',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                                letterSpacing: 1.6,
                                color: Color(0xffadcddc),
                              ),
                            ),
                            const SizedBox(height: 22),
                            Row(
                              children: [
                                for (var i = 0; i < 3; i++)
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 5),
                                      child: LinearProgressIndicator(
                                        minHeight: 3,
                                        color: ice,
                                        backgroundColor: const Color(
                                          0x333499b4,
                                        ),
                                        value:
                                            i ==
                                                (ready
                                                    ? 2
                                                    : connected
                                                    ? 1
                                                    : 0)
                                            ? null
                                            : i <
                                                  (ready
                                                      ? 2
                                                      : connected
                                                      ? 1
                                                      : 0)
                                            ? 1
                                            : 0,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              note,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (connected)
                              Row(
                                children: [
                                  const Icon(
                                    Icons.keyboard_double_arrow_down_rounded,
                                    color: ice,
                                    size: 21,
                                  ),
                                  Text(
                                    ' YOU   /   ${session.count} PILOTS',
                                    style: small,
                                  ),
                                ],
                              ),
                            TextButton.icon(
                              onPressed: onLeave,
                              icon: const Icon(Icons.close_rounded, size: 17),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                foregroundColor: Colors.white70,
                              ),
                              label: Text(
                                connected ? 'LEAVE ROOM' : 'CANCEL SEARCH',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Spacer(flex: 4),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
