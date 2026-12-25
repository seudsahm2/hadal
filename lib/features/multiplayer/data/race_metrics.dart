import 'dart:collection';
import 'dart:math' as math;

import '../../descent/render/frame_policy.dart';
import 'race_clock_sync.dart';
import 'race_timing.dart';

/// Bounded, per-race measurements shared by all arenas and art sets.
class RaceMetrics {
  RaceMetrics({int Function()? monotonicUs}) : _monotonicUs = monotonicUs;
  final int Function()? _monotonicUs;
  int get _now => _monotonicUs?.call() ?? _clock.elapsedMicroseconds;
  final _sync = RaceClockSync();
  final timing = RaceTiming();
  void played(int tick) => timing.played(tick, _now);
  void stepped() => timing.stepped(_now);
  void shown(double tick) => timing.shown(tick, _now);
  double? get estimatedHostTick => _sync.hostTick(_now);
  double? get playbackTarget => _sync.playbackTarget(_now);
  FramePolicy? policy;
  int worldDraws = 0, maxBuffered = 0, starvedFrames = 0;
  void breakWindow() {
    _lastFrame = null;
    _lastPacket = null;
    _sent.clear();
    _sync.reset();
    _replies.clear();
    timing.breakWindow();
  }

  final _clock = Stopwatch()..start();
  final _sent = <int, int>{};
  final _acks = <int>[],
      _packets = <int>[],
      _ui = <int>[],
      _raster = <int>[],
      _frames = <int>[];
  int? _lastPacket, _lastFrame;
  final _replies = Queue<int>();

  /// The quickest of the last replies in milliseconds. The slower ones waited
  /// for the host's next frame, so they say less about the connection.
  int? get ping => _replies.isEmpty ? null : _replies.reduce(math.min);

  /// From 0 without an answer to 4. The middle of the last replies decides,
  /// because that is what the pilot feels.
  int get signal {
    if (_replies.isEmpty || silentMs > 800) return 0;
    final middle = (_replies.toList()..sort())[_replies.length ~/ 2];
    return middle < 130
        ? 4
        : middle < 220
        ? 3
        : middle < 400
        ? 2
        : 1;
  }

  int get silentMs => _lastPacket == null ? 0 : _now ~/ 1000 - _lastPacket!;
  void sent(int seq) {
    if (_sent.length >= 128) _sent.remove(_sent.keys.first);
    _sent[seq] = _now;
  }

  void received(
    int ack, {
    int? tick,
    int? applied,
    Object? host,
    int seat = 0,
  }) {
    final us = _now;
    final now = us ~/ 1000;
    if (_lastPacket != null && _packets.length < 4000) {
      _packets.add(now - _lastPacket!);
    }
    _lastPacket = now;
    final start = _sent[ack];
    if (tick != null) {
      timing.received(
        tick,
        us,
        // A stalled upload lands as one burst and only its newest control is
        // acknowledged. Every control it carried waited, so count them all.
        sent: applied == null || start == null
            ? const []
            : [
                for (final e in _sent.entries)
                  if (e.key <= ack) e.value,
              ],
        host: host,
        seat: seat,
      );
    }
    if (start != null) {
      if (_acks.length < 4000) _acks.add(now - start ~/ 1000);
      _replies.add(now - start ~/ 1000);
      if (_replies.length > 20) _replies.removeFirst();
      if (tick != null && applied != null) {
        _sync.observe(us, us - start, tick, applied);
      }
    }
    _sent.removeWhere((key, _) => key <= ack);
  }

  void frame(int stamp, int ui, int raster) {
    if (_frames.length >= 24000) return;
    if (_lastFrame != null && stamp > _lastFrame!) {
      _frames.add(stamp - _lastFrame!);
    }
    _lastFrame = stamp;
    _ui.add(ui);
    _raster.add(raster);
  }

  String _p95(List<int> samples, [int divisor = 1]) {
    if (samples.isEmpty) return '—';
    final sorted = List<int>.of(samples)..sort();
    return (sorted[(sorted.length * .95).ceil() - 1] / divisor).toStringAsFixed(
      divisor == 1 ? 0 : 1,
    );
  }

  bool get hasSample => _frames.length >= 30;

  String _median(List<int> values) {
    if (values.isEmpty) return '—';
    final sorted = List<int>.of(values)..sort();
    return (sorted[sorted.length ~/ 2] / 1000).toStringAsFixed(1);
  }

  String report(int seed) {
    final fps = _frames.isEmpty
        ? '—'
        : (_frames.length * 1000000 / _frames.reduce((a, b) => a + b))
              .toStringAsFixed(1);
    final p = policy;
    final elapsed = _frames.fold<int>(0, (a, b) => a + b);
    final world = elapsed == 0
        ? '—'
        : (worldDraws * 1000000 / elapsed).toStringAsFixed(1);
    final details = p == null
        ? ''
        : '\nWorld $world FPS  ·  ${p.mode.name}  L${p.level}  ·  ${p.target} target  ·  Heat ${p.status}\n${p.changes.isEmpty ? 'Balanced load' : p.changes.last}';
    final network = _packets.isEmpty
        ? ''
        : 'Input to server reply ${_p95(_acks)}\nPacket interval ${_p95(_packets)}\nPeak buffered ticks $maxBuffered  ·  Empty frames $starvedFrames\n${timing.report()}';
    return 'Course $seed  •  $fps FPS\n'
        'Median UI ${_median(_ui)}  ·  Raster ${_median(_raster)} ms\n'
        '95th percentile in milliseconds\n'
        'UI ${_p95(_ui, 1000)}   •   Raster ${_p95(_raster, 1000)}\n'
        '$network'
        'Gaps >50 / >100 ms   ${_frames.where((v) => v > 50000).length} / ${_frames.where((v) => v > 100000).length}\n'
        '$details';
  }
}
