import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/predator.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

/// Renders real frames to PNG so visuals can be reviewed without a device.
/// Output: build/descent_snapshots/*.png
Future<void> _snap(DescentGame game, String name, Vector2 size) async {
  final rec = ui.PictureRecorder();
  final canvas = ui.Canvas(rec);
  game.render(canvas);
  final img = await rec.endRecording().toImage(size.x.toInt(), size.y.toInt());
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  final dir = Directory('build/descent_snapshots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  test('render race snapshots', () async {
    await (FontLoader(
      "Roboto",
    )..addFont(rootBundle.load("assets/google_fonts/Inter-Bold.ttf"))).load();
    final size = Vector2(1336, 616);
    final game = DescentGame(
      config: const RaceConfig(
        seed: 90210,
        setups: [
          RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
          RacerSetup(pilot: PilotSpec.ozias, callsign: 'ECHO·HALE', botTier: 2),
          RacerSetup(pilot: PilotSpec.varga, callsign: 'ECHO·ROW', botTier: 2),
          RacerSetup(pilot: PilotSpec.wick, callsign: 'ECHO·OSEI', botTier: 3),
        ],
      ),
    );
    game.onGameResize(size);
    await game.onLoad();

    // Let the human be driven by the bot brain for snapshots.
    void tick(int frames) {
      for (var i = 0; i < frames; i++) {
        final h = game.sim.human!;
        game.sim.bots[h.index].think(game.sim);
        game.update(1 / 60);
      }
    }

    Future<void> runTo(double y, String name) async {
      for (var i = 0; i < 60 * 90 && game.sim.human!.y < y; i++) {
        tick(1);
      }
      await _snap(game, name, size);
    }

    tick(60);
    await _snap(game, '00_countdown', size);
    tick(130);
    await _snap(game, '01_launch', size);
    await runTo(1700, '02_canyon_arches');
    await runTo(2220, 'shelf_first_bridge');
    await runTo(3150, 'shelf_rift');
    {
      // A rock arch on the first water road, seen on approach.
      final t = game.sim.track;
      final arch = t.rings.firstWhere(
        (r) => r.y > 4500,
        orElse: () => t.rings.first,
      );
      await runTo(arch.y - 520, '03a_rock_arch');
    }
    await runTo(5200, '03_sunlit_road');
    await runTo(5320, 'shelf_vault');
    await runTo(6500, 'shelf_tunnel');
    await runTo(9600, '04_sea_chasm');
    await runTo(10130, 'shelf_slalom');
    await runTo(11300, 'shelf_arcade');
    await runTo(11950, 'shelf_acropolis');
    await runTo(14000, '05_kelp_road');
    await runTo(14140, 'shelf_conduit');
    await runTo(15590, 'shelf_cargo');
    await runTo(16800, 'shelf_tender');
    await runTo(17380, 'shelf_jellies');
    await runTo(17600, '06_moss_stacks');
    await runTo(18690, 'shelf_crown');
    await runTo(21200, 'shelf_spires');
    await runTo(22700, 'shelf_split');
    await runTo(25700, '07_mining_field');
    await runTo(27600, 'shelf_fork');
    await runTo(29060, 'shelf_intake');
    await runTo(32080, 'shelf_last_turn');
    await runTo(32600, 'shelf_bones');
    await runTo(33200, '08_sunken_city');
    await runTo(game.sim.track.finishY - 1350, 'shelf_finish');
    await runTo(game.sim.track.finishY - 900, '09_lantern');
    tick(60 * 3);
    await _snap(game, '10_after_finish', size);
  }, timeout: const Timeout(Duration(minutes: 3)));
  test('Sunlit races three complete laps and presents each crossing', () async {
    final size = Vector2(1336, 616);
    final game = DescentGame(
      config: const RaceConfig(
        seed: 11,
        laps: 3,
        setups: [
          RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
          RacerSetup(pilot: PilotSpec.ozias, callsign: 'RIVAL'),
        ],
      ),
    );
    game.onGameResize(size);
    await game.onLoad();
    final sim = game.sim, racer = game.sim.human!, track = game.sim.track;
    var crossing = 1;
    for (var i = 0; i < 60 * 230 && !racer.finished; i++) {
      sim.bots[racer.index].think(sim);
      game.update(1 / 60);
      if (crossing <= 3 &&
          racer.y >= track.startY + crossing * track.lapLength - 1150) {
        expect(track.lapAt(racer.y), crossing);
        expect(racer.lapSplits, hasLength(crossing - 1));
        await _snap(game, 'shelf_crossing_$crossing', size);
        crossing++;
      }
    }
    expect(racer.finished, isTrue);
    expect(crossing, 4);
    expect(racer.lapSplits, hasLength(3));
    expect(racer.lapSplits.last, racer.finishTime);
    for (var i = 1; i < 3; i++) {
      expect(
        racer.lapSplits[i] - racer.lapSplits[i - 1],
        inInclusiveRange(28, 72),
      );
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
  test('Shadow Ray approaches a live Shelf guardian', () async {
    final size = Vector2(1336, 616);
    final game = DescentGame(
      config: const RaceConfig(
        seed: 11,
        setups: [
          RacerSetup(pilot: PilotSpec.varga, callsign: 'YOU', isHuman: true),
        ],
      ),
    );
    game.onGameResize(size);
    await game.onLoad();
    final sim = game.sim, sub = sim.human!, jaw = sim.predators.single;
    for (final gap in [490, 230, 80, -115]) {
      for (var i = 0; i < 6000 && sub.y < jaw.y - gap; i++) {
        sim.bots[sub.index].think(sim);
        game.update(1 / 60);
      }
      expect(sub.y, greaterThanOrEqualTo(jaw.y - gap));
      await _snap(game, 'shadow_reef_$gap', size);
    }
    expect(jaw.wokeAt.isFinite, isTrue);
    // A hit before the pass should visibly withdraw the head.
    final second = DescentGame(
      config: const RaceConfig(
        seed: 11,
        setups: [
          RacerSetup(pilot: PilotSpec.varga, callsign: 'YOU', isHuman: true),
        ],
      ),
    );
    second.onGameResize(size);
    await second.onLoad();
    final other = second.sim, animal = other.predators.single as ReefDragon;
    for (var i = 0; i < 6000 && animal.y - other.human!.y > 650; i++) {
      other.bots[0].think(other);
      second.update(1 / 60);
    }
    expect(animal.active, isTrue);
    animal.stunnedUntil = other.time + 4;
    for (var i = 0; i < 16; i++) {
      second.update(1 / 60);
    }
    expect(animal.extension(other.time), closeTo(0, .01));
    await _snap(second, 'shadow_reef_retreat', size);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
