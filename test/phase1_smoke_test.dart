import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/app/app.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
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

    testWidgets('Splash -> v2 first-launch intro (The Lantern)', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await HadalStorageService.instance.init();
        await HadalStorageService.instance.clearForTest();
      });
      await tester.pumpWidget(const ProviderScope(child: HadalApp()));

      expect(find.text('HADAL'), findsWidgets);

      // Advance past splash calibration (2.2s) into the v2 home, which
      // opens the first-launch intro on a fresh profile.
      await tester.pump(const Duration(milliseconds: 2300));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(find.text('BEGIN THE DIVE'), findsWidgets);
      // Let the intro fade-in finish before the tree is torn down.
      await tester.pump(const Duration(milliseconds: 1600));
    });
  });
}
