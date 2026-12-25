import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_rows.dart';
import 'package:hadal/features/descent/sim/race_rules.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';
import 'package:hadal/features/multiplayer/data/race_agreement.dart';

import '../server/battle_room.dart';
import '../server/seat_tickets.dart';

/// Every shared number of a whole race with scripted pilots, as one number.
int fingerprint(int seed, int pilots) {
  final names = [for (var i = 0; i < pilots; i++) 'pilot$i'];
  final room = BattleRoom(names, seed: seed);
  final hands = math.Random(seed);
  var hash = 0x811c9dc5;
  while (!room.finished) {
    if (room.sim.ticks % 12 == 0) {
      for (final name in names) {
        room.accept(name, {
          'type': 'input',
          'seq': room.sim.ticks,
          'steer': hands.nextInt(17) / 8 - 1,
          'climb': hands.nextInt(17) / 8 - 1,
          'buttons': hands.nextInt(32),
          if (hands.nextInt(6) == 0)
            'move': hands.nextInt(FlightMove.values.length),
        });
      }
    }
    room.step();
    if (room.sim.ticks % 3 != 0 && !room.finished) continue;
    room.takeFrame();
    for (final unit in jsonEncode(raceRows(room.sim)).codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
  }
  // Saved with the race and paid out, so a replay must repeat them too.
  for (final r in room.sim.racers) {
    for (final n in [r.lumen, r.escapes]) {
      hash = ((hash ^ n) * 0x01000193) & 0xffffffff;
    }
  }
  return hash;
}

void main() {
  test('the simulation still plays the races of its rules number', () {
    // Changed on purpose? Raise raceRules and pin the new numbers, or phones
    // and hosts of different versions would play different races together.
    expect(
      [raceRules, fingerprint(11, 6), fingerprint(29, 2), fingerprint(73, 4)],
      [4, 542628987, 3022360605, 394727259],
    );
  });

  test('phones and host carry the rules number in their build', () {
    expect(BattleTransport.build, SeatTickets.build);
    expect(raceBuild, endsWith('.$raceRules'));
  });

  test('a race that parts from the host is noticed and reported', () {
    final host = BattleRoom(['a', 'b'], seed: 5);
    final phone = BattleRoom(['a', 'b'], seed: 5);
    final agreement = RaceAgreement();
    void play() {
      for (var i = 0; i < 3; i++) {
        host.step();
        phone.step();
      }
      // The frame goes through text on its way, which must not cost a digit.
      final frame = jsonDecode(jsonEncode(host.takeFrame())) as Map;
      agreement.check(phone.sim, frame);
    }

    while (host.sim.ticks < 600) {
      play();
    }
    expect(agreement.summary(), {'differ': 0});
    phone.sim.racers[1].x += 1e-13;
    play();
    expect(agreement.summary(), {'differ': 1, 'differAt': 603});
    expect(agreement.kinds, {'hulls': 1});
  });
}
