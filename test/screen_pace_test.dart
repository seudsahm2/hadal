import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/app/screen_pace.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:material_ui/material_ui.dart';

/// How many pictures a second of a screen that wants all of them.
int perSecond(ScreenPace pace, int hz, {int from = 10}) {
  final gap = Duration(microseconds: 1000000 ~/ hz);
  var drawn = 0;
  // Asked for right after each picture, answered by the next refresh.
  var asked = Duration.zero;
  for (var i = 0; i < hz; i++) {
    final now = Duration(seconds: from) + gap * i;
    if (now < asked) continue;
    pace.drawn(now);
    drawn++;
    final later = now + const Duration(milliseconds: 4);
    asked = later + pace.wait(later);
  }
  return drawn;
}

void main() {
  test('a quiet menu gets half the pictures, a race all of them', () {
    final pace = ScreenPace();
    expect(perSecond(pace, 60), 30);
    expect(perSecond(pace, 120), 40);
    pace.claim();
    expect(perSecond(pace, 60), 60);
    // The next race opens before the last one has closed.
    pace
      ..claim()
      ..release();
    expect(perSecond(pace, 60), 60);
    pace.release();
    expect(perSecond(pace, 60), 30);
  });

  test('a race at 30 FPS draws nothing twice, whatever is touched', () {
    final pace = ScreenPace()
      ..claim()
      ..halved = true;
    expect(pace.touched(const Duration(seconds: 10)), isFalse);
    expect(perSecond(pace, 60), 30);
    pace.halved = false;
    expect(perSecond(pace, 60), 60);
    // Left on by a race that has closed, it does not hold a menu back.
    pace
      ..halved = true
      ..release();
    expect(pace.touched(const Duration(seconds: 10)), isTrue);
    expect(perSecond(pace, 60), 60);
  });

  test('a touch brings every picture back for two seconds', () {
    final pace = ScreenPace()
      ..touched(const Duration(seconds: 9, milliseconds: 500));
    expect(perSecond(pace, 60), 60);
    expect(perSecond(pace, 60, from: 12), 30);
  });

  test('something new after a quiet time is shown at once', () {
    final pace = ScreenPace()..drawn(const Duration(seconds: 10));
    expect(pace.wait(const Duration(seconds: 11)), Duration.zero);
  });

  testWidgets('a gold button is quiet between two sweeps', (tester) async {
    Widget button(bool enabled) => MaterialApp(
      home: ChunkyButton(label: 'Race', onTap: () {}, enabled: enabled),
    );
    await tester.pumpWidget(button(true));
    await tester.pump(const Duration(milliseconds: 700));
    expect(SchedulerBinding.instance.transientCallbackCount, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
    expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
    await tester.pump(const Duration(seconds: 5));
    expect(SchedulerBinding.instance.transientCallbackCount, greaterThan(0));
    await tester.pumpWidget(button(false));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 9));
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
