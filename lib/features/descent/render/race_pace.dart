import 'dart:math' as math;

import 'package:hadal/core/storage/hadal_storage_service.dart';

import '../sim/race_entities.dart';
import '../sim/race_rules.dart';
import '../sim/race_sim.dart';

/// Remembers when every pilot first reached each part of the course. The gaps
/// in seconds and the comparison with the best run come from that. It reads
/// the race and never changes it.
class RacePace {
  RacePace(this.sim) {
    sample();
  }
  final RaceSim sim;
  static const _step = 150.0;

  /// The best run is compared at each quarter of the race.
  static const quarters = 4;
  late final _marks = [for (final _ in sim.racers) <double>[]];
  late final _y = [for (final r in sim.racers) r.y];
  double _at = 0;
  bool _whole = true;

  double get _start => sim.track.startY;

  void sample() {
    final now = sim.time;
    // Most of the race was played at once after a lost connection. The gaps
    // are still right, but the quarters would only be guessed.
    if (now - _at > .5) _whole = false;
    for (final (i, r) in sim.racers.indexed) {
      final marks = _marks[i];
      while (_start + marks.length * _step <= r.y) {
        final y = _start + marks.length * _step;
        final part = r.y <= _y[i] ? 1.0 : (y - _y[i]) / (r.y - _y[i]);
        marks.add(_at + (now - _at) * part.clamp(0.0, 1.0));
      }
      _y[i] = r.y;
    }
    _at = now;
  }

  double? _reached(int racer, double y) {
    final marks = _marks[racer];
    final at = (y - _start) / _step, k = at.floor();
    if (k < 0 || k >= marks.length) return null;
    final (nextY, next) = k + 1 < marks.length
        ? (_start + (k + 1) * _step, marks[k + 1])
        : (_y[racer], _at);
    final from = _start + k * _step;
    if (nextY <= from) return marks[k];
    return marks[k] +
        (next - marks[k]) * ((y - from) / (nextY - from)).clamp(0.0, 1.0);
  }

  /// How long ago [ahead] was where [behind] is now.
  double? gap(Racer ahead, Racer behind) {
    final then = _reached(ahead.index, _y[behind.index]);
    return then == null ? null : math.max(0, _at - then);
  }

  /// The seconds after which [r] had passed each quarter so far.
  List<double> passed(Racer r) => [
    for (var q = 1; q < quarters; q++)
      ?_reached(
        r.index,
        _start + (sim.track.finishY - _start) * q / quarters,
      ),
    ?r.finishTime,
  ];

  /// A finished run that was watched from start to finish.
  List<double>? run(Racer r) {
    if (!_whole || !r.finished) return null;
    final times = passed(r);
    return times.length == quarters ? times : null;
  }
}

/// The pilot's best run on this phone. Kept apart for each number of laps and
/// for online races, where everyone has the same ship. New race rules start a
/// new record, because times under other rules cannot be compared.
class PaceRecords {
  static const key = 'shelf_pace_v1';
  static String slot({required bool online, required int laps}) =>
      '$raceRules:${online ? 'online' : 'offline'}:$laps';

  static List<double>? best(String slot) {
    final saved = HadalStorageService.instance.readMap(key)?[slot];
    if (saved is! List || saved.length != RacePace.quarters) return null;
    final times = [for (final t in saved) (t as num).toDouble()];
    return times;
  }

  static Future<void> keep(String slot, List<double> run) async {
    final old = best(slot);
    if (old != null && old.last <= run.last) return;
    final all = HadalStorageService.instance.readMap(key) ?? const {};
    await HadalStorageService.instance.writeMap(key, {
      // Records under earlier rules would only take up space.
      for (final e in all.entries)
        if ('${e.key}'.startsWith('$raceRules:')) '${e.key}': e.value,
      slot: run,
    });
  }
}
