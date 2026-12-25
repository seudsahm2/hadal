import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

import '../server/battle_room.dart';
import '../server/race_record.dart';
import '../tools/ship_balance.dart' show measure, n;
import 'support/online.dart';

void main() {
  test('online a ship keeps its character, not its power', () {
    double sum(ShipLoadout l) =>
        // Each number back to the rating it was made from.
        (l.cruiseMul - .90) / .17 +
        (l.accelMul - .75) / .55 +
        (l.lateralMul - .88) / .30 +
        (1.2 - l.stunMul) / .5;
    final even = sum(ShipLoadout.of(ShipSpec.rov7));
    for (final a in ShipSpec.all) {
      final fair = ShipLoadout.fair(a);
      expect(sum(fair), closeTo(even + ShipLoadout.fairTrim[a.id]!, 1e-9));
      expect(fair.levels, everyElement(0));
      expect(fair.classIndex, 0);
      expect(fair.ship.special, a.special);
      // Its own strong side stays its strong side.
      final own = a.handling - a.strength;
      if (own.abs() < .1) continue;
      final turn = (fair.lateralMul - .88) / .30;
      final hull = (1.2 - fair.stunMul) / .5;
      expect((turn - hull).sign, own.sign, reason: a.name);
    }
  });

  // A coarse guard. tools/ship_balance.dart measures it properly.
  test('no ship is far ahead or behind online', () async {
    final trims = List.filled(n, double.nan);
    final six = await measure(trims, 400);
    final two = await measure(trims, 1200, seats: 2);
    for (var i = 0; i < n; i++) {
      final name = ShipSpec.all[i].name;
      expect(six.place(i), inInclusiveRange(3.1, 3.9), reason: name);
      expect(two.share(i), inInclusiveRange(.38, .62), reason: '$name, duel');
    }
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('a saved race replays with the ships that were flown', () {
    final room = BattleRoom(
      ['a', 'b', 'c'],
      seed: 9,
      ships: {'a': ShipId.leviathan, 'b': ShipId.dart},
    )..recordReplay();
    expect(room.ships[room.members.indexOf('a')], 'leviathan');
    expect(room.ships[room.members.indexOf('b')], 'dart');
    expect(room.ships[room.members.indexOf('c')], 'rov7');
    while (!room.finished) {
      room.step();
    }
    final record = RaceRecord.finished('id', room, mode: 'quick');
    final wire = jsonDecode(jsonEncode(record.race)) as Map;
    expect(RaceRecord.reproduces(wire, record.inputs!), isTrue);
    expect([for (final s in wire['seats'] as List) s['ship']], room.ships);
  });

  test('every phone flies the ships the pilots chose', () async {
    final trial = await Trial.open(
      3,
      ships: [ShipId.viper, ShipId.manta, ShipId.rov7],
    );
    for (final p in trial.phones) {
      p.load();
    }
    final first = trial.phones.first.session;
    expect(first.ships[first.seat], ShipId.viper);
    for (final p in trial.phones) {
      expect(p.session.ships, first.ships);
      expect(p.session.ships[p.session.seat], p.session.ship);
    }
    await trial.play(600);
    await trial.finish();
    for (final p in trial.phones) {
      expect(p.session.agreement.summary(), {'differ': 0});
    }
  });
}
