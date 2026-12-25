import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/data/online_rules.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/descent_race_screen.dart';
import 'package:hadal/features/descent/ui/race_factory.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/ranked_standing.dart';
import 'package:hadal/features/multiplayer/presentation/battle_lobby.dart';
import 'package:hadal/features/multiplayer/presentation/rank_emblem.dart';
import 'package:hadal/features/multiplayer/presentation/shelf_battle_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../server/local_battle.dart';
import '../server/seat_tickets.dart';
import 'support/online.dart' show until;

class _Search extends BattleSession {
  _Search({
    int pilots = 1,
    String room = '',
    bool host = false,
    int laps = 1,
    bool duel = false,
    List<int> ready = const [],
    List<int> away = const [],
    bool go = false,
    bool ranked = false,
    int wait = 0,
    int? usual,
  }) : super(pilotName: 'Diver') {
    receivePacket({
      'type': 'queued',
      'count': pilots,
      'names': [
        'Diver',
        'MARLIN',
        'NAUTILUS_123',
        'KELP',
        'RAY',
        'ORCA_77',
      ].take(pilots).toList(),
      if (room.isNotEmpty) ...{
        'room': room,
        'host': host ? 0 : 1,
        'you': 0,
        'laps': laps,
        'duel': duel,
        'ready': ready,
        'away': away,
        'go': go,
        'resume': 'key',
      } else ...{
        'wait': wait,
        'votes': 1,
        'voted': false,
        'usual': ?usual,
        if (ranked) 'ranked': 1,
      },
    });
    lobbyEnabled = true;
  }

  void start() => receivePacket({
    'type': 'start',
    'v': 1,
    'hz': 60,
    'seat': 1,
    'size': 2,
    'seed': 5,
    'names': ['MARLIN', 'Diver'],
    'ships': ['rov7', 'shadowRay'],
    'dnf': 1,
    'combat': 1,
  });
}

/// Remembers what the pilot asked for.
class _Told extends _Search {
  _Told({required super.host})
    : super(pilots: 2, room: 'W8M2X7', ready: host ? [1] : [], go: host);
  final told = <Map<String, Object>>[];
  @override
  void setReady(bool value) => told.add({'ready': value});
  @override
  void chooseLaps(int value) => told.add({'laps': value});
  @override
  void chooseDuel(bool value) => told.add({'duel': value});
  @override
  void startNow() => told.add({'start': true});
}

void main() {
  setUpAll(OnlineRules.accept);
  setUpAll(() => HadalStorageService.instance.init());
  var now = 0;
  setUp(() => TapGate.testClock = () => now += 1000);
  tearDown(() => TapGate.testClock = null);
  final picture = GlobalKey();

  Future<dynamic> open(
    WidgetTester tester, [
    BattleSession? session,
    Size size = const Size(780, 360),
    RankedStanding? standing,
  ]) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The key of the picture would keep the last screen alive.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          rankedStandingProvider.overrideWith((ref) async => standing),
        ],
        child: MaterialApp(
          home: RepaintBoundary(
            key: picture,
            child: ShelfBattleScreen(connect: () async => null),
          ),
        ),
      ),
    );
    final dynamic state = tester.state(find.byType(ShelfBattleScreen));
    state.pilot = 'Diver';
    if (session != null) state.follow(session);
    tester.element(find.byType(ShelfBattleScreen)).markNeedsBuild();
    await tester.pump();
    return state;
  }

  // Look at the pictures with HADAL_SHOTS=1.
  Future<void> shot(WidgetTester tester, String name) async {
    if (Platform.environment['HADAL_SHOTS'] != '1') return;
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pump();
    final box =
        picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await box.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/lobby-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  const sizes = [Size(568, 320), Size(780, 360), Size(1024, 768)];

  testWidgets('Every state of the lobby fits every phone', (tester) async {
    for (final size in sizes) {
      final w = size.width.round();
      await open(tester, null, size);
      expect(find.text('QUICK BATTLE'), findsOneWidget);
      expect(find.text('PRACTICE'), findsOneWidget);
      expect(find.textContaining('FAIR CLASS'), findsOneWidget);
      await shot(tester, 'idle-$w');

      await open(tester, _Search(usual: 95000), size);
      expect(find.text('LOOKING FOR RIVALS'), findsOneWidget);
      expect(find.text('Waiting for a second pilot'), findsOneWidget);
      expect(find.textContaining('Usually 1:35'), findsOneWidget);
      expect(find.text('START NOW'), findsNothing);
      expect(find.text('Open seat'), findsNWidgets(5));
      await shot(tester, 'alone-$w');

      await open(tester, _Search(pilots: 6, wait: 2000), size);
      expect(find.text('Race starts in 3 s'), findsOneWidget);
      expect(find.text('START NOW'), findsOneWidget);
      expect(find.text('1 OF 6 AGREE'), findsOneWidget);
      // Nobody searches any more, so a usual wait says nothing.
      expect(find.textContaining('Usually'), findsNothing);
      await shot(tester, 'six-$w');

      const room = 'W8M2X7';
      await open(tester, _Search(room: room, host: true, duel: true), size);
      expect(find.text('1V1 CHALLENGE'), findsOneWidget);
      expect(find.text('Send the code to your rival'), findsOneWidget);
      expect(find.text('Open seat'), findsOneWidget);
      await shot(tester, 'duel-$w');

      final group = _Search(
        pilots: 6,
        room: room,
        host: true,
        laps: 3,
        ready: [1, 2, 4],
        away: [3],
      );
      await open(tester, group, size);
      expect(find.textContaining('3 LAPS  ·'), findsOneWidget);
      expect(find.text('Waiting for 2 pilots'), findsOneWidget);
      expect(find.text('READY'), findsNWidgets(3));
      expect(find.text('AWAY'), findsOneWidget);
      expect(find.text('START RACE'), findsOneWidget);
      expect(find.text('LEAVE ROOM'), findsOneWidget);
      await shot(tester, 'room-$w');

      await open(tester, _Search(pilots: 2, room: room), size);
      expect(find.text('START RACE'), findsNothing);
      expect(
        find.text('Press READY if you agree with the race'),
        findsOneWidget,
      );
      await shot(tester, 'guest-$w');
      await open(
        tester,
        _Search(pilots: 2, room: room, ready: [0], go: true),
        size,
      );
      expect(find.text('Waiting for MARLIN to start'), findsOneWidget);
      expect(find.text('NOT READY'), findsOneWidget);

      final lost = _Search()
        ..fail(
          'You left several races before the start. '
          'Search again in 3 minutes.',
        );
      await open(tester, lost, size);
      expect(find.text('RETRY'), findsOneWidget);
      await shot(tester, 'failed-$w');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Ranked says what it needs and opens when it is earned', (
    tester,
  ) async {
    for (final size in sizes) {
      final w = size.width.round();
      // Unknown, so the host decides.
      await open(tester, null, size);
      await tester.pump();
      expect(find.text('RACE FOR POINTS'), findsOneWidget);

      const newcomer = RankedStanding(finished: 1);
      final dynamic locked = await open(tester, null, size, newcomer);
      await tester.pump();
      expect(find.text('2 BATTLES LEFT'), findsOneWidget);
      await shot(tester, 'locked-$w');
      await tester.tap(find.text('RANKED'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(locked.session, isNull);
      expect(
        find.text('Finish 2 more Quick Battles to open Ranked'),
        findsOneWidget,
      );

      const known = RankedStanding(finished: 3, rating: 1027, races: 2);
      final dynamic state = await open(tester, null, size, known);
      await tester.pump();
      expect(find.text('PLACEMENT 2 OF 5'), findsOneWidget);
      await shot(tester, 'ranked-$w');
      await tester.tap(find.text('RANKED'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(state.session.wantsRanked, isTrue);
      expect(state.session.invite, isEmpty);

      for (final (points, label) in [
        (1043, '1043 POINTS'),
        (1534, '1534 POINTS'),
      ]) {
        final placed = RankedStanding(finished: 3, rating: points, races: 5);
        await open(tester, null, size, placed);
        await tester.pump();
        expect(find.text(label), findsOneWidget);
        expect(find.byType(RankEmblem), findsOneWidget);
        await shot(tester, 'rank-$points-$w');
      }

      await open(tester, _Search(ranked: true), size);
      expect(find.textContaining('·  RANKED'), findsOneWidget);
      await open(tester, _Search(), size);
      expect(find.textContaining('·  UNRANKED'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Only the host can change the race in a room', (tester) async {
    final sent = <String, List<Map<String, Object>>>{};
    for (final host in [true, false]) {
      final s = _Told(host: host);
      sent['$host'] = s.told;
      await open(tester, s);
      for (final option in ['3 LAPS', '1V1']) {
        await tester.tap(find.text(option), warnIfMissed: false);
      }
      await tester.tap(find.text(host ? 'START RACE' : 'READY'));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(sent['true'], [
      {'laps': 3},
      {'duel': true},
      {'start': true},
    ]);
    expect(sent['false'], [
      {'ready': true},
    ]);
  });

  testWidgets('An online race ends the practice in front of it', (
    tester,
  ) async {
    final search = _Search();
    await open(tester, search);
    await tester.tap(find.text('PRACTICE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    DescentRaceScreen race() =>
        tester.widget<DescentRaceScreen>(find.byType(DescentRaceScreen));
    expect(race().battle, isNull);
    expect(race().config.label, 'PRACTICE');
    expect(search.stage, BattleStage.queued);
    expect(find.textContaining('Searching for rivals'), findsOneWidget);
    // Someone joins while the pilot practises.
    search.receivePacket({
      'type': 'queued',
      'count': 2,
      'names': ['Diver', 'MARLIN'],
      'wait': 20000,
    });
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('2 pilots  ·  race starts in'), findsOneWidget);
    // A question on top must not keep the pilot from the race either.
    showDialog<void>(
      context: tester.element(find.byType(DescentRaceScreen)),
      builder: (_) => const AlertDialog(content: Text('on top')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('on top'), findsOneWidget);
    search.start();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('on top'), findsNothing);
    expect(race().battle, search);
    expect(find.byType(BattleLaunch), findsOneWidget);
    // The button shows the special of the own ship, not of the first seat.
    expect(find.text('ACOUSTIC GHOST'), findsOneWidget);
    expect(find.text('MAG-WINCH SLINGSHOT'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Practice without a search returns to the lobby', (tester) async {
    await open(tester);
    await tester.tap(find.text('PRACTICE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(DescentRaceScreen), findsOneWidget);
    expect(find.byType(SearchStatus), findsNothing);
    Navigator.of(tester.element(find.byType(DescentRaceScreen))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(DescentRaceScreen), findsNothing);
    expect(find.text('QUICK BATTLE'), findsOneWidget);
  });

  test('practice flies what an online race flies', () {
    final p = const DescentProgress().copyWith(ship: ShipId.mako);
    for (var i = 0; i < 40; i++) {
      final race = RaceFactory.practice(p);
      expect(race.laps, 1);
      expect(race.setups, hasLength(4));
      final me = race.setups.singleWhere((s) => s.isHuman);
      expect(me.loadout!.ship.id, ShipId.mako);
      for (final s in race.setups) {
        final fair = ShipLoadout.fair(s.loadout!.ship);
        expect(s.loadout!.cruiseMul, fair.cruiseMul);
        expect(s.loadout!.levels, everyElement(0));
      }
    }
  });

  test('the host tells the usual wait only from recent races', () async {
    HttpOverrides.global = null;
    final host = LocalRaceHost.authenticated(SeatTickets((id) async => id));
    await host.start(manual: true);
    addTearDown(host.stop);
    void steps(int count) {
      for (var i = 0; i < count; i++) {
        host.step();
      }
    }

    var pilots = 0;
    Future<BattleSession> search() async {
      final s = BattleSession(port: host.port);
      addTearDown(s.dispose);
      await s.join('pilot-${pilots++}');
      await until(() => s.stage == BattleStage.queued && s.lobbyPing != null);
      return s;
    }

    // The second pilot comes later every time.
    for (final seconds in [2, 10, 20]) {
      final first = await search();
      expect(first.usualWait, isNull, reason: 'before $seconds s');
      steps(seconds * 60);
      final second = await search();
      steps(25 * 60);
      await until(
        () => [first, second].every((s) => s.stage == BattleStage.loading),
      );
      first.dispose();
      second.dispose();
      await until(() => host.raceTicks.isEmpty);
    }
    // The first pilot waits 25 seconds at most once somebody else is there.
    final now = await search();
    expect(now.usualWait!.inSeconds, inInclusiveRange(25, 26));
    now.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    steps(31 * 60 * 60);
    expect((await search()).usualWait, isNull);
  });
}
