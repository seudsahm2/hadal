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
    final size = Vector2(390 * 2, 844 * 2);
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

    tick(60);
    await _snap(game, '00_countdown', size);
    tick(60 * 6);
    await _snap(game, '01_twilight', size);
    tick(60 * 14);
    await _snap(game, '02_race', size);
    tick(60 * 12);
    await _snap(game, '03_midnight', size);
    tick(60 * 14);
    await _snap(game, '04_abyss', size);
    tick(60 * 7);
    await _snap(game, '05_lantern', size);
  });
}
