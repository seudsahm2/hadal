// flutter test tools/powerup_reel_test.dart --dart-define=REEL=true
// Staged local races. Without REEL, render a sheet of eight key frames.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/render/combat_marks.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('stage every pickup in the chase camera', () async {
    GoogleFonts.config.allowRuntimeFetching = false;
    for (final weight in [ui.FontWeight.w800, ui.FontWeight.w900]) {
      GoogleFonts.exo2(fontWeight: weight, fontStyle: ui.FontStyle.italic);
    }
    await GoogleFonts.pendingFonts();
    const reel = bool.fromEnvironment('REEL');
    await (FontLoader(
      'Roboto',
    )..addFont(rootBundle.load('assets/google_fonts/Inter-Bold.ttf'))).load();
    const config = RaceConfig(
      seed: 4242,
      setups: [
        RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
        RacerSetup(pilot: PilotSpec.ozias, callsign: 'MANTA', isHuman: true),
      ],
    );
    final size = Vector2(1000, 462);
    final g = DescentGame(config: config)..onGameResize(size);
    await g.onLoad();
    final dir = Directory('build/power_review')..createSync(recursive: true);
    Future<void> snap(ui.PictureRecorder rec, String name, int w, int h) async {
      final pic = rec.endRecording();
      final img = await pic.toImage(w, h);
      pic.dispose();
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      await File(
        '${dir.path}/$name.png',
      ).writeAsBytes(data!.buffer.asUint8List());
    }

    final icons = ui.PictureRecorder();
    final sheet = ui.Canvas(icons)
      ..drawColor(const ui.Color(0xff092337), ui.BlendMode.src);
    for (final p in PowerUp.values) {
      sheet.drawImage(
        CombatMarks.image(p),
        ui.Offset(16 + 188.0 * (p.index % 4), 16 + 188.0 * (p.index ~/ 4)),
        ui.Paint(),
      );
    }
    await snap(icons, 'marks', 752, 376);
    final sequence = ui.PictureRecorder();
    final film = ui.Canvas(sequence);
    final preview = ui.PictureRecorder();
    final grid = ui.Canvas(preview)
      ..drawColor(const ui.Color(0xff051926), ui.BlendMode.src);
    for (final p in PowerUp.values) {
      g.restart(config);
      final sim = g.sim;
      for (var i = 0; i < 300 && sim.phase == RacePhase.countdown; i++) {
        g.update(1 / 60);
      }
      final me = sim.racers.first, rival = sim.racers.last;
      final behind = p == PowerUp.forceAegis || p == PowerUp.anchorVortex;
      final gap = switch (p) {
        PowerUp.helixNova => 270.0,
        PowerUp.anchorVortex => -235.0,
        PowerUp.forceAegis => -620.0,
        _ => 620.0,
      };
      for (final r in sim.racers) {
        final y = sim.track.startY + 680 + (r == me ? 0 : gap);
        r
          ..y = y
          ..prevY = y
          ..x = sim.track.lineXAt(y) + (r == me || behind ? 0 : 75)
          ..prevX = r.x
          ..h = sim.track.lineHAt(y)
          ..prevH = r.h
          ..vy = 870
          ..vx = 0
          ..vh = 0
          ..special = 0
          ..item = null;
      }
      for (final c in sim.track.caches) {
        c.cooldown = 8;
      }
      for (var i = 0; i < 32; i++) {
        g.update(1 / 60);
      }
      me.item = p;
      final seen = <RaceEventType>{};
      for (var i = -18; i < 90; i++) {
        if (i == 0) g.pressItem();
        if (i == 15 && p == PowerUp.forceAegis) {
          rival
            ..item = PowerUp.apexTrident
            ..itemPressed = true;
        }
        g.update(1 / 60);
        for (var k = 0; k < sim.events.count; k++) {
          seen.add(sim.events[k].type);
        }
        final keyFrame = switch (p) {
          PowerUp.apexTrident ||
          PowerUp.stingerSwarm ||
          PowerUp.anchorVortex => 4,
          PowerUp.helixNova ||
          PowerUp.sonarDisruptor ||
          PowerUp.forceAegis => 10,
          PowerUp.slipwarpSurge => 6,
          PowerUp.pulsenetHook => 30,
        };
        if (p == PowerUp.apexTrident) {
          if (Platform.environment['TRIDENT_CLIP'] == '1') {
            final frame = ui.PictureRecorder();
            g.render(ui.Canvas(frame));
            await snap(frame, 'lance${i + 18}', size.x.toInt(), size.y.toInt());
          }
          final shot = const [6, 15, 21, 31, 41, 52].indexOf(i);
          if (shot >= 0) {
            film.save();
            film.translate(500.0 * (shot % 2), 320.0 * (shot ~/ 2));
            film.clipRect(const ui.Rect.fromLTWH(0, 0, 500, 320));
            film.translate(-250, -100);
            g.render(film);
            film.restore();
          }
        }
        if (i == keyFrame) {
          grid.save();
          grid.translate(8 + 648.0 * (p.index % 2), 8 + 380.0 * (p.index ~/ 2));
          grid.clipRect(const ui.Rect.fromLTWH(0, 0, 640, 372));
          grid.translate(-180, -90);
          g.render(grid);
          grid.restore();
        }
        if (reel && i.isEven) {
          final rec = ui.PictureRecorder();
          g.render(ui.Canvas(rec));
          final idx = p.index * 54 + (i + 18) ~/ 2;
          await snap(rec, 'frame$idx', size.x.toInt(), size.y.toInt());
        }
      }
      expect(seen, contains(RaceEventType.itemUse));
      final outcome = switch (p) {
        PowerUp.apexTrident => RaceEventType.shotHit,
        PowerUp.stingerSwarm => RaceEventType.swarmHit,
        PowerUp.helixNova => RaceEventType.novaHit,
        PowerUp.forceAegis => RaceEventType.aegisBlock,
        PowerUp.anchorVortex => RaceEventType.anchored,
        PowerUp.slipwarpSurge => RaceEventType.itemUse,
        PowerUp.sonarDisruptor => RaceEventType.disrupted,
        PowerUp.pulsenetHook => RaceEventType.towHit,
      };
      expect(seen, contains(outcome), reason: p.name);
      if (p == PowerUp.slipwarpSurge) expect(me.surgeTimer, greaterThan(0));
      stdout.writeln('${p.name} $seen');
    }
    await snap(sequence, 'trident', 1000, 960);
    await snap(preview, 'combat', 1304, 1528);
  }, timeout: const Timeout(Duration(minutes: 30)));
}
