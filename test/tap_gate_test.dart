import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  var now = 0;
  setUp(() {
    now = 0;
    TapGate.testClock = () => now;
    TapGate.reset();
  });
  tearDown(() => TapGate.testClock = null);

  test('one accepted tap closes the gate briefly', () {
    expect(TapGate.accept(), isTrue);
    expect(TapGate.accept(), isFalse);
  });

  test('run() is exclusive while an async action is in flight', () async {
    final done = Completer<int>();
    final first = TapGate.run(() => done.future);
    expect(TapGate.busy, isTrue);
    expect(await TapGate.run(() async => 2), isNull);
    expect(TapGate.accept(), isFalse);
    done.complete(1);
    expect(await first, 1);
    expect(TapGate.busy, isFalse);
  });

  testWidgets('hammering a button fires it once', (tester) async {
    var n = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              child: ChunkyButton(label: 'GO', onTap: () => n++),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('GO'));
      await tester.pump(const Duration(milliseconds: 30));
      now += 30;
    }
    expect(n, 1);
  });

  testWidgets('a route push blocks taps on the screen underneath', (
    tester,
  ) async {
    var pushes = 0;
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        navigatorObservers: [TapGateObserver()],
        home: const SizedBox.shrink(),
      ),
    );
    TapGate.reset(); // the initial route push also closes the gate
    void tryPush() {
      if (!TapGate.isOpen) return;
      pushes++;
      key.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink()),
      );
    }

    tryPush();
    await tester.pump(const Duration(milliseconds: 100));
    now += 100;
    tryPush();
    expect(pushes, 1);
    await tester.pumpAndSettle();
  });
}
