import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/render/ocean_water.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

/// v3 ocean water gate: the baked layers load and render, the 8 biome
/// presets are intact, and the lens can query the game before it has
/// loaded (that query blanked the race on device - grey screen, frozen
/// countdown). Writes build/descent_snapshots/water_race.png.
void main() {
  const cfg = RaceConfig(seed: 4242, setups: [
    RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
    RacerSetup(pilot: PilotSpec.ozias, callsign: 'A', botTier: 1),
  ]);

  test('lens can read the water preset before the game loads', () {
    final game = DescentGame(config: cfg);
    expect(() => game.waterPreset, returnsNormally);
    expect(game.waterPreset.name, WaterPreset.tiers.first.name);
  });

  test('8 biome presets from the integration manifest', () {
    expect(WaterPreset.tiers, hasLength(8));
    expect(WaterPreset.tiers.where((p) => p.snell), hasLength(4));
  });

  test('water layers load and render in a race', () async {
    final w = await OceanWater.load();
    expect(w, isNotNull);
    final game = DescentGame(config: cfg);
    game.onGameResize(Vector2(1336, 616));
    await game.onLoad();
    for (var f = 0; f < 60 * 6; f++) {
      game.sim.bots[game.sim.human!.index].think(game.sim);
      game.update(1 / 60);
    }
    final rec = ui.PictureRecorder();
    game.render(ui.Canvas(rec));
    expect(OceanWater.enabled, isTrue, reason: 'water rendering hit its fail-safe');
    final img = await rec.endRecording().toImage(1336, 616);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory('build/descent_snapshots').createSync(recursive: true);
    File('build/descent_snapshots/water_race.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}
