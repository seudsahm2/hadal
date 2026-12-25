import 'dart:async';
import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hadal/features/multiplayer/data/online_rules.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/render/combat_marks.dart';
import 'package:hadal/shelf_preview.dart' show ShelfDock;
import 'package:hadal/features/multiplayer/data/shelf_account.dart';
import 'package:hadal/features/multiplayer/presentation/shelf_battle_screen.dart';

void main() {
  setUpAll(OnlineRules.accept);
  // The last tap of one test must not swallow the first one of the next.
  var now = 0;
  setUp(() => TapGate.testClock = () => now += 1000);
  tearDown(() => TapGate.testClock = null);

  testWidgets('Private code stays legible and shares only on request', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(568, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const channel = MethodChannel('dev.fluttercommunity.plus/share');
    final messenger = tester.binding.defaultBinaryMessenger;
    String? copied;
    String? shared;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData')
        copied = call.arguments['text'] as String;
      return null;
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      shared = call.arguments['text'] as String;
      return 'ok';
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(width: 190, child: RoomInvite(code: 'W8M2X7')),
          ),
        ),
      ),
    );
    expect(find.text('ROOM CODE'), findsOneWidget);
    expect(find.text('W8M2X7'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('COPY'));
    await tester.pump();
    expect(copied, 'W8M2X7');
    expect(shared, isNull);
    await tester.tap(find.text('SHARE'));
    await tester.pumpAndSettle();
    expect(shared, contains('Join Room'));
    expect(shared, contains('Room code: W8M2X7'));
    expect(shared, isNot(contains('http')));
    expect(const RoomInvite(code: 'W8M2X7', duel: true).invitation, contains('1v1'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Multiplayer explains the test and can return to offline play', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 640);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: ShelfDock())),
    );
    await tester.tap(find.text('MULTIPLAYER'));
    await tester.pumpAndSettle();
    expect(find.text('QUICK BATTLE'), findsOneWidget);
    expect(find.text('PLAY WITH FRIENDS'), findsOneWidget);
    expect(find.text('ROOM CODE'), findsNothing);
    expect(find.text('SHARE'), findsNothing);
    expect(find.textContaining('USB TEST'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('START RACE'), findsOneWidget);
  });

  testWidgets('No session shows a retry and never launches a simulated match', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(child: MaterialApp(home: ShelfBattleScreen(connect: () async => null))),
    );
    await tester.tap(find.text('QUICK BATTLE'));
    await tester.pumpAndSettle();
    expect(find.text('Choose your pilot name'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'YOU');
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    expect(find.textContaining('reserved'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'ሰላም');
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    expect(find.text('RETRY'), findsOneWidget);
    expect(find.textContaining('Sign-in unavailable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Guest check is opt-in, single flight and never blocks practice',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 640);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      var calls = 0;
      final first = Completer<ShelfIdentity>();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: ShelfDock(
              connectAccount: () async {
                calls++;
                if (calls == 1) return first.future;
                if (calls == 2) throw TimeoutException('offline');
                return ShelfIdentity.guest;
              },
            ),
          ),
        ),
      );
      expect(calls, 0);
      await tester.tap(find.text('Guest sign-in'));
      await tester.pump();
      await tester.tap(find.text('Checking…'));
      expect(calls, 1);
      first.complete(ShelfIdentity.disabled);
      await tester.pumpAndSettle();
      expect(find.textContaining('Guest access is disabled'), findsOneWidget);
      await tester.tap(find.text('Retry sign-in'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not verify'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'START RACE'),
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.text('Retry sign-in'));
      await tester.pumpAndSettle();
      expect(find.text('Guest verified'), findsOneWidget);
      expect(find.text('Guest profile verified.'), findsOneWidget);
      expect(calls, 3);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Preview shows the correct insignia and description for every hull',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 640);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: ShelfDock())),
      );
      for (final pair in [
        ('1 LAP', '2 LAPS'),
        ('2 LAPS', '3 LAPS'),
        ('3 LAPS', '1 LAP'),
      ]) {
        await tester.tap(find.text(pair.$1));
        await tester.pump();
        expect(find.text(pair.$2), findsOneWidget);
      }
      for (final ship in ShipSpec.all) {
        await tester.tap(find.text(ship.code).last);
        await tester.pump();
        expect(find.text(ship.special.name), findsOneWidget);
        expect(find.text(ship.special.text), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) => w is RawImage && w.image == CombatMarks.image(ship.special),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
      expect(find.text('START RACE'), findsOneWidget);
    },
  );
}
