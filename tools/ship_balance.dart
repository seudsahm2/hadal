// In-memory only. How even are the eight ships online?
//   dart run tools/ship_balance.dart [races] [raw]   measure
//   dart run tools/ship_balance.dart [races] fit     find new trims
//
// The same scripted pilot flies every ship. Each race has six different
// ships on a shuffled grid, so that no ship profits from its seat. Scripted
// pilots are not people. Saved races name the ship of every seat, so real
// results can correct this later.
import 'dart:io' show Platform, stdout;
import 'dart:isolate';
import 'dart:math' as math;

import 'package:hadal/features/descent/sim/bot_pilot.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

RaceSim fly(int seed, List<ShipLoadout> ships, {bool alone = false}) {
  final sim = RaceSim(
    seed: seed,
    laps: 1,
    authoritative: true,
    fairCombat: true,
    setups: [
      for (final (i, s) in ships.indexed)
        RacerSetup(
          pilot: PilotSpec.nami,
          callsign: 'P$i',
          isHuman: true,
          loadout: s,
        ),
    ],
  );
  final pilots = [
    for (final r in sim.racers)
      BotPilot(r, 2 + (seed + r.index) % 2, seed * 31 + r.index),
  ];
  if (alone) sim.retirePilot(1);
  while (sim.phase != RacePhase.finished && sim.ticks < 60 * 180) {
    for (final p in pilots) {
      if (sim.phase == RacePhase.countdown) {
        p.countdownThink(sim);
      } else if (!p.racer.finished && !p.racer.eliminated) {
        p.think(sim);
      }
    }
    sim.step();
  }
  return sim;
}

const n = 8;

class Score {
  final starts = List.filled(n, 0), wins = List.filled(n, 0);
  final places = List.filled(n, 0.0);
  final hits = List.filled(n, 0), breaches = List.filled(n, 0);
  double place(int i) => places[i] / starts[i];
  double share(int i) => wins[i] / starts[i];
}

Score _races(List<double>? trims, int from, int to, int seats) {
  final loadouts = [
    for (final (i, s) in ShipSpec.all.indexed)
      trims == null
          ? ShipLoadout.of(s)
          : ShipLoadout.fair(s, trim: trims[i].isNaN ? null : trims[i]),
  ];
  final score = Score();
  for (var race = from; race < to; race++) {
    final grid = List.generate(n, (i) => i)..shuffle(math.Random(race));
    final sim = fly(1000 + race, [
      for (final s in grid.take(seats)) loadouts[s],
    ]);
    for (final r in sim.racers) {
      final ship = grid[r.index];
      score.starts[ship]++;
      score.places[ship] += r.place;
      if (r.place == 1) score.wins[ship]++;
      score.hits[ship] += r.hitsLanded;
      score.breaches[ship] += r.breaches;
    }
  }
  return score;
}

Future<Score> measure(
  List<double>? trims,
  int races, {
  int seats = 6,
  int first = 0,
}) async {
  final workers = math.max(1, Platform.numberOfProcessors - 2);
  final parts = await Future.wait([
    for (var w = 0; w < workers; w++)
      Isolate.run(
        () => _races(
          trims,
          first + races * w ~/ workers,
          first + races * (w + 1) ~/ workers,
          seats,
        ),
      ),
  ]);
  final all = Score();
  for (final p in parts) {
    for (var i = 0; i < n; i++) {
      all.starts[i] += p.starts[i];
      all.wins[i] += p.wins[i];
      all.places[i] += p.places[i];
      all.hits[i] += p.hits[i];
      all.breaches[i] += p.breaches[i];
    }
  }
  return all;
}

void report(String title, Score s, int seats) {
  stdout.writeln(
    '$title. An even ship wins ${(100 / seats).toStringAsFixed(1)}% and '
    'finishes ${((seats + 1) / 2).toStringAsFixed(2)} on average.',
  );
  for (var i = 0; i < n; i++) {
    final p = s.share(i);
    final error = 1.96 * math.sqrt(p * (1 - p) / s.starts[i]);
    stdout.writeln(
      '  ${ShipSpec.all[i].name.padRight(17)}'
      ' place ${s.place(i).toStringAsFixed(2)}'
      '  wins ${(p * 100).toStringAsFixed(1).padLeft(4)}%'
      ' ±${(error * 100).toStringAsFixed(1)}'
      '  hits ${(s.hits[i] / s.starts[i]).toStringAsFixed(1)}'
      '  breaches ${(s.breaches[i] / s.starts[i]).toStringAsFixed(2)}',
    );
  }
}

Future<void> main(List<String> args) async {
  final races = args.isEmpty ? 600 : int.parse(args[0]);
  if (args.contains('fit')) {
    var trims = [
      for (final ship in ShipSpec.all) ShipLoadout.fairTrim[ship.id]!,
    ];
    var kept = List.filled(n, 0.0);
    const rounds = 12, settled = 6;
    for (var round = 0; round < rounds; round++) {
      final six = await measure(trims, races, first: round * races);
      final two = await measure(trims, races, seats: 2, first: round * races);
      // How far a ship is behind, as a share of the field, in both sizes.
      final behind = [
        for (var i = 0; i < n; i++)
          ((six.place(i) - 3.5) / 5 + (two.place(i) - 1.5)) / 2,
      ];
      stdout.writeln(
        'round $round, behind in % of the field: '
        '${[for (final b in behind) (b * 100).toStringAsFixed(1)]}',
      );
      final next = [
        for (var i = 0; i < n; i++)
          trims[i] + behind[i] * .5 / (1 + round * .3),
      ];
      // Only differences matter. Keep the pace of the whole field.
      final middle = next.reduce((a, b) => a + b) / n;
      trims = [for (final t in next) t - middle];
      // The last rounds only move by chance, so their mean is the answer.
      if (round >= rounds - settled) {
        kept = [for (var i = 0; i < n; i++) kept[i] + trims[i] / settled];
      }
    }
    stdout.writeln('trims ${[for (final t in kept) t.toStringAsFixed(3)]}');
    return;
  }
  final raw = args.contains('raw');
  final trims = raw ? null : List.filled(n, double.nan);
  for (final seats in [6, 2]) {
    report(
      '${raw ? 'raw' : 'fair'}, $races races of $seats',
      await measure(trims, races, seats: seats, first: 900000),
      seats,
    );
  }
}
