import 'package:flutter/widgets.dart';

/// App-wide guard against rapid / overlapping taps on menu buttons.
///
/// Every menu button asks [accept] before firing. One accepted tap closes the
/// gate for a short window, route transitions close it while they animate
/// ([TapGateObserver]) and async actions (ads, restarts, launches) hold it
/// for their whole duration via [run]. Gameplay controls use raw pointer
/// listeners and never touch this.
abstract final class TapGate {
  static final Stopwatch _clock = Stopwatch()..start();

  /// Tests supply their own time so a slow machine cannot reopen the gate.
  @visibleForTesting
  static int Function()? testClock;
  static int get _now => testClock?.call() ?? _clock.elapsedMilliseconds;
  static int _closedUntil = 0;
  static int _busy = 0;

  /// Default lock after an accepted tap.
  static const int tapMs = 420;

  static bool get isOpen =>
      _busy == 0 && _now >= _closedUntil;

  /// True when a tap may fire now; closes the gate for [holdMs].
  static bool accept({int holdMs = tapMs}) {
    if (!isOpen) return false;
    hold(holdMs);
    return true;
  }

  /// Keep the gate closed for at least [ms] from now.
  static void hold(int ms) {
    final t = _now + ms;
    if (t > _closedUntil) _closedUntil = t;
  }

  /// Run [action] exclusively: while it is in flight every other gated tap
  /// and every other [run] is rejected (returns null).
  static Future<T?> run<T>(Future<T> Function() action) async {
    if (_busy > 0) return null;
    _busy++;
    try {
      return await action();
    } finally {
      _busy--;
      hold(250);
    }
  }

  static bool get busy => _busy > 0;

  @visibleForTesting
  static void reset() {
    _closedUntil = 0;
    _busy = 0;
  }
}

/// Closes the [TapGate] while a route animates in or out, so a second tap
/// can't land on the screen that is leaving.
class TapGateObserver extends NavigatorObserver {
  static const int _transitionMs = 480;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      TapGate.hold(_transitionMs);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      TapGate.hold(_transitionMs);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      TapGate.hold(_transitionMs);
}
