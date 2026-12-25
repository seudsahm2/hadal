import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/render/spectator.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/ui/descent_race_screen.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:material_ui/material_ui.dart';

/// An online race without a host. The test moves it by hand.
class _Race extends BattleSession {
  int steps = 0;
  @override
  double advance(double seconds, RaceSim sim, void Function() effects) {
    for (; steps > 0; steps--) {
      sim.step();
      effects();
    }
    return 0;
  }
}

void main() {
  setUpAll(() async => HadalStorageService.instance.init());

  testWidgets('a finished pilot watches the others, without dead controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1664, 768);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final race = _Race()
      ..seat = 0
      ..count = 4
      ..seed = 11;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: DescentRaceScreen(
            battle: race,
            config: RaceConfig(
              seed: 11,
              laps: 1,
              setups: [
                for (var i = 0; i < 4; i++)
                  RacerSetup(
                    pilot: PilotSpec.nami,
                    callsign: 'PILOT $i',
                    isHuman: true,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    final game =
        (tester.widget(find.byWidgetPredicate((w) => w is GameWidget))
                    as GameWidget)
                .game!
            as DescentGame;
    for (var i = 0; i < 1200 && !game.readyForInput.value; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 8)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.readyForInput.value, isTrue);
    final sim = game.sim, me = sim.racers[0];
    Future<void> play(double seconds) async {
      race.steps = (seconds / RaceSim.dt).ceil();
      await tester.pump(const Duration(milliseconds: 110));
      await tester.pump(const Duration(milliseconds: 110));
    }

    await play(DescentTuning.countdownSeconds + .2);
    expect(sim.phase, RacePhase.racing);
    expect(find.text('BOOST'), findsOneWidget);
    expect(find.text('NEXT PILOT'), findsNothing);
    for (var i = 1; i < 4; i++) {
      sim.racers[i].y = sim.track.finishY - 4000 - 900.0 * i;
    }
    me.viewInk = 5;
    me.y = sim.track.finishY + 1;
    await play(.2);
    expect(me.finished, isTrue);
    expect(find.text('BOOST'), findsNothing);
    expect(find.text('ROLL'), findsNothing);
    expect(find.text('FINISHED'), findsOneWidget);
    await play(Spectator.settle);
    expect(game.watching.value, (seat: 1, more: true));
    expect(find.text('WATCHING   PILOT 1'), findsOneWidget);
    await tester.tap(find.text('NEXT PILOT'));
    await play(.1);
    expect(find.text('WATCHING   PILOT 2'), findsOneWidget);
    await play(.5);
    final (_, eye, _) = game.debugCamera;
    expect(sim.racers[2].y - eye, inInclusiveRange(150, 600));

    final out = Platform.environment['SPECTATOR_PNG'];
    if (out != null) {
      await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        game.render(ui.Canvas(recorder)..scale(2));
        final image = await recorder.endRecording().toImage(1664, 768);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File(out).writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    // With one pilot left there is nobody to change to.
    for (final i in [1, 3]) {
      sim.racers[i].y = sim.track.finishY + 1;
    }
    await play(.1);
    expect(find.text('NEXT PILOT'), findsNothing);
    expect(find.text('WATCHING   PILOT 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
