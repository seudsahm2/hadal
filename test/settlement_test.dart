import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import '../server/simulated_settlement.dart';
import '../server/battle_room.dart';

BattleRoom race() => BattleRoom(['a', 'b', 'c', 'd', 'e', 'f'], seed: 431);

void finish(BattleRoom room) {
  while (!room.finished && room.sim.ticks < 12000) {
    room.step();
    if (room.sim.ticks % 3 == 0) room.takeFrame();
  }
  expect(room.finished, isTrue);
}

void main() {
  test(
    'lost acknowledgement and 100 retries publish one verified result',
    () async {
      final ledger = SimulatedSettlements();
      final room = race();
      final id = ledger.register(room);
      expect(() => ledger.settle(room), throwsStateError);
      expect(ledger.receipts, isEmpty);
      final packet = <String, dynamic>{
        'type': 'input',
        'seq': 1,
        'steer': 1,
        'climb': 0,
        'buttons': 1,
      };
      expect(room.accept('a', packet), isTrue);
      packet['buttons'] = 0;
      room.neutralize('a');
      finish(room);
      Future<Receipt> deliver({bool loseAck = false}) async {
        final receipt = ledger.settle(room);
        if (loseAck) throw TimeoutException('Lost acknowledgement');
        return receipt;
      }

      await expectLater(
        deliver(loseAck: true),
        throwsA(isA<TimeoutException>()),
      );
      final original = ledger.receipts.single;
      expect(ledger.register(room), id);
      final retries = await Future.wait(List.generate(100, (_) => deliver()));
      expect(retries, everyElement(same(original)));
      expect(ledger.settle(room, cancel: true), same(original));
      expect(
        original.standings.map((r) => r.place),
        room.sim.order.map((i) => room.sim.racers[i].place),
      );
      expect(ledger.postings, hasLength(12));
      for (final pilot in room.members) {
        for (final kind in ['reward', 'rating']) {
          expect(
            ledger.postings,
            contains((match: id, pilot: pilot, kind: kind)),
          );
        }
      }
      expect(original.postings.clear, throwsUnsupportedError);
      expect(original.standings.clear, throwsUnsupportedError);
    },
  );

  test(
    'cancelled partial race stays void and same-seed rematch is independent',
    () {
      final ledger = SimulatedSettlements();
      final room = race();
      expect(() => ledger.settle(room), throwsStateError);
      ledger.register(room);
      room.step();
      final cancelled = ledger.settle(room, cancel: true);
      finish(room);
      expect(room.finished, isTrue);
      expect(ledger.settle(room), same(cancelled));
      expect(cancelled.standings, isEmpty);
      expect(ledger.postings, isEmpty);
      final next = race();
      expect(ledger.register(next), isNot(cancelled.match));
      next.depart(next.members[4], forfeit: false);
      next.depart(next.members[5], forfeit: true);
      finish(next);
      final result = ledger.settle(next);
      expect(result.standings.where((r) => r.place != null), hasLength(4));
      expect(ledger.postings, hasLength(8));
      expect(ledger.postings.every((p) => next.participating(p.pilot)), isTrue);
      expect(ledger.receipts, hasLength(2));
    },
  );
  test('a changed finish is void even if corrected on retry', () {
    final ledger = SimulatedSettlements();
    final room = race();
    room.step();
    expect(() => ledger.register(room), throwsStateError);
    final other = race();
    ledger.register(other);
    finish(other);
    final winner = other.sim.leader;
    final time = winner.finishTime!;
    winner.finishTime = time - .00001;
    final receipt = ledger.settle(other);
    expect(receipt.cancelled, isTrue);
    winner.finishTime = time;
    expect(ledger.settle(other), same(receipt));
    expect(ledger.postings, isEmpty);
    expect(receipt.standings, isEmpty);
  });
}
