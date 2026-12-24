import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/domain/race_awards.dart';

import '../server/battle_room.dart';
import '../server/race_tally.dart';

void main() {
  test('only a clear change of the lead is an overtake', () {
    final sim = BattleRoom(['a', 'b'], seed: 1).sim;
    final tally = RaceTally(2);
    final [a, b] = sim.racers;
    int passes(int seat) => tally.of(sim, seat)['passes']!;
    void at(double gap) {
      a.y = b.y + gap;
      tally.observe(sim);
    }

    // Leaving the grid is not overtaking.
    at(0);
    at(RaceTally.clear + 1);
    expect(passes(0), 0);
    // Side by side, trading noses.
    for (var i = 0; i < 20; i++) {
      at(i.isEven ? 5 : -5);
    }
    expect((passes(0), passes(1)), (0, 0));
    at(-RaceTally.clear - 1);
    expect((passes(0), passes(1)), (0, 1));
    at(RaceTally.clear + 1);
    expect((passes(0), passes(1)), (1, 1));
    // A pilot who is done or gone cannot be overtaken.
    a.finishTime = 50;
    at(-500);
    expect(passes(1), 1);
  });

  test('titles go to finishers and equal counts share them', () {
    const counts = [
      RaceCounts(passes: 2, hits: 1, taken: 5, breaches: 1),
      RaceCounts(passes: 2, hits: 3, taken: 2),
      RaceCounts(passes: 9, hits: 9, taken: 9, escapes: 9),
    ];
    final awards = RaceAwards(counts, [1, 2, null]);
    expect(awards.winners[RaceAward.overtaker], [0, 1]);
    expect(awards.winners[RaceAward.gunner], [1]);
    expect(awards.winners[RaceAward.survivor], [1]);
    expect(awards.winners[RaceAward.escapist], isEmpty);
    expect(awards.mvp, 1);
    // Without any title the better place decides.
    expect(RaceAwards(List.filled(2, const RaceCounts()), [2, 1]).mvp, 1);
  });

  test('unusable counts are ignored', () {
    final good = {
      'passes': 1,
      'hits': 2,
      'taken': 3,
      'breaches': 4,
      'escapes': 5,
    };
    final parsed = RaceCounts.parse([good, good], 2)!.first;
    expect(
      [
        parsed.passes,
        parsed.hits,
        parsed.taken,
        parsed.breaches,
        parsed.escapes,
      ],
      [1, 2, 3, 4, 5],
    );
    for (final bad in [
      null,
      [good],
      [good, 1],
      [
        good,
        {...good, 'hits': -1},
      ],
      [
        good,
        {...good, 'hits': 1.5},
      ],
      [good, <String, int>{}],
    ]) {
      expect(RaceCounts.parse(bad, 2), isNull);
    }
  });

  test('a single one is not counted as several', () {
    expect(RaceAward.escapist.counted(1), '1 guardian escape');
    expect(RaceAward.gunner.counted(3), '3 hits landed');
  });
}
