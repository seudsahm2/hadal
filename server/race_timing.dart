import 'dart:convert';
import 'dart:math' as math;

import 'package:hadal/features/multiplayer/data/race_timing.dart';

/// Host side of the stage timing for one room. Seats only, no identities.
class HostTiming {
  HostTiming(int seats)
    : arrived = List.filled(seats, -1),
      _gaps = List.generate(seats, (_) => <int>[]);

  /// Arrival of the newest accepted control per seat, sent back to clients.
  final List<int> arrived;
  final List<List<int>> _gaps;
  final _late = <int>[], _encode = <int>[], _bytes = <int>[];

  void input(int seat, int us) {
    final last = arrived[seat];
    if (last >= 0) _keep(_gaps[seat], us - last);
    arrived[seat] = us;
  }

  /// A detached pilot's return is not an input gap.
  void detach(int seat) => arrived[seat] = -1;

  void lateness(int us) => _keep(_late, us);
  void frame(int encodeUs, int bytes) {
    _keep(_encode, encodeUs);
    _keep(_bytes, bytes);
  }

  static void _keep(List<int> list, int value) {
    if (list.length < 20000) list.add(value);
  }

  static double _ms(int us) => us < 0 ? -1 : (us / 100).round() / 10;

  Map<String, Object> summary() => {
    'tickLate95': _ms(RaceTiming.percentile(_late, .95)),
    'tickLateMax': _ms(_late.fold<int>(0, math.max)),
    'encode95': _ms(RaceTiming.percentile(_encode, .95)),
    'frameBytes50': RaceTiming.percentile(_bytes, .5),
    'frameBytesMax': _bytes.fold<int>(0, math.max),
    'inputGap95': [for (final g in _gaps) _ms(RaceTiming.percentile(g, .95))],
    'inputGapMax': [for (final g in _gaps) _ms(g.fold<int>(0, math.max))],
  };

  /// Accept only a flat map of small whole numbers from a client.
  static String? clientReport(Object? data) {
    if (data is! Map || data.isEmpty || data.length > 24) return null;
    for (final e in data.entries) {
      final key = e.key, value = e.value;
      if (key is! String ||
          !RegExp(r'^[a-zA-Z0-9]{1,12}$').hasMatch(key) ||
          value is! int ||
          value < -1 ||
          value > 10000000) {
        return null;
      }
    }
    return jsonEncode(data);
  }
}
