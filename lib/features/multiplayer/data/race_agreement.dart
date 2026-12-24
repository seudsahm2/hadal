import 'dart:math' as math;

import 'package:hadal/features/descent/sim/race_rows.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

/// Compares this phone's race with the host's after every frame, before any
/// correction hides a difference.
class RaceAgreement {
  int checked = 0, differed = 0, firstTick = -1;

  /// Largest distance of any hull from where the host has it.
  double furthest = 0;

  /// What differed, by kind and number of frames.
  final kinds = <String, int>{};

  void check(RaceSim sim, Map frame) {
    checked++;
    final mine = raceRows(sim);
    var same = true;
    for (final MapEntry(:key, :value) in mine.entries) {
      final theirs = frame[key];
      if (theirs == null || _same(value, theirs)) continue;
      same = false;
      kinds[key] = (kinds[key] ?? 0) + 1;
      if (key == 'hulls') {
        for (var i = 0; i < value.length; i++) {
          final a = value[i] as List, b = (theirs as List)[i] as List;
          for (var axis = 0; axis < 3; axis++) {
            furthest = math.max(
              furthest,
              ((a[axis] as num) - (b[axis] as num)).abs().toDouble(),
            );
          }
        }
      }
    }
    if (same) return;
    differed++;
    if (firstTick < 0) firstTick = sim.ticks;
  }

  /// For the host's race report. Anything but zero means the two played
  /// different races and the phone had to be moved onto the host's.
  Map<String, int> summary() => {
    'differ': differed,
    if (differed > 0) 'differAt': firstTick,
  };

  static bool _same(Object? a, Object? b) {
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_same(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }

  @override
  String toString() =>
      'same in ${checked - differed} of $checked frames'
      '${differed == 0 ? '' : ', first at tick $firstTick, $kinds, furthest $furthest'}';
}
