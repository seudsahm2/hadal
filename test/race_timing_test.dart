import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/data/race_timing.dart';
import '../server/race_timing.dart';

void main() {
  // The host clock is deliberately far from the client's.
  const skew = 7000000000;
  void exchange(RaceTiming t, int i, int up, int hold, int down) {
    final sent = i * 1000000;
    final arrived = sent + up + skew;
    final left = arrived + hold;
    t.received(
      i * 3,
      sent + up + hold + down,
      sent: [sent],
      host: [
        left,
        [-1, arrived],
      ],
      seat: 1,
    );
  }

  test('delay is charged to the stage that caused it', () {
    final t = RaceTiming();
    for (var i = 1; i <= 100; i++) {
      exchange(t, i, i > 95 ? 900000 : 40000, 10000, 60000);
    }
    var s = t.summary();
    expect(s['floor'], 100);
    expect(s['trip50'], 110);
    expect([s['slowUp'], s['slowHold'], s['slowDown']], [860, 10, 0]);

    final d = RaceTiming();
    for (var i = 1; i <= 100; i++) {
      exchange(d, i, 40000, 10000, i > 95 ? 700000 : 60000);
    }
    s = d.summary();
    expect([s['slowUp'], s['slowHold'], s['slowDown']], [0, 10, 640]);
    expect(d.report(), isEmpty, reason: 'nothing played yet');
  });

  test('buffer wait, freezes and pauses stay separate', () {
    final t = RaceTiming();
    t.received(3, 1000000, sent: [900000]);
    t.played(3, 1080000);
    t
      ..stepped(1000000)
      ..stepped(1033000)
      ..stepped(1433000);
    t.breakWindow();
    t.stepped(9000000);
    final s = t.summary();
    expect(s['buffer95'], 80);
    expect(s['screen95'], 180);
    expect(s['stalls'], 1);
    expect(s['stallMax'], 400);
    expect(t.report(), contains('longest 400 ms'));
  });

  test('missing or impossible host stamps are ignored', () {
    final t = RaceTiming();
    for (final host in [
      null,
      'x',
      [5],
      [5, 6],
      [5, <int>[]],
      [5, [-1]],
      [5, [9]],
      [900, [1]],
    ]) {
      t.received(3, 200, sent: [100], host: host);
    }
    expect(t.summary()['n'], 0);
  });

  test('host accepts only short numeric reports', () {
    expect(HostTiming.clientReport({'trip95': 12}), '{"trip95":12}');
    for (final bad in [
      null,
      [],
      {},
      {'a': 'text'},
      {'a': 1.5},
      {'bad key': 1},
      {'a': 99999999},
      {for (var i = 0; i < 25; i++) 'k$i': i},
    ]) {
      expect(HostTiming.clientReport(bad), isNull);
    }
  });
}
