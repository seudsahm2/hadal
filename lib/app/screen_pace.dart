import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Decides when the next picture may be drawn. Menus move slowly, so they get
/// every second picture of a 60 Hz screen while nobody touches it. A race at
/// 30 FPS gets the same, because the pictures in between would only show the
/// same water again. That halves the work and the heat.
class ScreenPace {
  /// Races ask for every picture. More than one can be open for a moment.
  int _races = 0;
  void claim() => _races++;
  void release() => _races--;

  /// The race draws its world 30 times a second. Touches do not change that.
  /// The controls are read and sent on their own time, not with the picture.
  bool halved = false;
  bool get _steady => _races > 0 && halved;

  /// Long enough for a list to stop and a new screen to slide in.
  static const awake = Duration(seconds: 2);

  /// Asked for this long after the last picture, the next one comes 33 ms after
  /// it on 60 Hz and never later than that on faster screens.
  static const rest = Duration(milliseconds: 20);

  Duration _touched = Duration.zero, _drawn = Duration.zero;

  /// True when a picture must follow at once.
  bool touched(Duration now) {
    _touched = now;
    return !_steady;
  }

  void drawn(Duration now) => _drawn = now;

  /// How long to wait before asking for the next picture.
  Duration wait(Duration now) {
    if (!_steady && (_races > 0 || now - _touched < awake)) {
      return Duration.zero;
    }
    final left = rest - (now - _drawn);
    return left.isNegative ? Duration.zero : left;
  }
}

/// Flutter's own binding, only with [ScreenPace] in front of the screen.
class HadalBinding extends WidgetsFlutterBinding {
  static final pace = ScreenPace();
  static final _clock = Stopwatch()..start();

  static void ensureInitialized() {
    pace.touched(_clock.elapsed);
    HadalBinding();
  }

  Timer? _next;

  @override
  void scheduleFrame() {
    if (_next != null || hasScheduledFrame || !framesEnabled) return;
    final wait = pace.wait(_clock.elapsed);
    if (wait == Duration.zero) return super.scheduleFrame();
    _next = Timer(wait, _draw);
  }

  void _draw() {
    _next?.cancel();
    _next = null;
    super.scheduleFrame();
  }

  @override
  void handleBeginFrame(Duration? rawTimeStamp) {
    pace.drawn(_clock.elapsed);
    super.handleBeginFrame(rawTimeStamp);
  }

  @override
  void handlePointerEvent(PointerEvent event) {
    if (pace.touched(_clock.elapsed) && _next != null) _draw();
    super.handlePointerEvent(event);
  }
}
