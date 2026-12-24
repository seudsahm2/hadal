import 'dart:io';
import 'dart:ui' as ui;
import 'package:hadal/shelf_preview.dart' show ShelfDock;
import 'package:flame/game.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/render/combat_marks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async => HadalStorageService.instance.init());
  testWidgets('Sunlit rail, equipped special and all held powers', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1664, 768);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final hull = ShipSpec.of(ShipId.mako);
    final font = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/google_fonts/Inter-Bold.ttf'));
    await font.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    await tester.pumpWidget(
      ProviderScope(
        child: RepaintBoundary(
          key: key,
          child: const MaterialApp(
            debugShowCheckedModeBanner: false,
            home: ShelfDock(),
          ),
        ),
      ),
    );
    Future<void> capture(String name) async {
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await boundary.toImage(pixelRatio: 1.6);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        final dir = Directory('build/descent_snapshots')
          ..createSync(recursive: true);
        File(
          '${dir.path}/$name.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
        img.dispose();
      });
    }

    await tester.runAsync(() async {
      await Future.wait([
        precacheImage(
          AssetImage('assets/images/${ShipSpec.rov7.sprite}'),
          key.currentContext!,
        ),
        for (final ship in ShipSpec.all)
          precacheImage(
            ResizeImage(AssetImage('assets/images/${ship.sprite}'), width: 144),
            key.currentContext!,
          ),
      ]);
    });
    await tester.pump();
    await capture('reef_dock');
    await tester.tap(find.text(hull.code).last);
    await tester.pump();
    await tester.tap(find.text('START RACE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final game =
        (tester.widget(find.byWidgetPredicate((w) => w is GameWidget))
                    as GameWidget)
                .game!
            as DescentGame;
    for (var i = 0; i < 800 && !game.readyForInput.value; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 8)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.readyForInput.value, isTrue);
    for (var i = 0; i < 260; i++) {
      if (i == 70) await capture('shelf_grid');
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.hud.rail.value.length, 4);
    expect(game.hud.rail.value.where((d) => d.isHuman), hasLength(1));
    Finder icon(Enum key) => find.byWidgetPredicate(
      (w) => w is RawImage && w.image == CombatMarks.image(key),
    );
    expect(icon(hull.special), findsOneWidget);
    expect(find.text(hull.special.name), findsOneWidget);
    for (final power in PowerUp.values) {
      game.sim.human!.item = power;
      game.hud.sync(game.sim);
      await tester.pump();
      expect(icon(power), findsOneWidget);
      expect(find.text(power.label), findsOneWidget);
      if (power == PowerUp.forceAegis) {
        await capture('shelf_controls');
      }
    }
    game.sim.human!.item = null;
    game.hud.sync(game.sim);
    await tester.pump();
    expect(find.text('EMPTY'), findsOneWidget);
    final roll = await tester.startGesture(tester.getCenter(find.text('ROLL')));
    await tester.pump();
    await capture('shelf_combos');
    await roll.cancel();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
