import 'package:flame/game.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/ui/descent_race_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async => HadalStorageService.instance.init());
  testWidgets(
    'Sunlit keeps a full viewport and accepts steering after countdown',
    (tester) async {
      tester.view.physicalSize = const Size(2340, 1080);
      tester.view.devicePixelRatio = 2.8125;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: DescentRaceScreen(
              config: RaceConfig(
                seed: 11,
                setups: [
                  RacerSetup(
                    pilot: PilotSpec.nami,
                    callsign: 'YOU',
                    isHuman: true,
                  ),
                  RacerSetup(
                    pilot: PilotSpec.ozias,
                    callsign: 'HALE',
                    botTier: 2,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final widget = find.byWidgetPredicate((w) => w is GameWidget);
      final game = (tester.widget(widget) as GameWidget).game! as DescentGame;
      for (var i = 0; i < 800 && !game.readyForInput.value; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 8)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(game.readyForInput.value, isTrue);
      for (var i = 0; i < 280; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(game.sim.phase, RacePhase.racing);
      expect(tester.getSize(widget), const Size(832, 384));
      final finger = await tester.startGesture(const Offset(320, 180));
      await finger.moveBy(const Offset(74, -42));
      await tester.pump(const Duration(milliseconds: 16));
      expect(game.sim.human!.steer, greaterThan(0.4));
      expect(game.sim.human!.climb, greaterThan(0));
      await finger.up();
      expect(game.sim.human!.steer, 0);
      final ship = game.sim.human!;
      ship.item = PowerUp.forceAegis;
      ship.boostMeter = 1.5;
      ship.special = 1;
      game.hud.sync(game.sim);
      await tester.pump();
      for (final (move, label, dy) in const <(FlightMove, String, double)>[
        (FlightMove.port, 'LEFT', 0),
        (FlightMove.starboard, 'RIGHT', 0),
        (FlightMove.brake, 'BRAKE', 0),
        (FlightMove.rise, 'VAULT', -35),
        (FlightMove.dive, 'DIVE', 35),
      ]) {
        ship.rollCooldown = 0;
        ship.stunTimer = 0;
        final held = await tester.startGesture(
          tester.getCenter(find.text('ROLL')),
        );
        if (dy != 0) await held.moveBy(Offset(0, dy));
        await tester.pump();
        await tester.tap(find.text(label).last);
        await held.up();
        expect(ship.requestedMove, move);
        expect(
          ship.itemPressed ||
              ship.boostPressed ||
              ship.specialPressed ||
              ship.rollPressed ||
              ship.knifeHeld,
          isFalse,
        );
        await tester.pump(const Duration(milliseconds: 34));
        expect(ship.move, move);
        expect(ship.item, PowerUp.forceAegis);
        expect(ship.special, 1);
        expect(ship.boostMeter, greaterThanOrEqualTo(1.5));
        expect(ship.rollCooldown, greaterThan(0));
      }
      final aborted = await tester.startGesture(
        tester.getCenter(find.text('ROLL')),
      );
      await aborted.cancel();
      expect(ship.knifeHeld || ship.rollPressed, isFalse);
      ship.rollCooldown = 0;
      await tester.tap(find.text('ROLL'));
      expect(ship.rollPressed, isTrue);
      // Exercise both gradient palettes at every ambush and continue to
      // the finish. A shot can switch the palette between any two frames.
      for (
        var tick = 0;
        tick < 1200 && game.sim.phase == RacePhase.racing;
        tick++
      ) {
        for (final jaw in game.sim.predators) {
          if ((jaw.y - game.sim.human!.y).abs() < 1500) {
            jaw.stunnedUntil = tick.isEven ? game.sim.time + 4 : 0;
          }
        }
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull);
      }
      expect(game.sim.phase, RacePhase.finished);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );
}
