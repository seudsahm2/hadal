// Pictures of one guardian attack on a pack of six, for judging by eye:
// flutter test --no-pub tools/guardian_pictures_test.dart
// No account, socket or saved progress. Pictures land in build/guardian.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/predator.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

const seeds = String.fromEnvironment('SEEDS', defaultValue: '1,18,8,16');

/// Seconds after the guardian wakes, and before for the negative ones.
const moments = [-.35, .12, .3, .5, .8, 1.05, 1.25];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  final dpr = ui.PlatformDispatcher.instance.implicitView!.devicePixelRatio;
  for (final seed in seeds.split(',').map(int.parse)) {
    test('guardian of seed $seed', () async {
      final game = DescentGame(
        config: RaceConfig(
          seed: seed,
          setups: [
            for (var i = 0; i < 6; i++)
              RacerSetup(
                pilot: PilotSpec.all[i % PilotSpec.all.length],
                callsign: 'P$i',
                isHuman: i == 0,
              ),
          ],
        ),
      );
      game.onGameResize(Vector2(1200 / dpr, 600 / dpr));
      await game.onLoad();
      addTearDown(game.onRemove);
      final sim = game.sim;
      final d = sim.predators.first as ReefDragon;
      while (sim.phase == RacePhase.countdown) {
        game.update(RaceSim.dt);
      }
      for (final r in sim.racers) {
        r
          ..y = r.prevY = d.station - 1900 - r.index * 70
          ..x = r.prevX = d.midX + (r.index - 2) * 40
          ..h = r.prevH = d.height
          ..vy = 700;
      }
      final dir = Directory('build/guardian')..createSync(recursive: true);
      // Where it wakes follows from the speed of the pack, so the pictures
      // before that moment are taken from an estimate.
      var next = 0;
      final prepare = <int>[], paint = <int>[];
      for (var i = 0; i < 600 && next < moments.length; i++) {
        final me = sim.human!;
        me
          ..x = d.midX
          ..h = d.baseH;
        game.update(RaceSim.dt);
        final since = d.wokeAt.isFinite
            ? sim.time - d.wokeAt
            : -(d.station - me.y - d.warningRange(me.vy)) / me.vy;
        final keep = since >= moments[next];
        // A third of the attack is enough to judge what it costs to draw.
        if (!keep && (since < 0 || i % 3 != 0)) continue;
        final watch = Stopwatch()..start();
        final recorder = ui.PictureRecorder();
        game.render(ui.Canvas(recorder)..scale(dpr));
        final picture = recorder.endRecording();
        final ready = watch.elapsedMicroseconds;
        final image = await picture.toImage(1200, 600);
        await image.toByteData();
        if (since >= 0) {
          prepare.add(ready);
          paint.add(watch.elapsedMicroseconds - ready);
        }
        if (!keep) {
          image.dispose();
          picture.dispose();
          continue;
        }
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          '${dir.path}/$seed-$next.png',
        ).writeAsBytesSync(png!.buffer.asUint8List());
        image.dispose();
        picture.dispose();
        next++;
      }
      expect(next, moments.length);
      int middle(List<int> all) => (all..sort())[all.length ~/ 2];
      print(
        'seed $seed: ${paint.length} pictures, middle '
        '${middle(prepare)} us to prepare, ${middle(paint)} us to paint',
      );
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}
