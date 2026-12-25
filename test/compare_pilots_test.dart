import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/multiplayer/data/leaderboard.dart';
import 'package:hadal/features/multiplayer/data/pilot_comparison.dart';
import 'package:hadal/features/multiplayer/data/pilot_profile.dart';
import 'package:hadal/features/multiplayer/data/ranked_standing.dart';
import 'package:hadal/features/multiplayer/presentation/compare_pilots_screen.dart';
import 'package:hadal/features/multiplayer/presentation/online_page.dart';
import 'package:hadal/features/multiplayer/presentation/rank_emblem.dart';
import 'package:hadal/features/multiplayer/presentation/shelf_battle_screen.dart';
import 'package:material_ui/material_ui.dart';

/// One pilot as the database sends them.
Map<String, dynamic> pilot(
  String? name, {
  int races = 1000,
  int wins = 505,
  double? best = 39.904,
  String? ship = 'leviathan',
  int? points = 2204,
  Map<String, dynamic>? world = const {'place': 7, 'of': 240},
}) => {
  'name': name,
  'races': races,
  'finished': races,
  'wins': wins,
  'best': best,
  'passes': 5210,
  'hits': 10433,
  'taken': 8921,
  'breaches': 310,
  'escapes': 412,
  'ship': ship,
  'rating': points == null
      ? null
      : {'now': points, 'races': 23, 'peak': points + 5, 'streak': 2},
  'world': world,
};

Map<String, dynamic> newcomer(String? name) => {
  ...pilot(name, races: 0, wins: 0, best: null, ship: null, points: null),
  'world': null,
  for (final k in ['passes', 'hits', 'taken', 'breaches', 'escapes']) k: 0,
};

PilotComparison pair(
  Map<String, dynamic> me,
  Map<String, dynamic> them, [
  Map<String, int> together = const {'races': 12, 'me': 8, 'them': 3},
]) => PilotComparison.fromJson({'me': me, 'them': them, 'together': together});

void _nothing() {}

void main() {
  setUpAll(() => HadalStorageService.instance.init());
  var clock = 0;
  setUp(() => TapGate.testClock = () => clock += 1000);
  tearDown(() => TapGate.testClock = null);
  final picture = GlobalKey();

  Future<void> open(
    WidgetTester tester,
    Future<PilotComparison?> Function(String name) load, {
    Size size = const Size(780, 360),
    Widget? home,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pilotComparisonProvider.overrideWith((ref, name) => load(name)),
          leaderboardProvider.overrideWith(
            (ref, ask) async => const Standings(
              rows: [StandingRow(place: 1, name: 'KELP', value: 2300)],
            ),
          ),
          rankedStandingProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: RepaintBoundary(
            key: picture,
            child:
                home ??
                const Scaffold(
                  backgroundColor: Color(0xff062538),
                  body: ComparePilotsScreen(
                    name: 'WWWWWWWWWWWW',
                    onChallenge: _nothing,
                  ),
                ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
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
      File('build/pair-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Color? colorOf(WidgetTester tester, String text, {int at = 0}) =>
      tester.widgetList<Text>(find.text(text)).elementAt(at).style?.color;

  testWidgets('Every pair fits every phone', (tester) async {
    for (final size in const [
      Size(568, 320),
      Size(780, 360),
      Size(1024, 768),
    ]) {
      final w = size.width.round();
      await open(
        tester,
        (name) async => pair(
          pilot('NAUTILUS_123', points: 1534, world: {'place': 180, 'of': 240}),
          pilot(name, wins: 499, best: 39.8, ship: 'viper'),
        ),
        size: size,
      );
      expect(find.byType(RankEmblem), findsNWidgets(2));
      expect(find.text('World No. 180 of 240'), findsOneWidget);
      expect(find.text('Top 100  ·  No. 7'), findsOneWidget);
      expect(find.text('You ahead 8  ·  WWWWWWWWWWWW ahead 3'), findsOneWidget);
      await shot(tester, 'full-$w');
      await open(
        tester,
        (name) async =>
            pair(newcomer(null), pilot(name), {'races': 0, 'me': 0, 'them': 0}),
        size: size,
      );
      expect(find.text('You'), findsOneWidget);
      expect(find.text('NO RANK YET'), findsOneWidget);
      expect(find.text('–'), findsNWidgets(2));
      // Both cards look alike, whatever is missing on one.
      final page = tester.getCenter(find.byType(OnlinePage));
      final left = tester.getCenter(find.text('NO RANK YET').first);
      final right = tester.getCenter(find.byType(RankEmblem));
      expect(
        page.dx - left.dx,
        moreOrLessEquals(right.dx - page.dx, epsilon: 1),
      );
      expect(find.textContaining('not raced each other'), findsOneWidget);
      await shot(tester, 'new-$w');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('The better number stands out, equal ones do not', (
    tester,
  ) async {
    await open(
      tester,
      (name) async => pair(
        pilot('ME', races: 900, wins: 450, best: 39.901),
        pilot(name, wins: 502, best: 39.899),
      ),
    );
    // More races are not better, more wins are.
    expect(colorOf(tester, '1000'), HUi.white);
    expect(colorOf(tester, '502'), HUi.gold);
    expect(colorOf(tester, '450'), HUi.white);
    // Both read 50% and 39.90 s.
    for (final text in ['50%', '39.90 s']) {
      expect(find.text(text), findsNWidgets(2));
      expect(colorOf(tester, text), HUi.white);
      expect(colorOf(tester, text, at: 1), HUi.white);
    }
    // The shorter time wins, and any time beats none.
    await open(
      tester,
      (name) async => pair(pilot('ME', best: 41), pilot(name, best: 40)),
    );
    expect(colorOf(tester, '40.00 s'), HUi.gold);
    expect(colorOf(tester, '41.00 s'), HUi.white);
    await open(
      tester,
      (name) async => pair(pilot('ME', best: 41), pilot(name, best: null)),
    );
    expect(colorOf(tester, '41.00 s'), HUi.gold);
  });

  testWidgets('Offline, then a pilot who went away', (tester) async {
    var asked = 0;
    await open(tester, (_) async {
      if (++asked == 1) throw TimeoutException('offline');
      return null;
    });
    expect(find.textContaining('could not be loaded'), findsOneWidget);
    await tester.tap(find.text('TRY AGAIN'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('not on the leaderboards'), findsOneWidget);
    expect(find.text('TRY AGAIN'), findsNothing);
  });

  testWidgets('A pilot on the leaderboard opens the pair', (tester) async {
    final names = <String>[];
    await open(tester, (name) async {
      names.add(name);
      return pair(pilot('ME'), pilot(name));
    }, home: ShelfBattleScreen(connect: () async => null));
    await tester.tap(find.bySemanticsLabel('Leaderboards'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('KELP'));
    await tester.pumpAndSettle();
    expect(names, ['KELP']);
    expect(find.text('SIDE BY SIDE'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    expect(find.text('LEADERBOARDS'), findsOneWidget);
  });

  test('The top 100 means something only among more', () {
    expect(const WorldPlace(1, 100).top100, isFalse);
    expect(const WorldPlace(100, 101).top100, isTrue);
    expect(const WorldPlace(101, 101).top100, isFalse);
  });

  test('A database without world places is no problem', () {
    final old = pilot('ME')..remove('world');
    expect(PilotProfile.fromJson({...old, 'recent': []}).world, isNull);
  });
}
