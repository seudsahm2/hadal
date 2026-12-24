import 'dart:math' as math;

/// Splits the delay of a control into stages for one race. Diagnostic only.
///
/// Host stamps use the host's own monotonic clock, so the two directions are
/// each measured relative to their fastest exchange in the race. The time held
/// by the host and the round trip are exact. Never feeds playback or judging.
class RaceTiming {
  static const _limit = 4000;
  static const stallUs = 50000;
  final _exchanges = <({int trip, int up, int hold, int down})>[];
  final _arrivals = <int, ({int at, List<int> sent})>{};
  final _buffer = <int>[], _visible = <int>[], _stalls = <int>[];
  int? _lastStep;
  // What the pilot saw. A network stall hidden by gliding is not a hold.
  ({double tick, int us})? _lastShown;
  int _hold = 0, _holds = 0, _holdMax = 0;
  double _jump = 0;

  /// Forget anything spanning a pause, a hidden app or a reconnect.
  void breakWindow() {
    _arrivals.clear();
    _lastStep = null;
    _lastShown = null;
    _hold = 0;
  }

  /// Call once per display update with the displayed race time in ticks.
  void shown(double tick, int us) {
    final last = _lastShown;
    _lastShown = (tick: tick, us: us);
    if (last == null || us <= last.us) return;
    final moved = tick - last.tick, passed = us - last.us;
    _jump = math.max(_jump, moved - passed * 60 / 1e6);
    if (moved * 1e6 / 60 >= passed * .25) {
      _hold = 0;
      return;
    }
    final before = _hold;
    _hold += passed;
    if (before <= stallUs && _hold > stallUs) _holds++;
    _holdMax = math.max(_holdMax, _hold);
  }

  void received(int tick, int us, {
    List<int> sent = const [],
    Object? host,
    int seat = 0,
  }) {
    if (_arrivals.length < 200) _arrivals[tick] = (at: us, sent: sent);
    if (sent.isEmpty ||
        _exchanges.length >= _limit ||
        host is! List ||
        host.length != 2 ||
        host[0] is! int ||
        host[1] is! List ||
        seat >= (host[1] as List).length ||
        host[1][seat] is! int) {
      return;
    }
    final left = host[0] as int, arrived = host[1][seat] as int;
    final hold = left - arrived;
    if (arrived < 0 || hold < 0) return;
    for (final at in sent) {
      if (hold > us - at) continue;
      _exchanges.add((
        trip: us - at,
        up: arrived - at,
        hold: hold,
        down: us - left,
      ));
    }
  }

  /// Call after the last step of a packet has been simulated.
  void played(int tick, int us) {
    final arrival = _arrivals.remove(tick);
    if (arrival == null || _buffer.length >= _limit) return;
    _buffer.add(us - arrival.at);
    for (final at in arrival.sent) {
      _visible.add(us - at);
    }
  }

  /// Call once per display update that advanced the race.
  void stepped(int us) {
    final last = _lastStep;
    if (last != null && us - last > stallUs && _stalls.length < _limit) {
      _stalls.add(us - last);
    }
    _lastStep = us;
  }

  static int percentile(List<int> samples, double p) {
    if (samples.isEmpty) return -1;
    final sorted = List<int>.of(samples)..sort();
    return sorted[math.max(0, (sorted.length * p).ceil() - 1)];
  }

  static int _ms(num us) => us < 0 ? -1 : (us / 1000).round();

  /// Milliseconds and counts only. No names, tickets or room codes.
  Map<String, int> summary() {
    final out = <String, int>{
      'n': _exchanges.length,
      'buffer95': _ms(percentile(_buffer, .95)),
      'screen50': _ms(percentile(_visible, .5)),
      'screen95': _ms(percentile(_visible, .95)),
      'stalls': _stalls.length,
      'stallMax': _ms(_stalls.fold<int>(0, math.max)),
      'stallSum': _ms(_stalls.fold<int>(0, (a, b) => a + b)),
      'seen': _holds,
      'seenMax': _ms(_holdMax),
      'jumpTicks': _jump.round(),
    };
    if (_exchanges.isEmpty) return out;
    final up = _exchanges.map((e) => e.up).reduce(math.min);
    final down = _exchanges.map((e) => e.down).reduce(math.min);
    List<int> pick(int Function(({int trip, int up, int hold, int down})) f) =>
        [for (final e in _exchanges) f(e)];
    final slow = List.of(_exchanges)..sort((a, b) => b.trip.compareTo(a.trip));
    final worst = slow.take((slow.length * .05).ceil()).toList();
    int mean(int Function(({int trip, int up, int hold, int down})) f) =>
        _ms(worst.map(f).reduce((a, b) => a + b) / worst.length);
    return out..addAll({
      'trip50': _ms(percentile(pick((e) => e.trip), .5)),
      'trip95': _ms(percentile(pick((e) => e.trip), .95)),
      // Fastest upload plus fastest download. The path's floor.
      'floor': _ms(up + down),
      'up95': _ms(percentile(pick((e) => e.up - up), .95)),
      'hold95': _ms(percentile(pick((e) => e.hold), .95)),
      'down95': _ms(percentile(pick((e) => e.down - down), .95)),
      // Average split of the slowest 5% of exchanges.
      'slowUp': mean((e) => e.up - up),
      'slowHold': mean((e) => e.hold),
      'slowDown': mean((e) => e.down - down),
    });
  }

  String report() {
    final s = summary();
    if (_buffer.isEmpty) return '';
    final split = _exchanges.isEmpty
        ? ''
        : 'Slowest replies   upload ${s['slowUp']}  ·  server ${s['slowHold']}  ·  download ${s['slowDown']}\n';
    return '$split'
        'Buffer wait ${s['buffer95']}  ·  Input to screen ${s['screen95']}\n'
        'Gaps ${s['stalls']}  ·  longest ${s['stallMax']} ms\n'
        'Visible freezes ${s['seen']}  ·  longest ${s['seenMax']} ms\n';
  }
}
