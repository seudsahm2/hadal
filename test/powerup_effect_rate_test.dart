import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

/// "I used it and nothing happened" gate: how often a power-up actually
/// affects a rival (hit / snare / scramble / hook / blast) within 3 s of
/// use, in real 4-ship races, when the user fires the moment a rival is in
/// view ahead (a player does not wait for a perfect line).
void main() {
  test('attack power-ups connect when a rival is in view', () {
    final uses = <PowerUp, int>{};
    final landed = <PowerUp, int>{};
    const pilots = [PilotSpec.nami, PilotSpec.ozias, PilotSpec.varga, PilotSpec.wick];
    for (var seed = 0; seed < 80; seed++) {
      final sim = RaceSim(seed: 5100 + seed * 17, setups: [
        for (var k = 0; k < 4; k++)
          RacerSetup(
            pilot: pilots[k],
            callsign: 'B$k',
            isHuman: k == 0,
            botTier: 2,
            loadout: ShipLoadout.of(ShipSpec.all[(seed + k * 3) % 8]),
          ),
      ]);
      final me = sim.human!;
      final open = <(PowerUp, int)>[]; // (item, tick fired)
      final done = <int>{};
      for (var tick = 0; tick < 60 * 120 && sim.phase != RacePhase.finished; tick++) {
        sim.bots[me.index].think(sim);
        // Override the human's timing: fire as soon as any rival is in view
        // ahead (attacks) or close behind (snare) - like a real player.
        final it = me.item;
        me.itemPressed = false;
        if (it != null && sim.phase == RacePhase.racing) {
          final inView = sim.racers.any((o) =>
              !identical(o, me) && !o.finished && o.y - me.y > 60 && o.y - me.y < 1400);
          final behind = sim.racers.any((o) => !identical(o, me) && !o.finished && me.y - o.y > 40 && me.y - o.y < 700);
          // Nova's card says "blast everyone close to you": a player fires
          // it when a rival is near (~70 m), not at one far down the course.
          final near = sim.racers.any((o) => !identical(o, me) && !o.finished && (o.y - me.y).abs() < 650);
          final want = switch (it) {
            PowerUp.anchorVortex => behind,
            PowerUp.forceAegis || PowerUp.slipwarpSurge => true,
            PowerUp.helixNova => near,
            _ => inView,
          };
          if (want) me.itemPressed = true;
        }
        sim.step();
        // Uses first: instant effects (disruptor) are logged before the
        // itemUse event of the same tick.
        for (var k = 0; k < sim.events.count; k++) {
          final e = sim.events[k];
          if (e.type == RaceEventType.itemUse && e.racer == me.index) {
            open.add((PowerUp.values[e.kind], tick));
          }
        }
        for (var k = 0; k < sim.events.count; k++) {
          final e = sim.events[k];
          final mineHit = e.other == me.index && e.racer != me.index &&
              const {
                RaceEventType.shotHit,
                RaceEventType.swarmHit,
                RaceEventType.novaHit,
                RaceEventType.towHit,
                RaceEventType.anchored,
                RaceEventType.disrupted,
                RaceEventType.aegisBlock,
              }.contains(e.type);
          if (mineHit) {
            for (var q = open.length - 1; q >= 0; q--) {
              if (tick - open[q].$2 <= 180) {
                done.add(open[q].$2);
                break;
              }
            }
          }
        }
      }
      for (final (p, t) in open) {
        uses[p] = (uses[p] ?? 0) + 1;
        if (done.contains(t)) landed[p] = (landed[p] ?? 0) + 1;
      }
    }
    final buf = StringBuffer('\npower-up            uses  connected\n');
    for (final p in PowerUp.values) {
      final n = uses[p] ?? 0;
      buf.writeln('${p.label.padRight(18)}  ${'$n'.padLeft(4)}  ${n == 0 ? '-' : '${((landed[p] ?? 0) * 100 / n).round()} %'}');
    }
    // ignore: avoid_print
    print(buf);
    for (final p in const [
      PowerUp.apexTrident,
      PowerUp.stingerSwarm,
      PowerUp.helixNova,
      PowerUp.sonarDisruptor,
      PowerUp.pulsenetHook,
    ]) {
      final n = uses[p] ?? 0;
      expect(n, greaterThan(8), reason: '${p.label} rarely used');
      expect((landed[p] ?? 0) / n, greaterThanOrEqualTo(0.7), reason: '${p.label} often does nothing');
    }
    final a = uses[PowerUp.anchorVortex] ?? 0;
    expect((landed[PowerUp.anchorVortex] ?? 0) / a, greaterThanOrEqualTo(0.4), reason: 'Anchor Vortex rarely snares anyone');
  }, timeout: const Timeout(Duration(minutes: 4)));
}
