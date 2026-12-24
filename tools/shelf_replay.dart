// Offline, reproducible inputs for Shelf regression checks. No account or socket.
import 'dart:convert';
import 'dart:io';
import '../server/battle_room.dart';
import '../server/race_record.dart';

void main(List<String> args) {
  final folder = Directory('build/shelf-replay')..createSync(recursive: true);
  for (final count in [2, 6]) {
    final file = File('${folder.path}/$count.json');
    final ids = List.generate(count, (i) => 'seat$i');
    final seed = 45670 + count;
    final laps = count == 2 ? 1 : 3;
    if (args.contains('--record')) {
      final room = BattleRoom(ids, seed: seed, laps: laps, fairCombat: false);
      final inputs = <List<int>>[], frames = <Object>[];
      for (int tick = 0; !room.finished && tick < 18000; tick++) {
        if (tick % 6 == 0) {
          for (int i = 0; i < count; i++) {
            final buttons = count == 2
                ? 0
                : ((tick % 120 == 0 ? 1 : 0) |
                      (tick % 180 == 0 ? 2 : 0) |
                      (tick % 30 == 0 ? 4 : 0) |
                      (tick % 90 == 0 ? 8 : 0));
            final steer = count == 2 ? 0 : ((tick ~/ 96 + i) % 3 - 1) * 32;
            final cmd = [tick, i, steer, buttons];
            if (room.accept(ids[i], input(cmd))) inputs.add(cmd);
          }
        }
        room.step();
        if (room.finished || tick % 60 == 59) frames.add(room.takeFrame());
      }
      if (!room.finished) throw StateError('Race failed to finish');
      file.writeAsStringSync(
        jsonEncode({
          'seed': seed,
          'laps': laps,
          'inputs': inputs,
          'frames': frames,
        }),
      );
    }
    final data = jsonDecode(file.readAsStringSync()) as Map;
    final commands = data['inputs'] as List, frames = data['frames'] as List;
    for (final hz in [15, 30, 60, 90, 120]) {
      final room = BattleRoom(
        ids,
        seed: data['seed'],
        laps: data['laps'],
        fairCombat: false,
      );
      if (hz == 60) room.recordReplay();
      int cursor = 0, frame = 0, tick = 0;
      for (int vsync = 1; !room.finished && vsync < 300 * hz; vsync++) {
        while (!room.finished && tick < vsync * 60 ~/ hz) {
          while (cursor < commands.length && commands[cursor][0] == tick) {
            final cmd = (commands[cursor++] as List).cast<int>();
            if (!room.accept(ids[cmd[1]], input(cmd))) {
              throw StateError('Input mismatch at $tick');
            }
          }
          room.step();
          tick++;
          if (room.finished || tick % 60 == 0) {
            final actual = room.takeFrame();
            if (jsonEncode(actual) != jsonEncode(frames[frame++])) {
              throw StateError('Replay diverged at $tick, $hz Hz');
            }
          }
        }
      }
      if (!room.finished ||
          cursor != commands.length ||
          frame != frames.length) {
        throw StateError('Incomplete replay');
      }
      if (hz == 60) {
        final record = RaceRecord.finished('replay', room, mode: 'quick');
        if (!RaceRecord.reproduces(record.race, record.inputs!)) {
          throw StateError('Saved inputs did not reproduce the result');
        }
      }
    }
    final events = frames.expand((f) => f['events'] as List);
    stdout.writeln(
      '$count pilots, $laps laps, ${commands.length} accepted inputs, ${events.length} events, ${events.where((e) => e[1].toString().toLowerCase().contains("dragon")).length} guardian events. Five simulation schedules matched.',
    );
  }
}

Map<String, dynamic> input(List<int> cmd) => {
  'type': 'input',
  'seq': cmd[0] + 1,
  'steer': cmd[2] / 100,
  'climb': 0.0,
  'buttons': cmd[3],
};
