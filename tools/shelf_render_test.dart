// Run explicitly with flutter test --no-pub tools/shelf_render_test.dart.
// No app bootstrap, profile, sockets, or reward callbacks.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';

const path = String.fromEnvironment(
  'HADAL_RENDER_PATH',
  defaultValue: 'adaptive',
);
const width = 1800, height = 900;
final dpr = ui.PlatformDispatcher.instance.implicitView!.devicePixelRatio;
const stride = int.fromEnvironment('SHELF_SAMPLE_TICKS', defaultValue: 300);

class _Replay extends BattleSession {
  late List input;
  final events = <List<Object>>[];

  @override
  double advance(double seconds, RaceSim sim, void Function() effects) {
    BattleSession.stepConfirmed(sim, input);
    for (var i = 0; i < sim.events.count; i++) {
      final e = sim.events[i];
      events.add([
        sim.ticks,
        e.type.name,
        e.racer,
        e.other,
        e.kind,
        e.x,
        e.y,
        e.h,
      ]);
    }
    effects();
    return 0;
  }

  void check(RaceSim sim, Map frame) {
    final why = 'tick ${frame["tick"]}';
    expect(sim.ticks, frame['tick'], reason: why);
    expect(sim.phase.name, frame['phase'], reason: why);
    expect(sim.order, frame['order'], reason: why);
    expect(events, frame['events'], reason: why);
    events.clear();
    for (final r in sim.racers) {
      expect(
        [r.x, r.y, r.h, r.vx, r.vy, r.vh, r.hull],
        (frame['hulls'][r.index] as List).take(7).toList(),
        reason: why,
      );
    }
  }
}

Future<Map<String, int>> draw(DescentGame game, File? png) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(dpr);
  final timer = Stopwatch()..start();
  game.render(canvas);
  final picture = recorder.endRecording();
  final record = timer.elapsedMicroseconds;
  try {
    final image = await picture.toImage(width, height);
    try {
      // Force completion before timing ends. Includes the host readback copy.
      final pixels = await image.toByteData();
      final readback = timer.elapsedMicroseconds - record;
      expect(pixels!.lengthInBytes, width * height * 4);
      if (png != null) {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        png.writeAsBytesSync(bytes!.buffer.asUint8List());
      }
      return {
        'tick': game.sim.ticks,
        'record_us': record,
        'raster_readback_us': readback,
      };
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  for (final n in [2, 6]) {
    test('Shelf $path $n seats', () async {
      expect(['direct', 'legacy', 'adaptive'], contains(path));
      final data = jsonDecode(
        File('build/shelf-replay/$n.json').readAsStringSync(),
      );
      final frames = (data['frames'] as List).cast<Map>();
      final replay = _Replay()
        ..seat = 0
        ..count = n
        ..seed = data['seed'];
      final game = DescentGame(
        battle: replay,
        config: RaceConfig(
          seed: replay.seed,
          laps: data['laps'],
          setups: [
            for (var i = 0; i < n; i++)
              RacerSetup(
                pilot: PilotSpec.nami,
                callsign: 'P${i + 1}',
                isHuman: true,
              ),
          ],
        ),
      );
      expect(stride, greaterThan(0));
      game.onGameResize(Vector2(width / dpr, height / dpr));
      await game.onLoad();
      addTearDown(() {
        game.onRemove();
        replay.dispose();
      });
      final dir = Directory('build/shelf-render/$path/$n')
        ..createSync(recursive: true);
      final captures = <int>{300, frames.last['tick']};
      for (final kind in ['dragonWarning', 'dragonBite']) {
        final ticks = frames
            .expand((f) => f['events'] as List)
            .where((e) => e[1] == kind);
        if (ticks.isNotEmpty) captures.add(ticks.first[0]);
      }
      final samples = <Map<String, int>>[];
      for (final frame in frames) {
        for (final step in frame['steps']) {
          replay.input = step;
          game.update(RaceSim.dt);
          final tick = game.sim.ticks;
          final capture = captures.contains(tick);
          final warmup = tick <= 180 && tick % 60 == 0;
          if (warmup || tick % stride == 0 || capture) {
            final row = await draw(
              game,
              capture ? File('${dir.path}/$tick.png') : null,
            );
            if (game.sim.phase == RacePhase.racing) samples.add(row);
          }
        }
        replay.check(game.sim, frame);
      }
      expect(game.sim.phase, RacePhase.finished);
      expect(samples, isNotEmpty);
      final stats = <String, int>{};
      for (final key in ['record_us', 'raster_readback_us']) {
        final sorted = samples.map((s) => s[key]!).toList()..sort();
        for (final p in [50, 95]) {
          stats['${key}_p$p'] = sorted[(sorted.length * p / 100).ceil() - 1];
        }
      }
      File('${dir.path}/report.json').writeAsStringSync(
        jsonEncode({
          'path': path,
          'seats': n,
          'seed': replay.seed,
          'laps': data['laps'],
          'viewer': replay.seat,
          'width': width,
          'height': height,
          'dpr': dpr,
          'stride': stride,
          'captures': captures.toList()..sort(),
          'order': game.sim.order,
          'stats': stats,
          'samples': samples,
        }),
      );
      print('$path $n seats ${samples.length} racing samples $stats');
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
