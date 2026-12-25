import 'dart:collection';
import 'dart:math' as math;

enum GraphicsPreference { auto, battery, quality }

/// No device identifiers, packet arrival times or simulation state enter this policy.
/// All durations are monotonic microseconds. Raster and UI work overlap.
class FramePolicy {
  FramePolicy({this.mode = GraphicsPreference.auto, int initial = 1}) {
    _level = mode == GraphicsPreference.battery
        ? 3
        : mode == GraphicsPreference.quality
        ? 0
        : initial.clamp(0, 3);
    if (mode == GraphicsPreference.battery ||
        (mode == GraphicsPreference.auto && initial >= 3)) {
      _target = 30;
    }
  }
  final GraphicsPreference mode;
  late int _level;
  int _target = 60;
  int _status = 0, _heat = 0, _cooler = 0;

  /// What the drawing load alone asks for. Heat passes, so a cool phone must
  /// not start its next race with the detail of a hot one.
  int get loadLevel => _level;
  int get level => math.max(_level, const [0, 0, 2, 3, 4][_heat]);
  int get status => _status;
  int get target => _heat >= 3 ? 30 : _target;

  /// Android's thermal status, from 0 for cool to 6 for shutting down. Less
  /// detail makes less heat. From 3 Android itself slows the phone, so the
  /// picture drops to a steady 30 FPS instead of an uneven one.
  void heat(int status) => _status = status.clamp(0, 4);

  /// Rises at once. Falls after the phone stayed cooler for 30 seconds, so the
  /// picture does not keep changing at the border between two states.
  void _followHeat(int t) {
    if (_status >= _heat) _cooler = 0;
    if (_status == _heat) return;
    if (_status < _heat) {
      if (_cooler == 0) _cooler = t;
      if (t - _cooler < 30000000) return;
      _cooler = 0;
    }
    final before = (level, target), warmer = _status > _heat;
    _heat = _status;
    if ((level, target) != before) _change(warmer ? 'warm phone' : 'cooler phone', t);
  }

  double get scenery => const [0.0, .22, .62, .93, 1.0][level];
  int get pixelBudget => const [1350000, 900000, 670000, 470000, 315000][level];
  int height(double aspect, double nativeHeight) {
    final h = math.sqrt(pixelBudget / aspect).floor();
    return math.min(nativeHeight.ceil(), h).clamp(1, 4096);
  }

  final _samples = Queue<({int t, int ui, int gpu, int gap})>();
  final changes = <String>[];
  int _last = 0, _start = 0, _next = 0, _hold = 0, _over = 0, _clear = 0;
  int ui95 = 0, raster95 = 0, interval95 = 0;
  int windows = 0;
  void resetWindow() {
    _samples.clear();
    _last = _start = _next = _over = _clear = _hold = _cooler = 0;
  }

  void _change(String why, int now) {
    if (changes.length == 16) changes.removeAt(0);
    changes.add('L$level · $target Hz · $why');
    _hold = now + 3500000;
    _over = _clear = 0;
    _samples.clear();
  }

  /// Fixed detail at 60 pictures a second, for tools/shelf_profile.dart, which
  /// compares pictures of the same moment.
  void pin(int level) {
    _level = level;
    _target = 60;
  }

  void pressure() {
    _level = 4;
    _change('memory pressure', _last);
  }

  void frame(int t, int ui, int raster) {
    if (t <= _last) return;
    final gap = _last == 0 ? 0 : t - _last;
    _last = t;
    _followHeat(t);
    if (_start == 0) {
      _start = t;
      _next = t + 3000000;
    }
    if (t - _start < 1000000) return;
    _samples.add((t: t, ui: ui, gpu: raster, gap: gap));
    while (_samples.isNotEmpty &&
        (_samples.first.t < t - 2000000 || _samples.length > 360)) {
      _samples.removeFirst();
    }
    if (t < _next || _samples.length < 8) return;
    _next = t + 500000;
    int p95(Iterable<int> values) {
      final sorted = values.toList()..sort();
      return sorted[(sorted.length * .95).ceil() - 1];
    }

    ui95 = p95(_samples.map((s) => s.ui));
    raster95 = p95(_samples.map((s) => s.gpu));
    interval95 = p95(_samples.map((s) => s.gap));
    windows++;
    final budget = 1000000 / target;
    final cost = math.max(ui95, raster95);
    // Long presentation intervals alone can be intentional or OS throttling.
    // Require sustained pressure, not a single missed packet or upload.
    final slow =
        cost > budget * .85 ||
        (interval95 > budget * 1.25 && cost > budget * .62);
    final severe =
        _samples.where((s) => math.max(s.ui, s.gpu) > budget * 1.8).length >=
        _samples.length * .35;
    _over = slow ? _over + 1 : 0;
    final headroom =
        cost < (target == 30 ? 10500 : budget * .58) &&
        interval95 < budget * 1.12;
    if (!headroom) {
      _clear = 0;
    } else if (_clear == 0) {
      _clear = t;
    }
    if (t < _hold) return;
    if (severe || _over >= 2) {
      if (level < 4) {
        _level = level + 1;
      } else if (target == 60) {
        _target = 30;
      } else {
        return;
      }
      _change(ui95 >= raster95 ? 'UI pressure' : 'raster pressure', t);
    } else if (_clear != 0 &&
        t - _clear >= 12000000 &&
        mode != GraphicsPreference.battery) {
      final before = (level, target);
      if (_target == 30) {
        _target = 60;
      } else if (_level > 0) {
        _level--;
      }
      // Heat may still hold the picture where it is.
      if ((level, target) == before) return;
      _change('sustained headroom', t);
    }
  }
}

/// Reuse only the underwater image between deadlines. HUD, controls and
/// physics continue to tick even when rendering the world at half cadence.
class WorldCadence {
  double _elapsed = 0;
  void advance(double dt) {
    _elapsed += dt;
  }

  bool due(int hz, bool hasFrame) {
    if (hz != 30 || !hasFrame) {
      _elapsed = 0;
      return true;
    }
    const period = 1 / 30;
    if (_elapsed + 0.001 < period) return false;
    _elapsed = (_elapsed - period).clamp(0.0, period * .5);
    return true;
  }
}
