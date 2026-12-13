import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/story/descent_story.dart';
import 'package:hadal/features/descent/ui/descent_home_screen.dart';
import 'package:hadal/features/descent/ui/descent_race_screen.dart';
import 'package:hadal/features/descent/ui/descent_splash_screen.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/ui/career_screens.dart';
import 'package:hadal/features/descent/ui/garage_screen.dart';
import 'package:hadal/features/descent/ui/meta_panels.dart';
import 'package:hadal/features/descent/ui/race_factory.dart';
import 'package:hadal/features/descent/ui/story_screens.dart';
import 'package:material_ui/material_ui.dart';

/// Visual review harness: renders v2 screens to build/descent_snapshots/ui_*.png.
/// Fonts come from the bundled assets/google_fonts.
Future<void> _shot(WidgetTester tester, GlobalKey key, String name) async {
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await boundary.toImage(pixelRatio: 1.5);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('build/descent_snapshots')..createSync(recursive: true);
    File('${dir.path}/ui_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _settle(WidgetTester tester, {int frames = 30}) async {
  for (var i = 0; i < frames; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  setUpAll(() async {
    await HadalStorageService.instance.init();
  });

  Widget host(GlobalKey key, Widget child, ProviderContainer c) => UncontrolledProviderScope(
    container: c,
    child: RepaintBoundary(
      key: key,
      child: MaterialApp(debugShowCheckedModeBanner: false, home: child),
    ),
  );

  testWidgets('v2 UI snapshots', (tester) async {
    tester.view.physicalSize = const Size(2340, 1080);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(descentProgressProvider.notifier).markIntroSeen();
    c.read(descentProgressProvider.notifier).claimGift(); // no auto gift popup in shots

    // Splash.
    await tester.pumpWidget(host(key, const DescentSplashScreen(), c));
    await _settle(tester, frames: 70);
    await _shot(tester, key, '00_splash');

    // Home.
    await tester.pumpWidget(host(key, const DescentHomeScreen(), c));
    await _settle(tester, frames: 90);
    await _shot(tester, key, '01_home');

    Widget dialog(Widget child) => Scaffold(
      backgroundColor: const Color(0xFF041726),
      body: Center(child: Padding(padding: const EdgeInsets.all(14), child: child)),
    );
    for (final (name, w) in <(String, Widget)>[
      ('08_career', const CareerScreen()),
      ('09_series', SeriesScreen(series: Career.series.first)),
      ('10_briefing', dialog(EventBriefingSheet(event: Career.series.first.events[1]))),
      ('11_garage', const GarageScreen()),
      ('12_arsenal', const PowerUpGuideScreen()),
      ('13_achievements', dialog(const AchievementsPanel())),
      ('14_store', dialog(const StorePanel(initialTab: 1))),
      ('15_gift', dialog(const GiftPanel())),
    ]) {
      await tester.pumpWidget(host(key, w, c));
      await _settle(tester, frames: 40);
      await _shot(tester, key, name);
    }

    // Pilot select.
    await tester.pumpWidget(host(key, const Scaffold(backgroundColor: Colors.black, body: Align(alignment: Alignment.bottomCenter, child: PilotSelectSheet())), c));
    await _settle(tester);
    await _shot(tester, key, '02_pilots');

    // Story hub + a chapter.
    await tester.pumpWidget(host(key, const StoryScreen(), c));
    await _settle(tester);
    await _shot(tester, key, '03_story');
    await tester.pumpWidget(host(key, ChapterReader(chapter: DescentStory.chapters.first), c));
    await _settle(tester);
    await tester.tap(find.byType(GestureDetector).first);
    await _settle(tester);
    await tester.tap(find.byType(GestureDetector).first);
    await _settle(tester, frames: 40);
    await _shot(tester, key, '04_chapter');

    // Race: countdown, mid-race, results.
    final config = RaceFactory.descent(c.read(descentProgressProvider), seed: 777);
    await tester.pumpWidget(host(key, DescentRaceScreen(config: config), c));
    await _settle(tester, frames: 60);
    await _shot(tester, key, '05_countdown');
    await _settle(tester, frames: 60 * 12);
    await _shot(tester, key, '06_race');
    var guard = 0;
    while (find.text('RACE AGAIN').evaluate().isEmpty && guard < 60 * 120) {
      await tester.pump(const Duration(milliseconds: 16));
      if (guard % 30 == 0) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
      }
      guard++;
    }
    await _settle(tester, frames: 90);
    await _shot(tester, key, '07_results');
  });
}
