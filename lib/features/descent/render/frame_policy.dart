import 'dart:collection';
import 'dart:math' as math;

enum GraphicsPreference { auto, battery, quality }

/// No device identifiers, packet arrival times or simulation state enter this policy.
/// All durations are monotonic microseconds. Raster and UI work overlap.
class FramePolicy {
  FramePolicy({this.mode = GraphicsPreference.auto, int initial = 1}) {
    level = mode == GraphicsPreference.battery
        ? 3
        : mode == GraphicsPreference.quality
        ? 0
        : initial.clamp(0, 3);
    if (mode == GraphicsPreference.battery ||
        (mode == GraphicsPreference.auto && initial >= 3)) {
      target = 30;
    }
  }
  final GraphicsPreference mode;
  late int level;
  int target = 60;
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
    _last = _start = _next = _over = _clear = _hold = 0;
  }

  void _change(String why, int now) {
    if (changes.length == 16) changes.removeAt(0);
    changes.add('L$level · $target Hz · $why');
    _hold = now + 3500000;
    _over = _clear = 0;
    _samples.clear();
  }

  void pressure() {
    level = 4;
    _change('memory pressure', _last);
  }

  void frame(int t, int ui, int raster) {
    if (t <= _last) return;
    final gap = _last == 0 ? 0 : t - _last;
    _last = t;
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
        level++;
      } else if (target == 60) {
        target = 30;
      } else {
        return;
      }
      _change(ui95 >= raster95 ? 'UI pressure' : 'raster pressure', t);
    } else if (_clear != 0 &&
        t - _clear >= 12000000 &&
        mode != GraphicsPreference.battery) {
      if (target == 30) {
        target = 60;
      } else if (level > 0) {
        level--;
      } else {
        return;
      }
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
