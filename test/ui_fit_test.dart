import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/story/descent_story.dart';
import 'package:hadal/features/descent/ui/career_screens.dart';
import 'package:hadal/features/descent/ui/garage_screen.dart';
import 'package:hadal/features/descent/ui/meta_panels.dart';
import 'package:hadal/features/descent/ui/story_screens.dart';
import 'package:material_ui/material_ui.dart';

/// Every menu screen and panel must lay out without overflow (and therefore
/// without needing to scroll) on small, typical and large landscape phones.
void main() {
  setUpAll(() async => HadalStorageService.instance.init());

  Widget panel(Widget child) => Scaffold(
    body: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      child: FitPanel(child: child),
    ),
  );

  final screens = <(String, Widget)>[
    ('career', const CareerScreen()),
    ('series', SeriesScreen(series: Career.series.first)),
    ('series-boss', SeriesScreen(series: Career.series.last)),
    ('briefing', panel(EventBriefingSheet(event: Career.series.first.events[1]))),
    ('briefing-boss', panel(EventBriefingSheet(event: Career.series.last.events.last))),
    ('garage', const GarageScreen()),
    ('powerups', const PowerUpGuideScreen()),
    ('achievements', panel(const AchievementsPanel())),
    ('store-premium', panel(const StorePanel())),
    ('store-pearls', panel(const StorePanel(initialTab: 1))),
    ('store-lumen', panel(const StorePanel(initialTab: 2))),
    ('gift', panel(const GiftPanel())),
    ('stats', panel(const StatsPanel())),
    ('pilots', const Scaffold(body: Align(alignment: Alignment.bottomCenter, child: PilotSelectSheet()))),
    ('story', const StoryScreen()),
    ('intro', const IntroScreen()),
    ('chapter', ChapterReader(chapter: DescentStory.chapters.first)),
  ];
  const sizes = <(String, Size, double)>[
    ('small 732x360', Size(732 * 2.0, 360 * 2.0), 2.0),
    ('phone 851x393', Size(2340, 1080), 2.75),
    ('wide 915x412', Size(915 * 2.625, 412 * 2.625), 2.625),
    ('tablet 1280x800', Size(2560, 1600), 2.0),
  ];

  for (final (name, w) in screens) {
    for (final (label, size, dpr) in sizes) {
      testWidgets('$name fits on $label', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = dpr;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(ProviderScope(child: MaterialApp(home: w)));
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
        // No vertical scrolling anywhere (a horizontal one-item turntable
        // like the garage ship swiper is allowed).
        final vertical = tester
            .widgetList<Scrollable>(find.byType(Scrollable))
            .where((s) => axisDirectionToAxis(s.axisDirection) == Axis.vertical);
        expect(vertical, isEmpty);
      });
    }
  }
}
