import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/domain/ranked_rules.dart';

import '../server/battle_room.dart';

void main() {
  BattleQueue ranked(Map<String, double> pilots) {
    final q = BattleQueue(patience: rankedPatience);
    pilots.forEach((id, rating) => q.join(id, 0, rating: rating));
    return q;
  }

  test('the further apart two pilots are, the longer they wait', () {
    for (final (gap, ms) in [
      (0, 25000),
      (225, 25000),
      (300, 40000),
      (400, 60000),
      (3000, 60000),
    ]) {
      final q = ranked({'a': 1000, 'b': 1000.0 + gap});
      expect(q.startsAt('a'), ms, reason: '$gap points');
      expect(q.startsAt('b'), ms);
      expect(q.take(ms - 1), isEmpty);
      expect(q.take(ms), ['a', 'b']);
    }
  });

  test('the closest pilots of a crowd race, the others search on', () {
    final q = ranked({
      'a': 1000, 'far': 1800, 'b': 1010, 'low': 300, //
      'c': 990, 'd': 1050, 'e': 960, 'f': 1080, 'g': 1090,
    });
    expect(q.near('a'), ['a', 'b', 'c', 'd', 'e', 'f']);
    expect(q.take(0), ['a', 'b', 'c', 'd', 'e', 'f']);
    expect(q.waiting, ['far', 'low', 'g']);
    expect(q.startsAt('g'), 60000);
  });

  test('those who agree race at once, whatever their rating', () {
    final q = ranked({'a': 1000, 'b': 2000, 'c': 1500});
    q
      ..vote('a')
      ..vote('b');
    expect(q.take(10), isEmpty);
    q.vote('c');
    expect(q.startsAt('b'), 0);
    expect(q.take(10), ['a', 'b', 'c']);
    expect(q.votes, isEmpty);
  });

  test('time already waited counts for a pilot who searches again', () {
    final q = ranked({'a': 1000})
      ..join('b', 9000, rating: 1000)
      ..join('back', 4000, rating: 1300);
    expect(q.waiting, ['a', 'back', 'b']);
    expect(q.waited('back', 10000), 6000);
    expect(q.take(25000), ['a', 'b']);
    expect(q.length, 1);
  });

  test('any crowd: nobody is left out, and the announced time is kept', () {
    final random = Random(3);
    for (var round = 0; round < 300; round++) {
      final q = BattleQueue(patience: rankedPatience);
      final joined = <String, int>{};
      for (var i = 0, n = 2 + random.nextInt(11); i < n; i++) {
        joined['p$i'] = random.nextInt(20000);
        q.join('p$i', joined['p$i']!, rating: random.nextDouble() * 2500);
      }
      var ms = 20000;
      while (q.length > 1) {
        final said = {for (final id in q.waiting) id: q.startsAt(id)!};
        final first = said.values.reduce(min);
        expect(q.take(first - 1), isEmpty);
        ms = max(ms, first);
        final seats = q.take(ms);
        expect(seats.toSet(), hasLength(seats.length));
        expect(seats.length, inInclusiveRange(2, 6));
        for (final id in seats) {
          expect(ms - joined[id]!, lessThanOrEqualTo(60000));
        }
        expect(q.wait(ms), lessThanOrEqualTo(60000));
        expect(seats.any(q.waiting.contains), isFalse);
      }
    }
  });
}
