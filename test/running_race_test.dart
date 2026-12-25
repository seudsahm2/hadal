import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/multiplayer/data/running_race.dart';
import 'package:hadal/features/multiplayer/presentation/shelf_battle_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final storage = HadalStorageService.instance;
  setUpAll(storage.init);

  test('only a race that may still run is worth going back to', () async {
    expect(RunningRace.pending, isFalse);
    RunningRace.started();
    expect(RunningRace.pending, isTrue);
    RunningRace.over();
    expect(RunningRace.pending, isFalse);
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final at in [
      now - RunningRace.longest.inMilliseconds,
      // The clock was set back.
      now + 60000,
      'broken',
    ]) {
      await storage.writeMap('online_race_v1', {'at': at});
      expect(RunningRace.pending, isFalse, reason: '$at');
    }
  });

  testWidgets('the screen goes back by itself and only once', (tester) async {
    RunningRace.started();
    var asked = 0;
    await tester.pumpWidget(
      ProviderScope(child: MaterialApp(
        home: ShelfBattleScreen(
          back: true,
          connect: () async {
            asked++;
            return null;
          },
        ),
      )),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(asked, 1);
    expect(find.text('RACE UNAVAILABLE'), findsOneWidget);
    expect(RunningRace.pending, isFalse);
  });
}
