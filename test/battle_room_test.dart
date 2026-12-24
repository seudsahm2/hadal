import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import '../server/battle_room.dart';

Map<String, Object> controls(int sequence, {num steer = 0, int buttons = 0}) =>
    {
      'type': 'input',
      'seq': sequence,
      'steer': steer,
      'climb': 0,
      'buttons': buttons,
    };

void main() {
  test('departure is applied once, at the correct substep, without a time', () {
    final room = BattleRoom(['a', 'b'], seed: 31);
    final seat = room.members.indexOf('a');
    final pilot = room.sim.racers[seat];
    room.step();
    room.step();
    expect(room.accept('a', controls(1, steer: 1, buttons: 15)), isTrue);
    room.sim.shots.first
      ..active = true
      ..owner = seat;
    room.depart('a', forfeit: true);
    room.depart('a', forfeit: false);
    expect(room.accept('a', controls(2)), isFalse);
    expect(room.sim.shots.first.active, isFalse);
    final y = pilot.y;
    room.step();
    expect(room.takeFrame()['retired'], [[2, seat, true]]);
    expect(pilot.eliminated, isTrue);
    expect(pilot.steer, 0);
    for (var i = 0; i < 360; i++) {
      room.step();
    }
    expect(pilot.y, y);
    expect(pilot.finishTime, isNull);
    expect(room.takeFrame().containsKey('retired'), isFalse);
    expect(room.finished, isFalse);
    expect(room.sim.order.last, seat);
  });

  test('leaving after crossing keeps the earned finish', () {
    final room = BattleRoom(['a', 'b'], seed: 31);
    final racer = room.sim.racers[room.members.indexOf('b')];
    racer.finishTime = 40.5;
    room.depart('b', forfeit: true);
    expect(racer.eliminated, isFalse);
    expect(racer.finishTime, 40.5);
    expect(room.takeFrame().containsKey('retired'), isFalse);
    expect(room.participating('b'), isFalse);
    room.depart('a', forfeit: false);
    expect(room.empty, isTrue);
  });

  test(
    'queue waits for real rivals and admits 2-6 without duplicate seats',
    () {
      for (var n = 2; n <= 6; n++) {
        final q = BattleQueue();
        for (var i = 0; i < n; i++) {
          expect(q.join('p$i', 0), isTrue);
        }
        expect(q.join('p0', 12), isFalse);
        final begin = n < 4
            ? 25000
            : n < 6
            ? 4500
            : 0;
        if (begin > 0) expect(q.take(begin - 1), isEmpty);
        expect(q.take(begin).toSet(), hasLength(n));
        expect(q.take(60000), isEmpty);
      }
      final q = BattleQueue()
        ..join('a', 0)
        ..join('b', 1)
        ..cancel('b');
      expect(q.take(60000), isEmpty);
      q.join('b', 60001);
      expect(q.take(60002), ['a', 'b']);
      for (var i = 0; i < 7; i++) {
        q.join('x$i', 61000);
      }
      expect(q.take(61001), hasLength(6));
      expect(q.length, 1);
    },
  );

  test(
    'invalid roster, authority injection, bad axes and stale samples fail',
    () {
      for (final seats in [
        ['a'],
        ['a', 'a'],
        List.generate(7, (i) => 's$i'),
      ]) {
        expect(() => BattleRoom(seats, seed: 41), throwsArgumentError);
      }
      final room = BattleRoom(['a', 'b'], seed: 41);
      expect(room.accept('unknown', controls(0)), isFalse);
      for (final axis in [1.1, -2, double.nan, double.infinity]) {
        expect(room.accept('a', controls(0, steer: axis)), isFalse);
      }
      for (final key in ['seat', 'lumen', 'hull', 'position', 'finishTime']) {
        expect(room.accept('a', {...controls(0), key: 123}), isFalse);
      }
      expect(room.accept('a', controls(0, buttons: 32)), isFalse);
      while (room.sim.phase == RacePhase.countdown) {
        room.step();
      }
      expect(room.accept('a', controls(2, steer: .9, buttons: 2)), isTrue);
      expect(room.accept('a', controls(2)), isFalse);
      expect(room.accept('a', controls(1)), isFalse);
      expect(room.accept('a', controls(3, steer: .6)), isTrue);
      room.step();
      final sub = room.sim.racers[room.members.indexOf('a')];
      expect(sub.rolling, isTrue);
      expect(sub.steer, .6);
      for (var i = 0; i < 16; i++) {
        room.step();
      }
      expect(sub.steer, 0);
      expect(room.takeFrame()['ack'], contains(3));
    },
  );

  test(
    'equal grids and identical replays for 2-6 live seats, one to three laps',
    () {
      for (var count = 2; count <= 6; count++) {
        final ids = List.generate(count, (i) => 'pilot-$i');
        final laps = 1 + count % 3;
        BattleRoom create() => BattleRoom(ids, seed: 233 + count, laps: laps);
        final room = create(), replay = create();
        final sim = room.sim;
        expect(sim.human, isNull);
        expect(sim.racers.map((r) => r.y).toSet(), hasLength(1));
        expect(sim.racers.map((r) => r.x).toSet(), hasLength(count));
        expect(sim.racers.every((r) => r.isHuman), isTrue);
        var first = -1;
        for (var i = 0; i < 60 * 260 && !room.finished; i++) {
          if (i % 6 == 0) {
            for (var j = 0; j < count; j++) {
              final data = controls(
                i,
                steer: ((i ~/ 120 + j) % 3 - 1) * .25,
                buttons: i % 180 == 0 ? 2 : 0,
              );
              room.accept(ids[j], data);
              replay.accept(ids[j], data);
            }
          }
          room.step();
          replay.step();
          if (i % 60 == 0 || room.finished) {
            expect(
              jsonEncode(room.takeFrame()),
              jsonEncode(replay.takeFrame()),
            );
          }
          if (first < 0 && sim.racers.any((r) => r.finished)) first = i;
        }
        expect(room.finished, isTrue);
        expect(sim.ticks, greaterThan(first + 1));
        expect(
          sim.racers.every((r) => r.finished && r.lapSplits.length == laps),
          isTrue,
        );
        expect(room.accept(ids.first, controls(90000)), isFalse);
        for (var i = 1; i < count; i++) {
          expect(
            sim.racers[sim.order[i - 1]].finishTime!,
            lessThanOrEqualTo(sim.racers[sim.order[i]].finishTime!),
          );
        }
      }
    },
  );
}
