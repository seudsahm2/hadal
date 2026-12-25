import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hadal/features/descent/render/frame_policy.dart';
import 'package:hadal/features/descent/render/descent_hud_model.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/presentation/shelf_battle_screen.dart';

void main() {
  testWidgets('A conflicting name can be edited and retried in the same room', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(child: MaterialApp(home: ShelfBattleScreen(connect: () async => null))),
    );
    final dynamic state = tester.state(find.byType(ShelfBattleScreen));
    state.pilot = 'Robin';
    state.mode = 'M8K2X7';
    state.session = BattleSession()
      ..nameConflict = true
      ..stage = BattleStage.failed;
    tester.element(find.byType(ShelfBattleScreen)).markNeedsBuild();
    await tester.pumpAndSettle();
    expect(find.text('Name taken'), findsOneWidget);
    await tester.tap(find.text('RENAME & RETRY'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Rook');
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    expect(state.session.invite, 'M8K2X7');
    expect(state.session.pilotName, 'Rook');
    expect(tester.takeException(), isNull);
  });
  test('Warm starts respect previous pressure and new preferences', () {
    expect(FramePolicy(initial: 3).target, 30);
    expect(
      FramePolicy(initial: 3, mode: GraphicsPreference.quality).target,
      60,
    );
    expect(FramePolicy().target, 60);
  });
  test('Background gaps are excluded from the frame report', () {
    final m = BattleSession().metrics;
    for (int i = 0; i < 120; i++) {
      if (i == 60) m.breakWindow();
      m.frame(i * 16667 + (i < 60 ? 0 : 30000000), 6200, 8500);
    }
    expect(m.hasSample, isTrue);
    expect(m.report(11), contains('60.0 FPS'));
    expect(m.report(11), contains('Median UI 6.2'));
    expect(m.report(11), isNot(contains('Packet interval')));
  });

  test('Sustained stage costs drive changes, isolated spikes do not', () {
    for (final slowCPU in [true, false]) {
      final p = FramePolicy();
      var t = 0;
      void feed(int count, int build, int raster) {
        for (var i = 0; i < count; i++) {
          p.frame(t += 16667, build, raster);
        }
      }

      feed(240, 6000, 6000);
      feed(1, 160000, 120000);
      feed(120, 6000, 6000);
      expect(p.level, 1);
      feed(1200, slowCPU ? 22000 : 5000, slowCPU ? 5000 : 22000);
      expect(p.level, 4);
      expect(p.target, 30);
      expect(p.changes.first, contains(slowCPU ? 'UI' : 'raster'));
      feed(240, 4500, 4500);
      expect(p.target, 30);
      feed(900, 4500, 4500);
      expect(p.target, 60);
      p.pressure();
      expect(p.level, 4);
      p.resetWindow();
      feed(40, 180000, 180000);
      expect(p.target, 60);
    }
  });

  group('A warm phone', () {
    late FramePolicy p;
    var t = 0;
    void run(int seconds, [int cost = 4000]) {
      for (var i = 0; i < seconds * 60; i++) {
        p.frame(t += 16667, cost, cost);
      }
    }

    test('draws less before Android has to slow it down', () {
      p = FramePolicy(initial: 0, mode: GraphicsPreference.quality);
      run(5);
      expect((p.level, p.target), (0, 60));
      for (final (status, level, target) in [
        (1, 0, 60),
        (2, 2, 60),
        (3, 3, 30),
        (4, 4, 30),
        (6, 4, 30),
      ]) {
        p.heat(status);
        run(1);
        expect((p.level, p.target), (level, target), reason: '$status');
      }
      expect(p.changes.last, contains('warm phone'));
    });

    test('gets its picture back only after it stayed cooler', () {
      p = FramePolicy(initial: 0)..heat(3);
      run(60);
      expect(p.level, 3);
      // Moving over the border and back changes nothing on screen.
      for (var i = 0; i < 6; i++) {
        p.heat(i.isEven ? 2 : 3);
        run(20);
      }
      expect(p.changes, hasLength(1));
      p.heat(0);
      run(29);
      expect(p.level, 3);
      run(2);
      expect(p.level, 0);
    });

    test('still draws less when the frames take too long', () {
      p = FramePolicy(initial: 0)..heat(2);
      run(5);
      expect(p.level, 2);
      run(20, 22000);
      expect((p.level, p.target), (4, 30));
      // Cooling down does not hide that this phone is slow.
      p.heat(0);
      run(40, 22000);
      expect((p.level, p.target), (4, 30));
    });

    test('does not make the next race start with less detail', () {
      p = FramePolicy(initial: 1)..heat(3);
      run(8);
      expect(p.level, 3);
      expect(p.loadLevel, 1);
    });

    test('without a signal nothing changes', () {
      p = FramePolicy();
      run(8);
      expect((p.level, p.target, p.changes.length), (1, 60, 0));
    });
  });

  test(
    'A battery target survives recovery and is independent of presentation rate',
    () {
      for (final hz in [30, 60, 90, 120]) {
        final c = WorldCadence();
        final p = FramePolicy(mode: GraphicsPreference.battery);
        int draws = 0;
        for (int i = 0; i < 20 * hz; i++) {
          p.frame((1 + i) * 1000000 ~/ hz, 2000, 3000);
          c.advance(1 / hz);
          if (c.due(p.target, draws > 0)) draws++;
        }
        expect(draws, closeTo(600, 1));
        expect(p.level, 3);
        expect(p.target, 30);
      }
    },
  );
  test('World pixel budget covers portrait, landscape and tablets', () {
    for (final mode in GraphicsPreference.values) {
      final p = FramePolicy(mode: mode);
      for (final aspect in [.5, 1.33, 1.78, 2.22, 2.8]) {
        final h = p.height(aspect, 1440);
        expect(
          h * (h * aspect).ceil(),
          lessThanOrEqualTo(p.pixelBudget + 1440),
        );
        expect(p.height(aspect, 240), 240);
      }
    }
  });

  test(
    'Network jitter and long intervals with fast rendering do not lower detail',
    () {
      final s = BattleSession(), p = FramePolicy();
      for (int i = 1; i < 350; i++) {
        s.metrics.received(-1);
        p.frame(i * 50000, 3500, 4100);
      }
      expect(p.level, 1);
      expect(p.target, 60);
      s.dispose();
    },
  );

  test(
    'Every viewing seat has the only mint hull even for six identical pilots',
    () {
      final s = BattleSession()..count = 6;
      for (int seat = 0; seat < 6; seat++) {
        final sim = RaceSim(seed: 70, viewerSeat: seat, setups: s.roster);
        final colors = sim.racers.map((r) => pilotTint(sim, r)).toList();
        expect(colors.toSet(), hasLength(6));
        expect(colors[seat], const Color(0xff94f5e5));
      }
      s.dispose();
    },
  );

  testWidgets('Launch reflects real connection, loading and host readiness', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(568, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = BattleSession()..count = 6;
    var left = false;
    Future<void> show() async {
      await tester.pumpWidget(
        MaterialApp(
          home: BattleLaunch(
            session: s,
            onLeave: () {
              left = true;
            },
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    await show();
    expect(find.text('Connecting'), findsOneWidget);
    s.stage = BattleStage.loading;
    await show();
    expect(find.text('Diving in'), findsOneWidget);
    s.loaded();
    await show();
    expect(find.text('Grid ready'), findsOneWidget);
    await tester.tap(find.text('LEAVE ROOM'));
    expect(left, isTrue);
    s.dispose();
  });
}
