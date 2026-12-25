// Compares how Ranked can trade waiting for closer rivals, with the queue the
// host really uses.
//
//   dart --packages=.dart_tool/package_config.json tools/match_sim.dart
//
// Pilots of known rating arrive at random and stay until they race. "Favourite"
// is the average chance of the better pilot in each pair, 50 % being even.
import 'dart:io';
import 'dart:math';

import 'package:hadal/features/multiplayer/domain/ranked_rules.dart';

import '../server/battle_room.dart';

void main() {
  int Function(double) grows(double free, double perSecond, int limit) =>
      (gap) => gap <= free
      ? 0
      : min(limit * 1000, ((gap - free) / perSecond * 1000).round());
  final rules = <(String, int Function(double))>[
    ('first come, first served', (_) => 0),
    ('in use: 100 points, +5 per s, all after 60 s', rankedPatience),
    ('100 points, +10 per s, all after 45 s', grows(100, 10, 45)),
    ('150 points, +10 per s, all after 45 s', grows(150, 10, 45)),
    ('200 points, +20 per s, all after 30 s', grows(200, 20, 30)),
  ];
  for (final perMinute in [2, 6, 20, 60]) {
    stdout.writeln('\n$perMinute pilots per minute');
    stdout.writeln('  wait avg / p95   grid   favourite   200+ apart');
    for (final (name, rule) in rules) {
      final random = Random(7), queue = BattleQueue(patience: rule);
      double normal() =>
          sqrt(-2 * log(1 - random.nextDouble())) *
          cos(2 * pi * random.nextDouble());
      final joined = <String, int>{}, rating = <String, double>{};
      final waits = <int>[];
      var grids = 0, pairs = 0, far = 0, favourite = 0.0;
      // Every tenth of a second, until 4000 pilots have come.
      for (var ms = 0, i = 0; i < 4000; ms += 100) {
        if (random.nextDouble() < perMinute / 600) {
          final id = 'p${i++}';
          joined[id] = ms;
          rating[id] = 1000 + 200 * normal();
          queue.join(id, ms, rating: rating[id]!);
        }
        final seats = queue.take(ms);
        if (seats.isEmpty) continue;
        grids++;
        for (final (n, a) in seats.indexed) {
          waits.add(ms - joined[a]!);
          for (final b in seats.skip(n + 1)) {
            final gap = (rating[a]! - rating[b]!).abs();
            pairs++;
            if (gap > 200) far++;
            favourite += 1 / (1 + pow(10, -gap / 400));
          }
        }
      }
      waits.sort();
      String s(num ms) => (ms / 1000).toStringAsFixed(1).padLeft(5);
      stdout.writeln(
        '  ${s(waits.reduce((a, b) => a + b) / waits.length)} / '
        '${s(waits[waits.length * 95 ~/ 100])}   '
        '${(waits.length / grids).toStringAsFixed(1).padLeft(4)}   '
        '${(100 * favourite / pairs).toStringAsFixed(1).padLeft(7)} %   '
        '${(100 * far / pairs).round().toString().padLeft(8)} %   $name',
      );
    }
  }
}
