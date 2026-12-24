import 'dart:collection';
import 'dart:math' as math;

/// Maps a client's monotonic microseconds to the 60 Hz race timeline.
/// No client timestamp is sent to the host or used to judge an action.
class RaceClockSync {
  static const hz = 60;
  static const staleUs = 1000000;
  static const _windowUs = 2000000;
  static double _ticks(int us) => us * hz / 1000000;
  final _window = Queue<({int at, double transit, double offset})>();
  int _lastUs = -1, _lastFrame = -1;
  int _reserveUntil = -1;
  bool _locked = false;
  double _offset = 0, _transit = 0;

  void reset() {
    _window.clear();
    _locked = false;
    _lastUs = _lastFrame = _reserveUntil = -1;
    _offset = _transit = 0;
  }

  // Called only for a newly acknowledged input. Frame batching is not
  // network time. Input arrival lies within the tick before application.
  void observe(int nowUs, int roundTripUs, int frame, int applied) {
    final wait = frame - applied;
    if (nowUs < 0 ||
        nowUs < _lastUs ||
        frame <= _lastFrame ||
        applied <= 0 ||
        wait < 0 ||
        wait >= 3 ||
        roundTripUs < 0 ||
        roundTripUs > staleUs ||
        _ticks(roundTripUs) + .1 < wait) {
      return;
    }
    if (nowUs - _lastUs > staleUs) reset();
    final transit = math.max(0.0, (_ticks(roundTripUs) - wait - .5) / 2);
    final sample = (
      at: nowUs,
      transit: transit,
      offset: frame + transit - _ticks(nowUs),
    );
    while (_window.isNotEmpty &&
        (nowUs - _window.first.at > _windowUs || _window.length >= 40)) {
      _window.removeFirst();
    }
    _window.add(sample);
    // Lowest-delay exchange is least affected by queued retransmissions.
    var best = sample;
    for (final entry in _window) {
      if (entry.transit < best.transit) best = entry;
    }
    // A delayed exchange may be followed by another retry. Keep one extra
    // packet in reserve for up to three seconds, independent of spike size.
    if (transit > best.transit + 3) _reserveUntil = nowUs + 3000000;
    if (!_locked) {
      _locked = _window.length >= 3;
      _offset = best.offset;
      _transit = best.transit;
    } else {
      // Converge faster on a better path after a delayed first exchange.
      // Even during acquisition, the estimated clock cannot run backwards.
      final limit =
          _ticks(nowUs - _lastUs) * (best.transit < _transit - 1 ? .10 : .02);
      _offset += (best.offset - _offset).clamp(-limit, limit);
      _transit += (best.transit - _transit).clamp(-limit, limit);
    }
    _lastUs = nowUs;
    _lastFrame = frame;
  }

  double? hostTick(int nowUs) {
    if (!_locked || nowUs < _lastUs || nowUs - _lastUs > staleUs) {
      return null;
    }
    return _ticks(nowUs) + _offset;
  }

  // Two three-tick packets plus one tick of jitter above the fastest path.
  double? playbackTarget(int nowUs) {
    final tick = hostTick(nowUs);
    return tick == null
        ? null
        : tick - _transit - 7 - (nowUs < _reserveUntil ? 3 : 0);
  }
}
