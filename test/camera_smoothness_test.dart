import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

/// Regression gate for the boost-speed 'flick': how much the player's hull
/// shakes against the chase camera (second difference of its camera-space
/// depth) on 60/90/120 Hz displays. Before the fix: 120 Hz mean 1.20,
/// 90 Hz spikes of 110 world units/frame²; after: 0.08 and 24.
void main() {
  for (final hz in [60, 120, 90]) {
    test('jitter at $hz Hz', () async {
      final game = DescentGame(config: const RaceConfig(seed: 90210, setups: [
        RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
        RacerSetup(pilot: PilotSpec.ozias, callsign: 'A', botTier: 2),
      ]));
      game.onGameResize(Vector2(900, 415));
      await game.onLoad();
      final rnd = math.Random(1);
      var n = 0, nb = 0;
      var sum = 0.0, sumB = 0.0, maxB = 0.0;
      final hist = <double>[];
      for (var i = 0; i < hz * 50 && game.sim.phase != RacePhase.finished; i++) {
        final h = game.sim.human!;
        game.sim.bots[h.index].think(game.sim);
        if (i % (hz * 2) == 0) h.boostMeter = 3;
        if (i % hz == 0) h.boostPressed = true;
        // Real displays deliver slightly uneven frame times.
        game.update(1 / hz * (1 + (rnd.nextDouble() - 0.5) * 0.1));
        if (game.sim.phase != RacePhase.racing) continue;
        final (_, cy, _) = game.debugCamera;
        final a = game.debugAlpha;
        final yi = h.prevY + (h.y - h.prevY) * a;
        hist.add(yi - cy);
        if (hist.length < 3) continue;
        final k = hist.length;
        final j = (hist[k - 1] - 2 * hist[k - 2] + hist[k - 3]).abs();
        n++;
        sum += j;
        if (h.boosting) {
          nb++;
          sumB += j;
          maxB = math.max(maxB, j);
        }
      }
      // ignore: avoid_print
      print('$hz Hz: mean shake ${(sum / n).toStringAsFixed(2)} | boosting mean ${(sumB / nb).toStringAsFixed(2)} max ${maxB.toStringAsFixed(1)} (world units/frame²)');
      expect(sum / n, lessThan(0.4), reason: 'hull shakes against the camera at $hz Hz');
      expect(maxB, lessThan(40), reason: 'camera jump while boosting at $hz Hz');
    });
  }
}
