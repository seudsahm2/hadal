import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/render/ocean_water.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

/// Not a gate: measures Dart-side frame cost (scene build + CPU 3D) of a
/// real 4-ship race, and what each drawable kind contributes, by skipping it.
/// Run: flutter test benchmark/render_cost_bench_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('render cost breakdown', () async {
    final size = Vector2(2340 / 2.8125, 1080 / 2.8125);
    Future<double> run(int skip) async {
      Cam3D.debugSkipKind = skip;
      final game = DescentGame(
        config: RaceConfig(seed: 4242, setups: const [
          RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
          RacerSetup(pilot: PilotSpec.ozias, callsign: 'A', botTier: 3),
          RacerSetup(pilot: PilotSpec.varga, callsign: 'B', botTier: 3),
          RacerSetup(pilot: PilotSpec.wick, callsign: 'C', botTier: 3),
        ]),
      );
      game.onGameResize(size);
      await game.onLoad();
      final sw = Stopwatch();
      var frames = 0;
      for (var f = 0; f < 60 * 22; f++) {
        final h = game.sim.human!;
        game.sim.bots[h.index].think(game.sim);
        game.update(1 / 60);
        if (f < 60 * 8 || f % 2 == 1) continue; // past the countdown
        final rec = ui.PictureRecorder();
        sw.start();
        game.render(ui.Canvas(rec));
        sw.stop();
        rec.endRecording().dispose();
        frames++;
      }
      Cam3D.debugSkipKind = -1;
      return sw.elapsedMicroseconds / frames / 1000;
    }

    await run(-1); // JIT warm-up
    for (var rep = 0; rep < 2; rep++) {
      OceanWater.enabled = false;
      final off = await run(-1);
      OceanWater.enabled = true;
      final on = await run(-1);
      // ignore: avoid_print
      print('water off ${off.toStringAsFixed(2)} ms   water on ${on.toStringAsFixed(2)} ms');
    }
    final base = await run(-1);
    final out = StringBuffer('\nfull frame: ${base.toStringAsFixed(2)} ms\n');
    for (final (name, k) in const [
      ('racers', 12),
      ('chunks', 17),
      ('arches', 18),
      ('gates', 19),
      ('fish', 20),
      ('colonnade', 21),
      ('kelp', 5),
      ('creatures', 16),
      ('pickups', 2),
      ('all objects', 99),
    ]) {
      final t = await run(k);
      out.writeln('${name.padRight(12)} ${(base - t).toStringAsFixed(2)} ms');
    }
    // ignore: avoid_print
    print(out);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
