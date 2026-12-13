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
    final size = Vector2(1336, 616);
    final pending = <String>{
      'trident', 'nova', 'volley', 'anchor', 'aegis', 'eel', 'stingray', 'current', 'spores', 'urchin',
      'pickup', 'swarm', 'warp', 'scramble', 'hook',
    };
    for (var seed = 1; seed <= 10 && pending.isNotEmpty; seed++) {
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
        if (sim.shots.any((s) => s.active && s.type == WeaponType.tridentBolt && vis(s.y))) hits.add('trident');
        if (sim.anchors.any((t) => t.active && vis(t.y))) hits.add('anchor');
        if (sim.pulses.any((p) => p.active && p.age > 0.15 && vis(p.y))) hits.add('nova');
        if (sim.shots.where((s) => s.active && vis(s.y)).length >= 3) hits.add('volley');
        if (sim.racers.any((r) => r.shielded && vis(r.y))) hits.add('aegis');
        if (sim.track.caches.any((c) => c.cooldown <= 0 && vis(c.y) && (c.y - h.y) > 150)) hits.add('pickup');
        if (sim.shots.any((s) => s.active && s.type == WeaponType.bioluminescentSwarm && vis(s.y))) hits.add('swarm');
        if (sim.racers.any((r) => r.surgeTimer > 0.5 && r.surgeMul > 1.4 && vis(r.y))) hits.add('warp');
        if (sim.racers.any((r) => r.disruptTimer > 0.5 && vis(r.y))) hits.add('scramble');
        if (sim.tethers.any((t) => t.active && t.net) || sim.shots.any((s) => s.active && s.net && vis(s.y))) hits.add('hook');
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
  }, timeout: const Timeout(Duration(minutes: 3)));
}
