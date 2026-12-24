import 'dart:convert';
import 'dart:io';

import 'package:hadal/core/new_uuid.dart';

import '../server/battle_room.dart';
import '../server/race_record.dart';

/// Prints SQL that saves real host records through record_race, so
/// tools/test_database.ps1 checks both sides against each other.
void main() {
  String quote(String? s) =>
      s == null ? 'null' : "'${s.replaceAll("'", "''")}'";
  final out = StringBuffer();
  void check(RaceRecord r, int paid) {
    final call =
        'public.record_race(${quote(r.id)}, ${quote(jsonEncode(r.race))}, ${quote(r.inputs)})';
    out.writeln('''
do \$\$ begin
  if $call <> 'saved' then raise exception 'host record'; end if;
  if $call <> 'duplicate' then raise exception 'host retry'; end if;
  if (select count(*) from public.reward_ledger where race_id = ${quote(r.id)}) <> $paid
    then raise exception 'host rewards'; end if;
end \$\$;''');
  }

  for (var seats = 2; seats <= 6; seats++) {
    BattleRoom room() => BattleRoom([
      for (var i = 1; i <= seats; i++) '00000000-0000-0000-0000-00000000000$i',
    ], seed: 431 + seats)..recordReplay();
    final race = room();
    for (var seq = 0; !race.finished && seq < 12000; seq++) {
      if (seq == 600 && seats > 2)
        race.depart(race.members.last, forfeit: true);
      if (seq % 2 == 0) {
        race.accept(race.members.first, {
          'type': 'input',
          'seq': seq,
          'steer': (seq ~/ 40 % 3 - 1) / 3,
          'climb': 0.1,
          'buttons': 1,
        });
      }
      race.step();
      race.takeFrame();
    }
    check(
      RaceRecord.finished(newUuid(), race, mode: 'quick'),
      seats > 2 ? seats - 1 : seats,
    );
    check(
      RaceRecord.cancelled(
        newUuid(),
        room(),
        mode: 'private',
        reason: 'loading timeout',
      ),
      0,
    );
  }
  stdout.write(out);
}
