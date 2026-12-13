import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

/// Renders real frames to PNG so visuals can be reviewed without a device.
/// Output: build/descent_snapshots/*.png
Future<void> _snap(DescentGame game, String name, Vector2 size) async {
  final rec = ui.PictureRecorder();
  final canvas = ui.Canvas(rec);
  game.render(canvas);
  final img = await rec.endRecording().toImage(size.x.toInt(), size.y.toInt());
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  final dir = Directory('build/descent_snapshots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  test('render race snapshots', () async {
    final size = Vector2(1336, 616);
    final game = DescentGame(
      config: const RaceConfig(
        seed: 90210,
        setups: [
          RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
          RacerSetup(pilot: PilotSpec.ozias, callsign: 'ECHO·HALE', botTier: 2),
          RacerSetup(pilot: PilotSpec.varga, callsign: 'ECHO·ROW', botTier: 2),
          RacerSetup(pilot: PilotSpec.wick, callsign: 'ECHO·OSEI', botTier: 3),
        ],
      ),
    );
    game.onGameResize(size);
    await game.onLoad();

    // Let the human be driven by the bot brain for snapshots.
    void tick(int frames) {
      for (var i = 0; i < frames; i++) {
        final h = game.sim.human!;
        game.sim.bots[h.index].think(game.sim);
        game.update(1 / 60);
      }
    }

    Future<void> runTo(double y, String name) async {
      for (var i = 0; i < 60 * 90 && game.sim.human!.y < y; i++) {
        tick(1);
      }
      await _snap(game, name, size);
    }

    tick(60);
    await _snap(game, '00_countdown', size);
    tick(130);
    await _snap(game, '01_launch', size);
    await runTo(1700, '02_canyon_arches');
    {
      // A rock arch on the first water road, seen on approach.
      final t = game.sim.track;
      final arch = t.rings.firstWhere((r) => r.y > 4500, orElse: () => t.rings.first);
      await runTo(arch.y - 520, '03a_rock_arch');
    }
    await runTo(5200, '03_sunlit_road');
    await runTo(9600, '04_sea_chasm');
    await runTo(14000, '05_kelp_road');
    await runTo(17600, '06_moss_stacks');
    await runTo(25700, '07_mining_field');
    await runTo(33200, '08_sunken_city');
    await runTo(game.sim.track.finishY - 900, '09_lantern');
    tick(60 * 3);
    await _snap(game, '10_after_finish', size);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
