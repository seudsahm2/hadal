import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/finish_ledger.dart';
import '../server/battle_room.dart';

BattleRoom grid(List<double> gaps, {int laps = 1, bool combat = true}) {
  final room = BattleRoom(
    ['a', 'b', 'c', 'd', 'e', 'f'],
    seed: 431,
    laps: laps,
    fairCombat: combat,
  );
  final sim = room.sim;
  sim.phase = RacePhase.racing;
  sim.time = 45.0 * laps;
  sim.order.setAll(0, [5, 4, 3, 2, 1, 0]);
  for (final r in sim.racers) {
    r.y = sim.track.finishY - gaps[r.index];
    r.x = (r.index - 2.5) * 80;
    r.vy = 900;
    r.rescueTimer = .25;
    for (int n = 1; n < laps; n++) {
      r.lapSplits.add(n * 45.0);
    }
  }
  return room;
}

BattleSession client(int seat) {
  final c = BattleSession()
    ..stage = BattleStage.loading
    ..count = 6
    ..seat = seat
    ..individualDnf = true
    ..loaded();
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('a rescue after movement cannot change the crossing time', () {
    final room = grid(List.filled(6, 1.0));
    for (final r in room.sim.racers) {
      r.vy = 150;
    }
    room.step();
    for (final r in room.sim.racers) {
      final distance = r.y - r.prevY;
      expect(r.vy * RaceSim.dt, greaterThan(distance));
      expect(r.finishTime, closeTo(45 + RaceSim.dt / distance, 1e-9));
    }
  });

  for (final laps in [1, 3]) {
    for (final combat in [false, true]) {
      test('six-way dead heat, $laps laps, combat $combat', () {
        final gaps = List.filled(6, 5.0);
        final room = grid(gaps, laps: laps, combat: combat);
        room.step();
        expect(room.finished, isTrue);
        expect(room.sim.order, [5, 4, 3, 2, 1, 0]);
        final finish = room.sim.racers.first.finishTime!;
        expect(finish, inInclusiveRange(45.0 * laps, room.sim.time));
        final packet = jsonEncode(room.takeFrame(includeTiming: true));
        for (int seat = 0; seat < 6; seat++) {
          final c = client(seat);
          final sim = grid(gaps, laps: laps, combat: combat).sim;
          c.receivePacket(jsonDecode(packet));
          c.advance(.05, sim, () {});
          expect(c.stage, BattleStage.finished);
          expect(c.order, room.sim.order);
          expect(c.times, List.filled(6, finish));
          expect(c.resultTitle, 'Joint victory');
          for (final r in sim.racers) {
            expect(c.placeOf(r.index), 1);
            expect(r.place, 1);
            expect(room.sim.racers[r.index].place, 1);
            expect(r.lapSplits.last, finish);
          }
        }
      });
    }
  }
  test('one tick separates sub-millisecond crossings and shared second', () {
    const gaps = [8.0, 4.0, 4.0, 3.99, 7.0, 6.0];
    final room = grid(gaps)..step();
    expect(room.sim.order, [3, 2, 1, 5, 4, 0]);
    final frame = jsonEncode(room.takeFrame());
    for (int seat = 0; seat < 6; seat++) {
      final c = client(seat)..receivePacket(jsonDecode(frame));
      final sim = grid(gaps).sim;
      c.advance(.05, sim, () {});
      expect(c.stage, BattleStage.finished);
      expect(c.order.map(c.placeOf), [1, 2, 2, 4, 5, 6]);
      expect(c.times, room.sim.racers.map((r) => r.finishTime));
      expect(c.resultTitle, seat == 3 ? 'Victory' : 'Race complete');
      expect(c.resultTime(3), isNot(c.resultTime(2)));
      expect(c.resultTime(1), c.resultTime(2));
      for (final r in sim.racers) {
        expect(r.place, c.placeOf(r.index));
        expect(r.finishTime, closeTo(45 + gaps[r.index] / r.vy, 1e-9));
      }
    }
  });
  test('queued finish preserves earlier tied places, DNF and forfeit', () {
    const gaps = [4.0, 4.0, 19.0, 20.0, 35.0, 35.0];
    final room = grid(gaps)..step();
    final first = jsonEncode(room.takeFrame());
    room.depart(room.members[4], forfeit: false);
    room.depart(room.members[5], forfeit: true);
    room.step();
    final last = jsonEncode(room.takeFrame());
    final c = client(2)
      ..receivePacket(jsonDecode(first))
      ..receivePacket(jsonDecode(last));
    c.advance(.05, grid(gaps).sim, () {});
    expect(c.stage, BattleStage.finished);
    expect(c.order.map(c.placeOf), [1, 1, 3, 4, null, null]);
    expect(c.resultTime(4), 'DNF');
    expect(c.resultTime(5), 'FORFEIT');
    for (final bad in [null, 45.0001, double.nan, double.infinity, -1, 1000]) {
      final ledger = FinishLedger();
      expect(ledger.accept(jsonDecode(first), 6, {}), isTrue);
      final changed = jsonDecode(last);
      changed['hulls'][1][15] = bad;
      expect(ledger.accept(changed, 6, {4, 5}), isFalse);
    }
  });
  test('invalid results never reach playback', () {
    final room = grid([1, 2, 3, 4, 5, 6])..step();
    final packet = jsonEncode(room.takeFrame());
    for (final order in [
      [0, 0, 2, 3, 4, 5],
      [1, 0, 2, 3, 4, 5],
      [0, 1, 2, 3, 4, 6],
    ]) {
      final c = client(0)..receivePacket(jsonDecode(packet)..['order'] = order);
      expect(c.stage, BattleStage.failed);
      expect(c.times, isEmpty);
    }
  });
}
