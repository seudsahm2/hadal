import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/data/online_rules.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/multiplayer/data/pilot_profile.dart';
import 'package:hadal/features/multiplayer/data/ranked_standing.dart';
import 'package:hadal/features/multiplayer/domain/pilot_rank.dart';
import 'package:hadal/features/multiplayer/presentation/pilot_profile_screen.dart';
import 'package:hadal/features/multiplayer/presentation/rank_emblem.dart';
import 'package:hadal/features/multiplayer/presentation/shelf_battle_screen.dart';
import 'package:material_ui/material_ui.dart';

// As the database sends it, with wide numbers.
Map<String, dynamic> saved({int ranked = 23, int now = 1534}) => {
  'races': 1240,
  'finished': 1190,
  'wins': 1003,
  'best': 39.904,
  'passes': 5210,
  'hits': 10433,
  'taken': 8921,
  'breaches': 310,
  'escapes': 412,
  'ship': 'leviathan',
  'rating': {
    'now': now,
    'races': ranked,
    'peak': ranked < 5 ? null : now + 20,
    'streak': 12,
  },
  'recent': [
    for (final (mode, status, place, time, points) in [
      ('ranked', 'finished', 1, 45.678, 27),
      ('ranked', 'finished', 6, 125.5, -31),
      ('quick', 'dnf', null, null, null),
      ('private', 'forfeit', null, null, null),
      // One day this app may meet a mode and a ship it does not know.
      ('season', 'finished', 2, 48, null),
    ])
      {
        'mode': mode,
        'ship': 'unknown',
        'status': status,
        'place': place,
        'time': time,
        'at': DateTime.now().toUtc().toIso8601String(),
        'points': points,
      },
  ],
};

void main() {
  setUpAll(OnlineRules.accept);
  setUpAll(() => HadalStorageService.instance.init());
  var clock = 0;
  setUp(() => TapGate.testClock = () => clock += 1000);
  tearDown(() => TapGate.testClock = null);
  final picture = GlobalKey();

  Future<void> open(
    WidgetTester tester,
    Future<PilotProfile> Function() load, {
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
          pilotProfileProvider.overrideWith((ref) => load()),
          rankedStandingProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          home: RepaintBoundary(
            key: picture,
            child:
                home ??
                Scaffold(
                  backgroundColor: const Color(0xff062538),
                  body: PilotProfileScreen(
                    name: 'NAUTILUS_123',
                    onRename: () async => 'KELP',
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
      File(
        'build/profile-$name.png',
      ).writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  testWidgets('Every profile fits every phone', (tester) async {
    for (final size in const [
      Size(568, 320),
      Size(780, 360),
      Size(1024, 768),
    ]) {
      final w = size.width.round();
      await open(
        tester,
        () async => PilotProfile.fromJson(saved()),
        size: size,
      );
      expect(find.byType(RankEmblem), findsOneWidget);
      expect(find.text('1534 points'), findsOneWidget);
      expect(find.text('Highest: 1554 points'), findsOneWidget);
      expect(find.text('12 ranked wins in a row'), findsOneWidget);
      expect(find.text('81%'), findsOneWidget);
      expect(find.text('39.90 s'), findsOneWidget);
      expect(find.text(ShipSpec.of(ShipId.leviathan).name), findsOneWidget);
      expect(find.text('+27'), findsOneWidget);
      expect(find.text('-31'), findsOneWidget);
      expect(find.text('Not finished'), findsOneWidget);
      expect(find.text('Left the race'), findsOneWidget);
      expect(find.text('Today'), findsNWidgets(5));
      await shot(tester, 'full-$w');

      await open(
        tester,
        () async => PilotProfile.fromJson(saved(ranked: 3)),
        size: size,
      );
      expect(find.byType(RankEmblem), findsNothing);
      expect(find.text('Placement 3 of 5'), findsOneWidget);

      await open(tester, () async => const PilotProfile(), size: size);
      expect(find.text('NO RANK YET'), findsOneWidget);
      expect(find.text('–'), findsNWidgets(2));
      await shot(tester, 'new-$w');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Without a connection the pilot can try again', (tester) async {
    var asked = 0;
    await open(tester, () async {
      if (++asked == 1) throw TimeoutException('offline');
      return PilotProfile.fromJson(saved());
    });
    expect(find.textContaining('could not be loaded'), findsOneWidget);
    await shot(tester, 'offline');
    await tester.tap(find.text('TRY AGAIN'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1534 points'), findsOneWidget);
  });

  testWidgets('The name opens the profile and can be changed there', (
    tester,
  ) async {
    await open(
      tester,
      () async => const PilotProfile(),
      home: ShelfBattleScreen(connect: () async => null),
    );
    final dynamic state = tester.state(find.byType(ShelfBattleScreen));
    state.pilot = 'Diver';
    tester.element(find.byType(ShelfBattleScreen)).markNeedsBuild();
    await tester.pump();
    await tester.tap(find.text('Diver'));
    await tester.pumpAndSettle();
    expect(find.byType(PilotProfileScreen), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Change pilot name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'KELP');
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    // The name goes to the storage of the phone first.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(find.text('KELP'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(PilotProfileScreen), findsNothing);
    expect(find.text('KELP'), findsOneWidget);
    expect(find.text('QUICK BATTLE'), findsOneWidget);
  });

  test('A rank needs the placement races', () {
    expect(PilotProfile.fromJson(saved(ranked: 4)).rating!.rank, isNull);
    final placed = PilotProfile.fromJson(saved(ranked: 5)).rating!;
    expect(placed.rank, PilotRank.of(placed.now));
  });

  test('Days follow the calendar, not 24 hours', () {
    final now = DateTime(2026, 12, 25, 0, 30);
    expect(raceDay(DateTime(2026, 12, 24, 23, 50), now), 'Yesterday');
    expect(raceDay(DateTime(2026, 12, 25, 0, 10), now), 'Today');
    expect(raceDay(now.add(const Duration(minutes: 5)), now), 'Today');
    expect(raceDay(DateTime(2026, 12, 20, 23), now), '5 days ago');
  });
}
