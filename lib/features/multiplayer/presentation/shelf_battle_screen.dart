import 'package:share_plus/share_plus.dart';
import 'package:hadal/core/app_version.dart';
import 'dart:async';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/multiplayer/domain/pilot_name.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/descent_race_screen.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/multiplayer/data/race_link.dart';
import 'package:hadal/features/multiplayer/data/shelf_account.dart';

class ShelfBattleScreen extends StatefulWidget {
  const ShelfBattleScreen({super.key, this.connect, this.port = 8787});
  final Future<String?> Function()? connect;
  final int port;
  @override
  State<ShelfBattleScreen> createState() => _ShelfBattleScreenState();
}

class _ShelfBattleScreenState extends State<ShelfBattleScreen>
    with WidgetsBindingObserver {
  static const mint = Color(0xff89fadd);
  BattleSession? session;
  Timer? refresh;
  final elapsed = Stopwatch();
  bool leaving = false;
  static const profileKey = 'online_pilot';
  String pilot =
      HadalStorageService.instance.readMap(profileKey)?['name'] as String? ??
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
    await HadalStorageService.instance.writeMap(profileKey, {'name': name});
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
    if (state == AppLifecycleState.detached) s.dispose();
    _syncRefresh();
    if (focused && mounted) setState(() {});
  }

  final _link = RaceLink();

  void _syncRefresh() {
    final live = session?.stage;
    _link.hold(live == BattleStage.loading || live == BattleStage.racing);
    final state = WidgetsBinding.instance.lifecycleState;
    if (session?.stage != BattleStage.queued ||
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

  Future<void> _join() async {
    final old = session;
    if (old != null &&
        old.stage != BattleStage.failed &&
        old.stage != BattleStage.finished) {
      return;
    }
    old?.dispose();
    final s = BattleSession(port: widget.port, pilotName: pilot, invite: mode);
    setState(() => session = s);
    s.changed = () {
      if (!mounted || session != s || leaving) return;
      if (s.stage == BattleStage.queued && !elapsed.isRunning) {
        elapsed
          ..reset()
          ..start();
      } else if (s.stage != BattleStage.queued) {
        elapsed.stop();
      }
      _syncRefresh();
      setState(() {});
    };
    try {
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
              child: AbsorbPointer(
                child: SafeArea(
                  child: Align(
                    alignment: Alignment(0, -.55),
                    child: ColoredBox(
                      color: Color(0xDD021725),
                      child: Padding(
                        padding: EdgeInsets.all(10),
                        child: Text('Reconnecting…  Controls neutral',
                            style: TextStyle(color: Colors.white, fontSize: 14, decoration: TextDecoration.none)),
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
    final finished = stage == BattleStage.finished;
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
      BattleStage.finished => s!.resultTitle,
      _ => 'Public race',
    };
    final description = switch (stage) {
      BattleStage.connecting => 'Verifying your pilot and reserving a seat.',
      BattleStage.queued =>
        private
            ? (s!.host
                  ? 'Share your code. Start when your group is ready.'
                  : 'Waiting for the host to start.')
            : count == 1
            ? 'A second pilot is needed. Invite friends using a room from the menu.'
            : 'Auto-start in ${left}s  •  ${s!.votes}/$count voted to start now',
      BattleStage.failed => s!.error,
      BattleStage.finished => 'Official race results  •  Unranked',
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

    return Scaffold(
      backgroundColor: const Color(0xff041623),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-.65, -.4),
            radius: 1.2,
            colors: [Color(0xff105976), Color(0xff062538), Color(0xff021421)],
          ),
        ),
        child: SafeArea(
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
                          else if (!finished) ...[
                            const SizedBox(height: 12),
                            Image.asset(
                              'assets/images/${ShipSpec.all.first.sprite}',
                              height: 125,
                              fit: BoxFit.contain,
                            ),
                            const Text(
                              'ROV-7   /   1 LAP',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 2,
                              ),
                            ),
                            const Text(
                              'Equal equipment  •  Unranked',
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
                          ] else
                            for (final i in s!.order)
                              Padding(
                                padding: const EdgeInsets.only(top: 7),
                                child: Row(
                                  children: [
                                    Text(
                                      '${s.placeOf(i) ?? '–'}   ',
                                      style: const TextStyle(
                                        color: Colors.white60,
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        i == s.seat
                                            ? 'YOU · ${s.nameAt(i)}'
                                            : s.nameAt(i),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: i == s.seat
                                              ? mint
                                              : Colors.white,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      s.resultTime(i),
                                      style: const TextStyle(
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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
                          if (finished)
                            TextButton.icon(
                              icon: const Icon(
                                Icons.speed_rounded,
                                color: mint,
                              ),
                              label: const Text(
                                'RACE STATS',
                                style: actionStyle,
                              ),
                              onPressed: () => showDialog<void>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  scrollable: true,
                                  title: const Text('Race performance'),
                                  content: Text(s!.metrics.report(s.seed)),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      child: const Text('CLOSE'),
                                    ),
                                  ],
                                ),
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
                                        : () => _choose(
                                            finished && private
                                                ? 'create'
                                                : mode,
                                          ),
                                    icon: const Icon(Icons.groups_rounded),
                                    label: Text(
                                      s?.nameConflict == true
                                          ? 'RENAME & RETRY'
                                          : finished && private
                                          ? 'NEW ROOM'
                                          : finished
                                          ? 'RACE AGAIN'
                                          : stage == BattleStage.failed
                                          ? 'RETRY'
                                          : 'FIND RACE',
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: mint,
                                      foregroundColor: const Color(0xff032132),
                                    ),
                                  ),
                                if (finished || stage == BattleStage.failed)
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
                                    icon: const Icon(
                                      Icons.sports_esports_outlined,
                                    ),
                                    label: const Text('LEAVE & PRACTICE'),
                                    style: TextButton.styleFrom(
                                      foregroundColor: mint,
                                    ),
                                  ),
                                TextButton(
                                  onPressed:
                                      finished || stage == BattleStage.failed
                                      ? menu
                                      : _exit,
                                  child: Text(
                                    busy
                                        ? (private
                                              ? 'LEAVE ROOM'
                                              : 'CANCEL SEARCH')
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
        ),
      ),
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
    final note = ready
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
