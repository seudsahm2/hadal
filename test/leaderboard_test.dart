import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/multiplayer/data/leaderboard.dart';
import 'package:hadal/features/multiplayer/data/ranked_standing.dart';
import 'package:hadal/features/multiplayer/presentation/leaderboard_screen.dart';
import 'package:hadal/features/multiplayer/presentation/rank_emblem.dart';
import 'package:hadal/features/multiplayer/presentation/shelf_battle_screen.dart';
import 'package:material_ui/material_ui.dart';

/// 23 pilots as the database sends them, this one in place 15.
Map<String, dynamic> saved(BoardQuery ask, {bool listed = true}) {
  final pages = ask.board == Board.time ? 1 : 3;
  num value(int place) => switch (ask.board) {
    Board.points => 2900 - place * 100,
    Board.time => 39.9 + place / 10,
    _ => 24 - place,
  };
  return {
    'page': ask.page,
    'pages': pages,
    'listed': listed,
    'me': listed && pages > 1
        ? {'place': 15, 'value': value(15), 'page': 2}
        : null,
    'rows': [
      for (
        var i = ask.page * 10 - 9;
        i <= (ask.page == 3 ? 23 : ask.page * 10);
        i++
      )
        {
          'place': i,
          'name': i == 1 ? 'WWWWWWWWWWWW' : 'Pilot$i',
          'value': value(i),
          // One day this app may meet a ship it does not know.
          'ship': ask.board != Board.time
              ? null
              : i == 2
              ? 'unknown'
              : 'leviathan',
          'me': i == 15,
        },
    ],
  };
}

void main() {
  setUpAll(() => HadalStorageService.instance.init());
  var clock = 0;
  setUp(() => TapGate.testClock = () => clock += 1000);
  tearDown(() => TapGate.testClock = null);
  final picture = GlobalKey();
  final asked = <BoardQuery>[];
  setUp(asked.clear);
  final chosen = <String>[];
  setUp(chosen.clear);

  Future<void> open(
    WidgetTester tester,
    Future<Standings?> Function(BoardQuery ask) load, {
    Size size = const Size(780, 360),
    Future<void> Function(bool listed)? list,
    Widget? home,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          leaderboardProvider.overrideWith((ref, ask) {
            asked.add(ask);
            return load(ask);
          }),
          listPilotProvider.overrideWithValue(list ?? (_) async {}),
          rankedStandingProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: RepaintBoundary(
            key: picture,
            child:
                home ??
                Scaffold(
                  backgroundColor: const Color(0xff062538),
                  body: LeaderboardScreen(onPilot: chosen.add),
                ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  // Look at the pictures with HADAL_SHOTS=1.
  Future<void> shot(WidgetTester tester, String name) async {
    if (Platform.environment['HADAL_SHOTS'] != '1') return;
    final box =
        picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await box.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/board-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  testWidgets('Every board fits every phone', (tester) async {
    for (final size in const [
      Size(568, 320),
      Size(780, 360),
      Size(1024, 768),
    ]) {
      final w = size.width.round();
      await open(
        tester,
        (ask) async => Standings.fromJson(saved(ask)),
        size: size,
      );
      expect(find.byType(RankEmblem), findsNWidgets(10));
      expect(find.text('2800'), findsOneWidget);
      expect(find.text('Your place: 15'), findsOneWidget);
      expect(find.text('This week'), findsNothing);
      await shot(tester, 'points-$w');
      for (final board in Board.values.skip(1)) {
        await tap(tester, find.text(board.label));
        expect(
          find.text(board.short(saved(asked.last)['rows'][0]['value'])),
          findsOneWidget,
        );
        await shot(tester, '${board.name}-$w');
      }
      await open(tester, (_) async => const Standings(), size: size);
      await shot(tester, 'empty-$w');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Pages, periods and the way to the own place', (tester) async {
    await open(tester, (ask) async => Standings.fromJson(saved(ask)));
    await tap(tester, find.text('Wins'));
    await tap(tester, find.text('This week'));
    await tap(tester, find.bySemanticsLabel('Next page'));
    expect(asked.last, (board: Board.wins, period: BoardPeriod.week, page: 2));
    expect(find.text('Pilot15'), findsOneWidget);
    await tap(tester, find.bySemanticsLabel('Next page'));
    expect(find.text('Pilot23'), findsOneWidget);
    final before = asked.length;
    await tap(tester, find.bySemanticsLabel('Next page'));
    expect(asked, hasLength(before), reason: 'the last page');
    await tap(tester, find.text('Your place: 15'));
    expect(find.text('Pilot15'), findsOneWidget);

    // Every pilot can be chosen, except oneself.
    await tap(tester, find.text('Pilot15'));
    await tap(tester, find.text('Pilot16'));
    expect(chosen, ['Pilot16']);

    // Another board starts at its top and keeps the week.
    await tap(tester, find.text('Best time'));
    expect(asked.last, (board: Board.time, period: BoardPeriod.week, page: 1));
    expect(find.text('40.00 s'), findsOneWidget);
    expect(find.text(ShipSpec.of(ShipId.leviathan).name), findsNWidgets(9));
    // Points have no week.
    await tap(tester, find.text('Ranked points'));
    expect(asked.last.period, BoardPeriod.all);
  });

  testWidgets('A pilot can hide, and hears when that fails', (tester) async {
    var listed = true, online = false;
    await open(
      tester,
      (ask) async => Standings.fromJson(saved(ask, listed: listed)),
      list: (value) async {
        if (!online) throw TimeoutException('offline');
        listed = value;
      },
    );
    await tap(tester, find.bySemanticsLabel('Hide me'));
    expect(find.textContaining('did not work'), findsOneWidget);
    expect(find.text('You are visible'), findsOneWidget);
    online = true;
    await tap(tester, find.bySemanticsLabel('Hide me'));
    expect(listed, isFalse);
    expect(find.text('You are hidden'), findsOneWidget);
    expect(find.textContaining('Your place'), findsNothing);
    await tap(tester, find.bySemanticsLabel('Show me'));
    expect(find.text('You are visible'), findsOneWidget);
    expect(find.text('Your place: 15'), findsOneWidget);
  });

  testWidgets('Offline, never raced and nobody there', (tester) async {
    var online = false;
    await open(tester, (ask) async {
      if (!online) throw TimeoutException('offline');
      return Standings.fromJson(saved(ask));
    });
    expect(find.textContaining('could not be loaded'), findsOneWidget);
    online = true;
    await tap(tester, find.text('TRY AGAIN'));
    expect(find.text('Pilot2'), findsOneWidget);

    await open(tester, (_) async => null);
    expect(find.textContaining('first Quick Battle'), findsOneWidget);
    expect(find.bySemanticsLabel('Hide me'), findsNothing);

    await open(tester, (_) async => const Standings());
    expect(find.text('No pilot has a rank yet.'), findsOneWidget);
    await tap(tester, find.text('Wins'));
    expect(find.textContaining('Nobody is here yet'), findsOneWidget);
  });

  testWidgets('The lobby opens the leaderboards', (tester) async {
    await open(
      tester,
      (ask) async => Standings.fromJson(saved(ask)),
      home: ShelfBattleScreen(connect: () async => null),
    );
    await tester.tap(find.bySemanticsLabel('Leaderboards'));
    await tester.pumpAndSettle();
    expect(find.byType(LeaderboardScreen), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(LeaderboardScreen), findsNothing);
    expect(find.text('QUICK BATTLE'), findsOneWidget);
  });
}
