import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show debugPrintSynchronously;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hadal/app/theme/hadal_theme.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/ui/descent_race_screen.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/main.dart' as normal;
import 'package:material_ui/material_ui.dart';

// Profile target only. The ADB driver stages one private, single-use request.
const cache = '/data/data/com.sudotechlabs.hadal/cache/shelf-profile';
Future<void> main() async {
  final probe = File('$cache.drop');
  if (probe.existsSync()) {
    probe.deleteSync();
    BattleSession.profilePrivateSocket = (socket) {
      debugPrintSynchronously('Shelf profile closing private race socket');
      unawaited(socket.close(WebSocketStatus.goingAway));
    };
  }
  final request = File('$cache.json');
  if (!request.existsSync()) return normal.main();
  final fixtures = jsonDecode(request.readAsStringSync()) as List;
  request.deleteSync();
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  // No storage, account, reward, or transport initialization.
  for (var i = 0; i < fixtures.length; i++) {
    final replay = _ProfileRace(fixtures[i], i);
    replay.observe();
    final config = RaceConfig(
      seed: replay.seed,
      laps: fixtures[i]['laps'],
      setups: replay.roster,
    );
    runApp(
      ProviderScope(
        child: MaterialApp(
          theme: HadalTheme.darkTheme,
          home: IgnorePointer(
            child: RepaintBoundary(
              key: replay.boundary,
              child: DescentRaceScreen(
                key: ValueKey(i),
                config: config,
                battle: replay,
              ),
            ),
          ),
        ),
      ),
    );
    await replay.done.future;
    await Future.wait(replay.images);
    runApp(const ColoredBox(color: Color(0xff021725)));
    await WidgetsBinding.instance.endOfFrame;
    replay.dispose();
    await Future<void>.delayed(const Duration(seconds: 4));
  }
  await SystemNavigator.pop();
}

class _ProfileRace extends BattleSession {
  _ProfileRace(Map fixture, this.run)
    : frames = fixture['frames'],
      detail = fixture['detail'] {
    seed = fixture['seed'];
    count = frames.first['hulls'].length;
    seat = 0;
    stage = BattleStage.racing;
  }
  final List frames;
  final int? detail;
  final boundary = GlobalKey();
  final images = <Future<void>>[];
  final draws = <List<int>>[];
  int lastDraw = 0, tick = 0;
  void observe() {
    WidgetsBinding.instance.addPostFrameCallback((stamp) {
      if (done.isCompleted) return;
      final policy = metrics.policy;
      if (metrics.worldDraws != lastDraw && policy != null) {
        lastDraw = metrics.worldDraws;
        if (detail == null) {
          draws.add([stamp.inMicroseconds, tick, policy.target, policy.level]);
        } else if (const {300, 1348, 1400, 1463}.contains(tick)) {
          images.add(capture(tick));
        }
      }
      observe();
    });
  }

  Future<void> capture(int at) async {
    final context = boundary.currentContext!;
    final layer = context.findRenderObject() as RenderRepaintBoundary;
    final image = await layer.toImage(
      pixelRatio: View.of(context).devicePixelRatio,
    );
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        '$cache-$run-$at.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  }

  final int run;
  final done = Completer<void>();
  final clock = Stopwatch();
  int packet = 0, offset = 0, events = 0, mismatches = 0;
  double elapsed = 0;
  @override
  double advance(double seconds, RaceSim sim, void Function() effects) {
    if (packet == frames.length) return 0;
    if (!clock.isRunning) clock.start();
    if (detail != null) {
      // Separate visual pass. Pin detail and show every authoritative tick.
      metrics.policy
        ?..level = detail!
        ..target = 60;
      elapsed = RaceSim.dt;
    } else {
      elapsed += seconds;
    }
    while (elapsed >= RaceSim.dt && packet < frames.length) {
      elapsed -= RaceSim.dt;
      final frame = frames[packet];
      final steps = frame['steps'] as List;
      BattleSession.stepConfirmed(sim, steps[offset++]);
      tick = sim.ticks;
      for (var i = 0; i < sim.events.count; i++) {
        final e = sim.events[i];
        final expected = frame['events'] as List;
        if (events >= expected.length ||
            expected[events][0] != sim.ticks ||
            expected[events][1] != e.type.name ||
            expected[events][2] != e.racer ||
            expected[events][3] != e.other) {
          mismatches++;
        }
        events++;
      }
      effects();
      if (offset == steps.length) {
        if (sim.ticks != frame['tick'] ||
            sim.phase.name != frame['phase'] ||
            events != frame['events'].length) {
          mismatches++;
        }
        for (final r in sim.racers) {
          final row = frame['hulls'][r.index];
          if ((r.x - row[0]).abs() > .001 ||
              (r.y - row[1]).abs() > .001 ||
              (r.hull - row[6]).abs() > .001 ||
              sim.order[r.index] != frame['order'][r.index]) {
            mismatches++;
          }
        }
        offset = events = 0;
        packet++;
        if (sim.ticks == 300 ||
            sim.ticks == 2700 ||
            sim.ticks == 5400 ||
            sim.ticks == 7800) {
          debugPrintSynchronously('SHELF_PROFILE $run ${sim.ticks}');
        }
      }
    }
    if (packet == frames.length) {
      clock.stop();
      stage = BattleStage.finished;
      File('$cache-$run.json').writeAsStringSync(
        jsonEncode({
          'seats': count,
          'tick': sim.ticks,
          'order': sim.order,
          'mismatches': mismatches,
          'duration_ms': clock.elapsedMilliseconds,
          'rss': ProcessInfo.currentRss,
          'changes': metrics.policy?.changes,
          'detail': detail,
          'draws': draws,
          'report': metrics.report(seed),
        }),
      );
      debugPrintSynchronously('SHELF_PROFILE $run finish');
      done.complete();
    }
    return elapsed;
  }
}
