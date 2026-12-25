import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/render/fx_system.dart';
import 'package:hadal/features/descent/render/ship_model.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/ship_model_view.dart';

class _Log extends FxSystem {
  _Log(super.glow);
  final List<({double x, double y})> wash = [];

  @override
  void emit(double x, double y,
      {required int count,
      required ui.Color color,
      double speed = 160,
      double spread = math.pi * 2,
      double angle = 0,
      double life = 0.6,
      double size = 6,
      double drag = 2.5,
      double vx = 0,
      double vy = 0}) {
    if (color == const ui.Color(0x66BDEFFF)) wash.add((x: x, y: y));
  }
}

void main() {
  test('the wash leaves from both engines of a ship, not from its middle', () async {
    await (FontLoader('Roboto')..addFont(rootBundle.load('assets/google_fonts/Inter-Bold.ttf'))).load();
    final game = DescentGame(
      config: const RaceConfig(seed: 11, setups: [
        RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
      ]),
    );
    game.onGameResize(Vector2(1040, 480));
    await game.onLoad();
    final log = game.fx = _Log(game.fx.glow);
    final r = game.sim.human!;
    expect(r.loadout.ship.id, ShipId.rov7);
    final out = ShipModel.cached(shipModelAsset(ShipId.rov7, far: true))!.exhausts;
    final sides = <int>{};
    for (var i = 0; i < 60; i++) {
      log.wash.clear();
      game.update(1 / 60);
      for (final p in log.wash) {
        expect((p.x - r.x).abs(), greaterThan(out[3].abs() * 7 * .9), reason: 'wash in the middle of the hull');
        expect(p.y, lessThan(r.y));
        sides.add((p.x - r.x).sign.toInt());
      }
    }
    expect(sides, {-1, 1});
  });
}
