import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/trench_track.dart';

/// Captures the first on-screen frame of each combat / ecosystem system.
/// Output: build/descent_snapshots/combat_*.png
void main() {
  test('combat & ecosystem snapshots', () async {
    final size = Vector2(390 * 2, 844 * 2);
    final pending = <String>{
      'lance', 'nova', 'volley', 'fusion', 'cutter', 'eel', 'stingray', 'current', 'spores', 'urchin',
    };
    for (var seed = 1; seed <= 6 && pending.isNotEmpty; seed++) {
      final game = DescentGame(
        config: RaceConfig(
          seed: seed * 7777,
          setups: const [
            RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
            RacerSetup(pilot: PilotSpec.ozias, callsign: 'ECHO·HALE', botTier: 3),
            RacerSetup(pilot: PilotSpec.varga, callsign: 'ECHO·ROW', botTier: 3),
            RacerSetup(pilot: PilotSpec.wick, callsign: 'ECHO·OSEI', botTier: 3),
          ],
        ),
      );
      game.onGameResize(size);
      await game.onLoad();
      final sim = game.sim;
      bool vis(double y) => y > sim.human!.y - 300 && y < sim.human!.y + 520;

      for (var f = 0; f < 60 * 70 && pending.isNotEmpty; f++) {
        final h = sim.human!;
        sim.bots[h.index].think(sim);
        game.update(1 / 60);
        final hits = <String>{};
        if (sim.beams.any((b) => b.active && b.type == WeaponType.abyssalRailLance && b.fired && vis(b.y0))) hits.add('lance');
        if (sim.beams.any((b) => b.active && b.type == WeaponType.cryoWakeCutter && vis(b.y0))) hits.add('cutter');
        if (sim.pulses.any((p) => p.active && p.age > 0.15 && vis(p.y))) hits.add('nova');
        if (sim.shots.where((s) => s.active && vis(s.y)).length >= 3) hits.add('volley');
        if (sim.shots.any((s) => s.active && s.type == WeaponType.depthChargeFusion && vis(s.y))) hits.add('fusion');
        if (sim.track.patrols.any((p) => p.kind == PatrolKind.eel && vis(p.y) && (p.y - h.y) > 60)) hits.add('eel');
        if (sim.track.patrols.any((p) => p.kind == PatrolKind.stingray && vis(p.y) && (p.y - h.y) > 60)) hits.add('stingray');
        if (sim.track.currents.any((c) => h.y > c.y0 - 200 && h.y < c.y1 - 300)) hits.add('current');
        if (sim.spores.any((c) => c.active && c.age > 0.4 && vis(c.y))) hits.add('spores');
        if (sim.track.urchins.any((u) => vis(u.y) && (u.y - h.y) > 80)) hits.add('urchin');
        for (final k in hits.intersection(pending)) {
          pending.remove(k);
          final rec = ui.PictureRecorder();
          game.render(ui.Canvas(rec));
          final img = await rec.endRecording().toImage(size.x.toInt(), size.y.toInt());
          final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
          Directory('build/descent_snapshots').createSync(recursive: true);
          File('build/descent_snapshots/combat_$k.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        }
      }
    }
    // ignore: avoid_print
    print('not captured: $pending');
  });
}
