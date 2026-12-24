import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/progress/save_sync.dart';
import 'package:hadal/features/descent/ui/meta_panels.dart';
import 'package:hadal/features/descent/ui/save_panels.dart';
import 'package:material_ui/material_ui.dart';

class _Fixed extends SaveSync {
  _Fixed(this.first);
  final SaveState first;
  final picked = <String>[];
  @override
  SaveState build() => first;
  @override
  Future<void> usePhone() async {
    picked.add('phone');
    state = const SaveState(SaveStatus.saved);
  }

  @override
  Future<void> useCloud() async {
    picked.add('cloud');
    state = const SaveState(SaveStatus.saved);
  }
}

void main() {
  setUpAll(() => HadalStorageService.instance.init());
  // Every tap reads a later time, so the double-tap guard never depends on
  // how fast the test runs.
  var now = 0;
  setUp(() => TapGate.testClock = () => now += 1000);
  tearDown(() => TapGate.testClock = null);

  final cloud = (
    revision: 4,
    data: const DescentProgress(
      offlineLumen: 2450,
      pearls: 85,
      races: 41,
      stars: {'s1e1': 3, 's1e2': 2},
    ).toCloud(),
    delivered: null,
  );

  Future<(_Fixed, GlobalKey)> open(
    WidgetTester tester,
    SaveState state,
    Widget panel,
  ) async {
    tester.view.physicalSize = const Size(2340, 1080);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final sync = _Fixed(state);
    final key = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [saveSyncProvider.overrideWith(() => sync)],
        child: RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              backgroundColor: const Color(0xFF041726),
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showPanel(context, panel),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    return (sync, key);
  }

  Future<void> shot(WidgetTester tester, GlobalKey key, String name) =>
      tester.runAsync(() async {
        final box =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await box.toImage(pixelRatio: 1.5);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('build/descent_snapshots/ui_$name.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png!.buffer.asUint8List());
      });

  for (final (card, button, want) in [
    ('THIS PHONE', 'CONTINUE WITH THIS PHONE', 'phone'),
    ('YOUR ACCOUNT', 'CONTINUE WITH YOUR ACCOUNT', 'cloud'),
  ]) {
    testWidgets('picking $want needs a confirm, then closes', (tester) async {
      final (sync, key) = await open(
        tester,
        SaveState(SaveStatus.choose, cloud: cloud),
        const SaveChoicePanel(),
      );
      await tester.tap(find.text('PICK A SAVE'), warnIfMissed: false);
      await tester.pump(const Duration(seconds: 1));
      expect(sync.picked, isEmpty);
      await tester.tap(find.text(card));
      await tester.pump(const Duration(seconds: 1));
      expect(sync.picked, isEmpty);
      await shot(tester, key, 'save_choice_$want');
      await tester.tap(find.text(button));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(sync.picked, [want]);
      expect(find.byType(SaveChoicePanel), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the stats panel says where progress is kept', (tester) async {
    final (_, key) = await open(
      tester,
      const SaveState(SaveStatus.waiting),
      const StatsPanel(),
    );
    expect(find.textContaining('Safe on this phone'), findsOneWidget);
    expect(find.byType(Scrollable), findsNothing);
    await shot(tester, key, 'save_line');
    expect(tester.takeException(), isNull);
  });
}
