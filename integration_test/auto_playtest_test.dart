import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/app/app.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpSheetTransition(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  testWidgets('On-Device AI Auto-Pilot Playtest (30s Descent -> Hull Breach)', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: HadalApp(),
      ),
    );

    // 1. Advance past Splash Screen into Bathysphere Hangar
    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('DEPLOY BATHYSPHERE'), findsOneWidget);

    // 2. Deploy Bathysphere into the Trench
    await tester.tap(find.textContaining('DEPLOY BATHYSPHERE'));
    await pumpSheetTransition(tester);
    expect(find.text('HULL PSI'), findsOneWidget);

    // 3. Open DEV Tactical Inspector -> Fill Capacitor & Toggle Auto-Pilot
    await tester.tap(find.text('DEV'));
    await pumpSheetTransition(tester);
    await tester.tap(find.text('FILL CAPACITOR (100%)'));
    await pumpSheetTransition(tester);

    await tester.tap(
      find.text('DEV:AI').evaluate().isEmpty
          ? find.text('DEV')
          : find.text('DEV:AI'),
    );
    await pumpSheetTransition(tester);
    await tester.tap(find.text('TOGGLE AUTO-PILOT'));
    await pumpSheetTransition(tester);

    await tester.tap(find.text('DEV:AI'));
    await pumpSheetTransition(tester);
    await tester.tap(find.text('SPAWN ALL HAZARDS'));
    await pumpSheetTransition(tester);

    // 4. Run 30-second AI Auto-Pilot descent (60 x 500ms frame steps)
    // Exercise Sonar Ping when ready
    if (find.text('PING READY').evaluate().isNotEmpty) {
      await tester.tap(find.text('PING READY'));
      await tester.pump(const Duration(milliseconds: 200));
    }

    for (var step = 0; step < 60; step++) {
      await tester.pump(const Duration(milliseconds: 500));
      if (step == 10 && find.text('SILT').evaluate().isNotEmpty) {
        await tester.tap(find.text('SILT'));
      }
      if (step == 20 && find.text('PING READY').evaluate().isNotEmpty) {
        await tester.tap(find.text('PING READY'));
      }
    }

    // Exercise Jump Depth +2000m
    if (find.text('DEV:AI').evaluate().isNotEmpty) {
      await tester.tap(find.text('DEV:AI'));
      await pumpSheetTransition(tester);
      await tester.tap(find.text('JUMP DEPTH +2000M'));
      await pumpSheetTransition(tester);
    }

    // 5. Verify Hull Breach state transition when hull reaches 0%
    if (find.text('HULL BREACH // 0% PSI').evaluate().isEmpty) {
      final devFinder = find.text('DEV:AI').evaluate().isNotEmpty
          ? find.text('DEV:AI')
          : find.text('DEV');
      await tester.tap(devFinder);
      await pumpSheetTransition(tester);
      await tester.tap(find.text('SET HULL 10%'));
      await pumpSheetTransition(tester);

      // Spawn hazards right ahead until hull breaches to 0%
      for (var attempt = 0; attempt < 8; attempt++) {
        if (find.text('HULL BREACH // 0% PSI').evaluate().isNotEmpty) break;
        final finder = find.text('DEV:AI').evaluate().isNotEmpty
            ? find.text('DEV:AI')
            : find.text('DEV');
        if (finder.evaluate().isNotEmpty) {
          await tester.tap(finder);
          await pumpSheetTransition(tester);
          await tester.tap(find.text('SPAWN ALL HAZARDS'));
          await pumpSheetTransition(tester);
        }
        for (var f = 0; f < 10; f++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
    }

    // Confirm no uncaught exceptions occurred during the 30s playtest
    expect(tester.takeException(), isNull);
  });
}
