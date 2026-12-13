import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/ocean_course.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

/// Renders each ocean world from inside its first structure (and the open
/// water before it). Output: build/ocean_worlds/OCEAN_{a,b}.png
void main() {
  test('ocean world snapshots', () async {
    Directory('build/ocean_worlds').createSync(recursive: true);
    for (final ocean in OceanId.values) {
      final game = DescentGame(
        config: RaceConfig(seed: 11, ocean: ocean, setups: const [
          RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
          RacerSetup(pilot: PilotSpec.ozias, callsign: 'A', botTier: 2),
          RacerSetup(pilot: PilotSpec.varga, callsign: 'B', botTier: 2),
        ]),
      );
      game.onGameResize(Vector2(1336, 616));
      await game.onLoad();
      final first = game.sim.track.course.pieces.first;
      var shot = 0;
      for (var f = 0; f < 60 * 90 && shot < 2; f++) {
        final h = game.sim.human!;
        game.sim.bots[h.index].think(game.sim);
        game.update(1 / 60);
        final local = game.sim.track.local(h.y);
        final want = shot == 0 ? first.s0 - 500 : first.s0 + first.length * 0.4;
        if (local >= want) {
          final rec = ui.PictureRecorder();
          game.render(ui.Canvas(rec));
          final img = await rec.endRecording().toImage(1336, 616);
          final png = await img.toByteData(format: ui.ImageByteFormat.png);
          File('build/ocean_worlds/${ocean.name}_${shot == 0 ? 'a' : 'b'}.png').writeAsBytesSync(png!.buffer.asUint8List());
          shot++;
        }
      }
    }
  }, timeout: const Timeout(Duration(minutes: 6)));
}
