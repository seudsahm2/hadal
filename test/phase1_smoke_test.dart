import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/app/app.dart';
import 'package:hadal/core/constants/game_constants.dart';

void main() {
  group('Phase 1 — HADAL Core Contracts & App Shell', () {
    test('GameConstants match HADAL Creative & Numerical Balance specs', () {
      expect(GameConstants.logicalViewportWidth, 390.0);
      expect(GameConstants.logicalViewportHeight, 844.0);
      expect(
        GameConstants.topRivalViewportFraction +
            GameConstants.faultLineDividerFraction +
            GameConstants.bottomPlayerViewportFraction,
        closeTo(1.0, 1e-9),
      );
      expect(GameConstants.podVisualWidthPx, 42.0);
      expect(GameConstants.podVisualHeightPx, 76.0);
      expect(GameConstants.podHitboxWidthPx, 26.0);
      expect(GameConstants.podHitboxHeightPx, 56.0);
      expect(GameConstants.simultaneousBreachWindowMs, 200);
      expect(GameConstants.suddenDeathDurationSeconds, 15.0);
      expect(
        GameConstants.grazeOreCapacitorFill,
        closeTo(GameConstants.directOreCapacitorFill * 2, 1e-9),
      );
    });

    testWidgets('Splash -> HangarDeck -> GameScreen -> Abort navigation', (
      tester,
    ) async {
      await tester.pumpWidget(const ProviderScope(child: HadalApp()));

      expect(find.text('HADAL'), findsOneWidget);
      expect(find.text('CALIBRATING SONAR ARRAY...'), findsOneWidget);

      // Advance past splash calibration (2.2s) into HangarDeckScreen
      await tester.pump(const Duration(milliseconds: 2300));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.textContaining('DEPLOY BATHYSPHERE'), findsOneWidget);

      await tester.tap(find.textContaining('DEPLOY BATHYSPHERE'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('HULL PSI'), findsOneWidget);
      expect(find.text('ABORT'), findsOneWidget);

      await tester.tap(find.text('ABORT'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('DEPLOY BATHYSPHERE'), findsOneWidget);
    });
  });
}
