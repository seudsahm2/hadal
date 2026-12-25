import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/data/online_rules.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/descent/progress/save_sync.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/race_rewards.dart';
import 'package:hadal/features/multiplayer/domain/quick_message.dart';
import 'package:hadal/features/multiplayer/domain/race_awards.dart';
import 'package:hadal/features/multiplayer/presentation/rank_emblem.dart';
import 'package:hadal/features/multiplayer/presentation/race_podium.dart';
import 'package:hadal/features/multiplayer/presentation/shelf_battle_screen.dart';
import 'package:hadal/features/multiplayer/presentation/victory_card.dart';
import 'package:material_ui/material_ui.dart';

class _Sync extends SaveSync {
  int calls = 0;
  @override
  SaveState build() => const SaveState(SaveStatus.saved);
  @override
  Future<void> sync() async => calls++;
}

/// A finished session as the host leaves it.
class _Finished extends BattleSession {
  _Finished({
    required int pilots,
    this.here = const [],
    this.wants = const [],
  }) {
    stage = BattleStage.finished;
    count = pilots;
    seat = 1;
    raceId = 'race';
    names = ['MARLIN', 'DIVER', 'ORCA_77', 'NAUTILUS_123', 'KELP', 'RAY'];
    order = [for (var i = 0; i < pilots; i++) i];
    times = [
      41,
      41,
      41.0001,
      42.5,
      null,
      null,
    ].take(pilots).map((t) => t?.toDouble()).toList();
    forfeits.add(5);
    counts = [
      for (var i = 0; i < pilots; i++)
        RaceCounts(
          passes: i,
          hits: 6 - i,
          taken: 3,
          breaches: i.isEven ? 1 : 0,
        ),
    ];
  }
  final List<int> here, wants;
  final sent = <bool>[];
  Map<int, QuickMessage> said = const {};
  @override
  bool get maySay => said.isNotEmpty;
  @override
  QuickMessage? saidBy(int i) => said[i];
  @override
  List<int> get rematchHere => here;
  @override
  List<int> get rematchVotes => wants;
  @override
  int get rematchSeconds => 21;
  @override
  void voteRematch(bool want) => sent.add(want);
}

void main() {
  setUpAll(OnlineRules.accept);
  setUpAll(() => HadalStorageService.instance.init());
  var now = 0;
  setUp(() => TapGate.testClock = () => now += 1000);
  tearDown(() => TapGate.testClock = null);

  final picture = GlobalKey();
  Future<_Sync> open(
    WidgetTester tester,
    BattleSession session, {
    LoadRaceSummary? load,
    Size size = const Size(780, 360),
    bool podium = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sync = _Sync();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          raceSummaryProvider.overrideWithValue(load ?? (_) async => null),
          saveSyncProvider.overrideWith(() => sync),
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
    state.session = session;
    tester.element(find.byType(ShelfBattleScreen)).markNeedsBuild();
    await tester.pump();
    if (!podium && find.byType(RacePodium).evaluate().isNotEmpty) {
      await tester.tap(find.byType(RacePodium));
      await tester.pump();
    }
    return sync;
  }

  // Look at the picture with HADAL_SHOTS=1.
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
      File(
        'build/results-$name.png',
      ).writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  const summary = RaceSummary(
    lumen: 60,
    balance: 480,
    races: 7,
    wins: 1,
    best: 41.42,
  );

  testWidgets('Lumens appear only once the race is saved', (tester) async {
    var calls = 0;
    final sync = await open(
      tester,
      _Finished(pilots: 6, here: [0, 1, 2], wants: [2]),
      load: (id) async {
        expect(id, 'race');
        return switch (calls++) {
          0 => null,
          1 => throw const SocketException('lost'),
          _ => summary,
        };
      },
    );
    expect(find.text('Saving your race…'), findsOneWidget);
    expect(find.text('Lumens'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1100));
    expect(sync.calls, 0);
    expect(find.text('+60'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump();
    expect(find.text('+60'), findsOneWidget);
    expect(find.text('New personal best, 0.420 s faster'), findsOneWidget);
    expect(find.text('1 win in 7 races'), findsOneWidget);
    expect(sync.calls, 1);
    await shot(tester, 'saved');
    // Nothing keeps asking.
    await tester.pump(const Duration(minutes: 1));
    expect(calls, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A ranked race shows the new points', (tester) async {
    RaceRating race(
      int before,
      int after,
      int races, [
      int? peak,
      int streak = 0,
    ]) => RaceRating(
      before: before,
      after: after,
      races: races,
      peak: peak,
      streak: streak,
    );
    for (final (rating, change, rank, news) in [
      (race(1000, 1027, 1), '1027 points  +27', null, 'Placement 1 of 5'),
      (race(1027, 1010, 2), '1010 points  −17', null, 'Placement 2 of 5'),
      (race(1010, 1036, 5), '1036 points  +26', 'Trench', 'Your first rank'),
      (
        race(1030, 1041, 9, 1036),
        '1041 points  +11',
        'Abyss',
        'New highest rank',
      ),
      // Been there before.
      (
        race(1030, 1041, 9, 1060, 1),
        '1041 points  +11',
        'Abyss',
        '119 to Kraken',
      ),
      (race(1041, 1038, 9, 1060), '1038 points  −3', 'Trench', '2 to Abyss'),
      (
        race(1541, 1552, 90, 1600, 4),
        '1552 points  +11',
        'Ocean Sovereign',
        '4 wins in a row',
      ),
      (
        race(1390, 1401, 40, 1450),
        '1401 points  +11',
        'Hadal Elite',
        '119 to Ocean Sovereign',
      ),
      (
        race(1541, 1530, 90, 1600),
        '1530 points  −11',
        'Ocean Sovereign',
        'The highest rank',
      ),
    ]) {
      for (final size in const [Size(568, 320), Size(780, 360)]) {
        await tester.pumpWidget(const SizedBox());
        final session = _Finished(pilots: 6, here: [0, 1, 2])..ranked = true;
        await open(
          tester,
          session,
          size: size,
          load: (_) async => RaceSummary(
            lumen: 460,
            balance: 480,
            races: 7,
            wins: 1,
            rating: rating,
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        expect(find.textContaining('·  RANKED'), findsOneWidget);
        expect(find.text(change), findsOneWidget);
        expect(find.text(news), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        expect(
          find.byType(RankEmblem),
          rank == null ? findsNothing : findsOneWidget,
        );
        if (rank != null) {
          expect(find.text(rank), findsOneWidget);
          final shown = tester.widget<RankEmblem>(find.byType(RankEmblem));
          expect(shown.rank.label, rank);
        }
        // The same rivals arrange that race, so it is not for points.
        expect(find.textContaining('UNRANKED'), findsOneWidget);
        await shot(tester, 'ranked-${rating.after}-${size.width.round()}');
        expect(tester.takeException(), isNull);
      }
    }
  });

  test('a summary of an older or unranked race has no rating', () {
    const json = {'lumen': 1, 'balance': 1, 'races': 1, 'wins': 0};
    expect(RaceSummary.fromJson(json).rating, isNull);
    expect(RaceSummary.fromJson({...json, 'rating': null}).rating, isNull);
    final rated = RaceSummary.fromJson({
      ...json,
      'rating': {
        'before': 1000,
        'after': 973,
        'races': 6,
        'peak': 1004,
        'streak': 0,
      },
    }).rating!;
    expect([rated.before, rated.after, rated.races], [1000, 973, 6]);
    expect([rated.peak, rated.streak], [1004, 0]);
  });

  testWidgets('A long outage is explained and still ends well', (tester) async {
    RaceSummary? saved;
    await open(tester, _Finished(pilots: 2), load: (_) async => saved);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.textContaining('even if you leave now'), findsOneWidget);
    saved = summary;
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    expect(find.text('+60'), findsOneWidget);
  });

  testWidgets('Leaving the results stops the questions', (tester) async {
    var calls = 0;
    await open(
      tester,
      _Finished(pilots: 2),
      load: (_) async {
        calls++;
        return null;
      },
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(calls, 1);
    await tester.tap(find.text('MENU'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(minutes: 2));
    expect(calls, 1);
    expect(find.text('QUICK BATTLE'), findsOneWidget);
  });

  testWidgets('Ties, lost pilots and titles read correctly', (tester) async {
    for (final size in const [
      Size(640, 320),
      Size(780, 360),
      Size(1024, 768),
    ]) {
      await open(tester, _Finished(pilots: 6), size: size);
      expect(find.text('JOINT VICTORY'), findsOneWidget);
      expect(
        tester
            .widgetList<PlaceMedal>(find.byType(PlaceMedal))
            .map((m) => m.place),
        [1, 1, 3, 4],
      );
      expect(find.text('41.0000 s'), findsNWidgets(2));
      expect(find.text('41.0001 s'), findsOneWidget);
      expect(find.text('DNF'), findsOneWidget);
      expect(find.text('FORFEIT'), findsOneWidget);
      // Seats 4 and 5 did not finish, so the best finisher has 3 overtakes.
      expect(find.text('3  NAUTILUS_123'), findsOneWidget);
      expect(find.text('None'), findsOneWidget);
      expect(find.byType(Scrollable), findsNothing);
      expect(tester.takeException(), isNull);
      await shot(tester, 'six-${size.width.toInt()}');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('The podium comes first and never holds anyone up', (
    tester,
  ) async {
    var calls = 0;
    for (final size in const [
      Size(640, 320),
      Size(780, 360),
      Size(1024, 768),
    ]) {
      await open(
        tester,
        _Finished(pilots: 6),
        size: size,
        podium: true,
        load: (_) async {
          calls++;
          return summary;
        },
      );
      await tester.pump(const Duration(milliseconds: 1400));
      expect(find.byType(RacePodium), findsOneWidget);
      // Both winners stand on a first step, third place on its own.
      expect(
        tester
            .widgetList<PlaceMedal>(find.byType(PlaceMedal))
            .map((m) => m.place),
        [1, 1, 3],
      );
      expect(find.text('+0.0001 s'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await shot(tester, 'podium-${size.width.toInt()}');
      expect(calls, 1, reason: 'the reward is fetched meanwhile');
      await tester.pump(RaceEnding.shown);
      await tester.pump();
      expect(find.byType(RacePodium), findsNothing);
      expect(find.text('+60'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      calls = 0;
    }
    // Leaving during the podium leaves no timer behind.
    await open(tester, _Finished(pilots: 2), podium: true);
    expect(find.byType(RacePodium), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    // Nobody else finished: straight to the results.
    final alone = _Finished(pilots: 2)..times = [null, 41.0];
    await open(tester, alone, podium: true);
    expect(find.byType(RacePodium), findsNothing);
    expect(find.text('MENU'), findsOneWidget);
  });

  test('Gaps and photo finishes are exact', () {
    final s = _Finished(pilots: 4)..times = [41.5, 41.4702, 44.0, null];
    expect(
      [for (var i = 0; i < 4; i++) s.resultGap(i)],
      ['+0.030 s', null, '+2.530 s', null],
    );
    expect(s.photoFinish, '0.030');
    s.times = [41.0, 41.05];
    expect(s.photoFinish, isNull, reason: 'more than one ship length');
    s.times = [41.0, 41.0, 41.01];
    expect(s.photoFinish, isNull, reason: 'a tie is a joint victory');
    s.times = [41.0, 41.00002];
    expect((s.photoFinish, s.resultGap(1)), ('0.00002', '+0.00002 s'));
    s.times = [null, 41.0];
    expect((s.photoFinish, s.resultGap(1)), (null, null));
  });

  testWidgets('An older host leaves out what it does not know', (tester) async {
    await open(
      tester,
      _Finished(pilots: 2)
        ..raceId = ''
        ..counts = null,
    );
    expect(find.text('This server does not save rewards.'), findsOneWidget);
    expect(find.text('Overtakes'), findsNothing);
    expect(find.text('REMATCH'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Messages fit between six pilots, and a pilot has a menu', (
    tester,
  ) async {
    for (final size in const [
      Size(568, 320),
      Size(780, 360),
      Size(1024, 768),
    ]) {
      final session = _Finished(pilots: 6, here: [0, 1, 2, 3, 4], wants: [2])
        ..said = {for (var i = 0; i < 5; i++) i: QuickMessage.values[i + 3]};
      await open(tester, session, size: size);
      expect(find.text('That was close'), findsOneWidget);
      // The time of a silent pilot stays.
      expect(find.text(session.resultTime(5)), findsOneWidget);
      expect(find.text('NAUTILUS_123'), findsWidgets);
      await shot(tester, 'talk-${size.width.round()}');
      expect(tester.takeException(), isNull);
    }
    expect(find.bySemanticsLabel('Quick messages'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^More about DIVER')), findsNothing);
    await tester.tap(find.bySemanticsLabel(RegExp('^More about MARLIN')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('REPORT'), findsOneWidget);
  });

  testWidgets('The rematch button votes and takes the vote back', (
    tester,
  ) async {
    final asks = _Finished(pilots: 3, here: [0, 1, 2], wants: [2]);
    await open(tester, asks);
    expect(find.text('1 OF 3 READY  ·  21S'), findsOneWidget);
    expect(find.byIcon(Icons.replay_rounded), findsNWidgets(2));
    await tester.tap(find.text('REMATCH'));
    expect(asks.sent, [true]);
    final waits = _Finished(pilots: 2, here: [0, 1], wants: [1]);
    await open(tester, waits);
    await tester.tap(find.text('WAITING FOR RIVALS'));
    expect(waits.sent, [false]);
    await open(tester, _Finished(pilots: 2, here: [1]));
    expect(find.text('REMATCH'), findsNothing);
  });

  testWidgets('Private and public results open Join Room directly', (
    tester,
  ) async {
    final s = _Finished(pilots: 3);
    await open(tester, s, size: const Size(640, 320));
    for (final private in [true, false]) {
      s.roomCode = private ? 'M8K2X7' : '';
      tester.element(find.byType(ShelfBattleScreen)).markNeedsBuild();
      await tester.pump();
      expect(find.text(private ? 'NEW ROOM' : 'RACE AGAIN'), findsOneWidget);
      await tester.tap(find.text('JOIN ROOM'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Join friends'), findsOneWidget);
      Navigator.of(tester.element(find.byType(TextFormField))).pop();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('The shared picture names nobody else', (tester) async {
    await open(tester, _Finished(pilots: 6));
    await tester.tap(find.byIcon(Icons.ios_share_rounded));
    await tester.pump(const Duration(seconds: 1));
    final card = find.byType(VictoryCard);
    // The panel fits the picture, with the same margin on both sides.
    final panel = tester.getRect(find.byType(RibbonPanel));
    final picture = tester.getRect(card);
    expect(picture.left - panel.left, closeTo(panel.right - picture.right, 1));
    expect(picture.left - panel.left, lessThan(24));
    expect(find.descendant(of: card, matching: find.text('DIVER')), findsOne);
    expect(
      find.descendant(of: card, matching: find.textContaining('MARLIN')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}
