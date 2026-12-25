import 'package:flame/game.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/render/descent_hud_model.dart';
import 'package:hadal/features/descent/render/race_pace.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/ui/descent_race_screen.dart';
import 'package:hadal/features/multiplayer/data/race_metrics.dart';
import 'package:material_ui/material_ui.dart';

RaceSim race({int pilots = 6, int laps = 1}) => RaceSim(
  seed: 5,
  authoritative: true,
  viewerSeat: 0,
  laps: laps,
  setups: [
    for (var i = 0; i < pilots; i++)
      RacerSetup(pilot: PilotSpec.nami, callsign: 'P$i', isHuman: true),
  ],
);

void main() {
  setUpAll(() async => HadalStorageService.instance.init());
  setUp(HadalStorageService.instance.clearForTest);

  test('the gaps are what a stopwatch on the course would show', () {
    final sim = race();
    final pace = RacePace(sim);
    final seen = [for (final _ in sim.racers) <(double, double)>[]];
    double stopwatch(int racer, double y) {
      final after = seen[racer].indexWhere((s) => s.$1 >= y);
      if (after == 0) return seen[racer].first.$2;
      final (y0, t0) = seen[racer][after - 1];
      final (y1, t1) = seen[racer][after];
      return t0 + (t1 - t0) * (y - y0) / (y1 - y0);
    }

    var compared = 0;
    while (!sim.racers.every((r) => r.finished) && sim.ticks < 60 * 90) {
      for (final (i, r) in sim.racers.indexed) {
        // Different lines and boosts, so that there are gaps to measure.
        r.steer = i.isEven ? .1 * i : -.1 * i;
        if (sim.ticks % (150 + 40 * i) == 0) r.boostPressed = true;
      }
      sim.step();
      for (final (i, r) in sim.racers.indexed) {
        if (seen[i].isEmpty || r.y > seen[i].last.$1) {
          seen[i].add((r.y, sim.time));
        }
      }
      if (sim.ticks % 6 != 0) continue;
      pace.sample();
      if (sim.ticks % 60 != 0 || sim.time < 3) continue;
      for (var i = 1; i < sim.order.length; i++) {
        final ahead = sim.racers[sim.order[i - 1]];
        final behind = sim.racers[sim.order[i]];
        if (ahead.finished || behind.finished || behind.y > ahead.y) continue;
        // A pilot who was thrown back has been here before.
        if (seen[ahead.index].last.$1 > ahead.y) continue;
        compared++;
        expect(
          pace.gap(ahead, behind),
          closeTo(sim.time - stopwatch(ahead.index, behind.y), .06),
          reason: 'tick ${sim.ticks}',
        );
      }
    }
    expect(compared, greaterThan(60));
  });

  test('the best run is kept, slower ones and other kinds are not', () async {
    final online = PaceRecords.slot(online: true, laps: 1);
    final offline = PaceRecords.slot(online: false, laps: 1);
    expect(PaceRecords.best(online), isNull);
    await PaceRecords.keep(online, [11, 22, 33, 44]);
    await PaceRecords.keep(online, [10, 21, 34, 45]);
    await PaceRecords.keep(offline, [9, 18, 27, 36]);
    expect(PaceRecords.best(online), [11, 22, 33, 44]);
    expect(PaceRecords.best(offline), [9, 18, 27, 36]);
    await HadalStorageService.instance.writeMap(PaceRecords.key, {
      '0:online:1': [1, 2, 3, 4],
      online: [1, 2],
    });
    expect(PaceRecords.best(online), isNull);
    await PaceRecords.keep(online, [11, 22, 33, 44]);
    expect(HadalStorageService.instance.readMap(PaceRecords.key)!.keys, [
      online,
    ]);
  });

  test('each quarter is compared with the best run', () {
    List<double> drive(DescentHudModel hud, RaceSim sim, {bool jump = false}) {
      final deltas = <double>[];
      while (!sim.viewPilot!.finished && sim.ticks < 60 * 90) {
        final skip = jump && sim.ticks > 900 && sim.ticks < 1500;
        for (var i = 0; i < (skip ? 600 : 6); i++) {
          sim.step();
        }
        final before = hud.split;
        hud.sync(sim);
        if (hud.split != null && !identical(hud.split, before)) {
          deltas.add(hud.split!.delta);
        }
      }
      return deltas;
    }

    final hud = DescentHudModel();
    final first = race();
    expect(drive(hud, first), isEmpty);
    final run = hud.finishedRun(first)!;
    expect(run, hasLength(4));
    expect(run.last, first.viewPilot!.finishTime);
    expect(run, orderedEquals([...run]..sort()));
    hud.best = [for (final t in run) t + .5];
    final again = race();
    expect(drive(hud, again), hasLength(3));
    expect(hud.split!.delta, closeTo(-.5, .001));
    // Most of this one was played at once after an outage.
    final patchy = race();
    drive(hud, patchy, jump: true);
    expect(patchy.viewPilot!.finished, isTrue);
    expect(hud.finishedRun(patchy), isNull);
  });

  test('the connection sign follows what the pilot feels', () {
    var now = 1000000;
    final m = RaceMetrics(monotonicUs: () => now);
    expect((m.signal, m.ping), (0, null));
    var seq = 0;
    void replies(int ms) {
      for (var i = 0; i < 20; i++) {
        m.sent(++seq);
        now += ms * 1000;
        m.received(seq);
      }
    }

    for (final (ms, bars) in [(60, 4), (180, 3), (300, 2), (600, 1), (70, 4)]) {
      replies(ms);
      expect((m.signal, m.ping), (bars, ms));
    }
    now += 900000;
    expect(m.signal, 0);
    m.breakWindow();
    expect(m.ping, isNull);
  });

  testWidgets('the race display fits on every screen', (tester) async {
    void screen(Size size) {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
    }

    screen(const Size(832, 384));
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: DescentRaceScreen(
            config: RaceConfig(
              seed: 11,
              laps: 2,
              setups: [
                for (var i = 0; i < 6; i++)
                  RacerSetup(
                    pilot: PilotSpec.nami,
                    callsign: 'PILOT $i',
                    isHuman: i == 3,
                    botTier: 2,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    final game =
        (tester.widget(find.byWidgetPredicate((w) => w is GameWidget))
                    as GameWidget)
                .game!
            as DescentGame;
    for (var i = 0; i < 1200 && !game.readyForInput.value; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 8)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.readyForInput.value, isTrue);
    while (game.sim.phase != RacePhase.racing) {
      game.sim.step();
    }
    game.hud.sync(game.sim);
    final rail = find.byWidgetPredicate(
      (w) => w is CustomPaint && '${w.painter.runtimeType}' == '_RaceStrip',
    );
    for (final size in const [
      Size(832, 384),
      Size(568, 320),
      Size(1180, 820),
    ]) {
      screen(size);
      game.hud
        ..gaps.value = (ahead: 9.9, behind: 88.0)
        ..split = (delta: -.31, at: game.sim.time)
        ..raceTime.value = size.width;
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$size');
      expect(find.text('YOUR BEST   −0.31 s'), findsOneWidget);
      for (final gap in ['9.9', '88']) {
        final box = tester.getRect(find.text(gap));
        expect(
          box.overlaps(tester.getRect(rail)),
          isFalse,
          reason: '$gap on $size',
        );
        expect(box.left, greaterThan(0));
      }
    }
    // With something about to hit, the comparison waits and danger stays.
    final me = game.sim.viewPilot!;
    final shot = game.sim.shots.first
      ..active = true
      ..homing = true
      ..owner = 0
      ..target = me.index
      ..age = 0
      ..life = 3
      ..y = me.y - 200
      ..vy = me.vy + 600;
    game.hud
      ..placed = (by: 1, at: game.sim.time)
      ..raceTime.value = 12.1;
    await tester.pump();
    expect(find.text('YOUR BEST   −0.31 s'), findsNothing);
    expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsOneWidget);
    shot.active = false;
    await tester.pump();
    const red = Color(0xffff5a4e);
    game.hud.showToast('HULL CRITICAL', red, rank: ToastRank.danger);
    await tester.pump();
    game.hud.showToast('NEAR MISS', red, rank: ToastRank.info);
    await tester.pump();
    expect(find.text('HULL CRITICAL'), findsOneWidget);
    expect(find.text('NEAR MISS'), findsNothing);
    // The last lap says so.
    game.sim.viewPilot!.y =
        game.sim.track.startY + game.sim.track.lapLength + 10;
    game.hud
      ..split = null
      ..raceTime.value = 12.3;
    await tester.pump();
    expect(find.textContaining('FINAL LAP'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
