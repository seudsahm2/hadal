import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/descent_race_screen.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/descent/ui/race_factory.dart';
import 'package:material_ui/material_ui.dart';

IconData modeIcon(RaceMode m) => switch (m) {
  RaceMode.race => Icons.flag_rounded,
  RaceMode.duel => Icons.local_fire_department_rounded,
  RaceMode.timeTrial => Icons.timer_rounded,
  RaceMode.elimination => Icons.compress_rounded,
  RaceMode.echoTrail => Icons.timeline_rounded,
  RaceMode.targetRange => Icons.gps_fixed_rounded,
};

/// Shared screen header: back button + title + trailing widget.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Row(
        children: [
          HIconButton(
            icon: Icons.arrow_back_rounded,
            onTap: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: HText(title, size: 30, color: HUi.white),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class StarChip extends StatelessWidget {
  const StarChip(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return HPill(
      color: HUi.gold,
      padding: const EdgeInsets.fromLTRB(10, 4, 14, 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, color: HUi.gold, size: 20),
          const SizedBox(width: 5),
          Text(text, style: HUi.display(16)),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- series list

class CareerScreen extends ConsumerStatefulWidget {
  const CareerScreen({super.key});

  @override
  ConsumerState<CareerScreen> createState() => _CareerScreenState();
}

class _CareerScreenState extends ConsumerState<CareerScreen> {
  late final PageController _pc;

  @override
  void initState() {
    super.initState();
    final p = ref.read(descentProgressProvider);
    final latest = Career.series.lastIndexWhere(p.seriesUnlocked);
    _pc = PageController(
      viewportFraction: 0.40,
      initialPage: latest < 0 ? 0 : latest,
    );
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(descentProgressProvider);
    return Scaffold(
      backgroundColor: HUi.night,
      body: OceanBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              ScreenHeader(
                title: 'CAREER',
                trailing: StarChip('${p.totalStars}/${Career.maxStars}'),
              ),
              const SizedBox(height: 6),
              Text(
                'Choose a series. Earn stars to unlock the next.',
                style: HUi.body(15, color: HUi.mist),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pc,
                  itemCount: Career.series.length,
                  itemBuilder: (_, i) => _SeriesCard(series: Career.series[i]),
                ),
              ),
              const SizedBox(height: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeriesCard extends ConsumerWidget {
  const _SeriesCard({required this.series});
  final CareerSeries series;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(descentProgressProvider);
    final unlocked = p.seriesUnlocked(series);
    final earned = series.events.fold<int>(
      0,
      (a, e) => a + (p.stars[e.id] ?? 0),
    );
    return GestureDetector(
      onTap: unlocked
          ? () {
              HUi.tap();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SeriesScreen(series: series),
                ),
              );
            }
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
        child: RibbonPanel(
          title: series.name,
          titleSize: 22,
          tone: unlocked ? ChunkyTone.teal : ChunkyTone.steel,
          padding: const EdgeInsets.fromLTRB(14, 34, 14, 16),
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    HSurface(
                      cut: 12,
                      dim: !unlocked,
                      colors: const [
                        Color(0xFF1B5E86),
                        Color(0xFF0A2440),
                        Color(0xFF050F1D),
                      ],
                      child: const SizedBox.expand(),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: ColorFiltered(
                        colorFilter: unlocked
                            ? const ColorFilter.mode(
                                Colors.transparent,
                                BlendMode.dst,
                              )
                            : const ColorFilter.mode(
                                Color(0xFF041726),
                                BlendMode.srcATop,
                              ),
                        child: Image.asset(
                          series.cover,
                          cacheWidth: 400,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    if (!unlocked)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.lock_rounded,
                            color: Colors.white,
                            size: 56,
                          ),
                          const SizedBox(height: 6),
                          StarChip('${series.starsToUnlock} TO UNLOCK'),
                        ],
                      ),
                    Positioned(
                      left: 10,
                      top: 10,
                      child: HPill(
                        color: HUi.teal,
                        padding: const EdgeInsets.fromLTRB(10, 3, 12, 3),
                        child: HText(
                          '${ShipClass.names[series.classIndex]} CLASS',
                          size: 13,
                          color: HUi.teal,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                series.tagline,
                textAlign: TextAlign.center,
                style: HUi.body(15),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  StarChip('$earned/${series.maxStars}'),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Boss prize: ${series.bossReward}',
                      style: HUi.body(
                        13,
                        color: HUi.gold,
                        weight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- event grid

class SeriesScreen extends ConsumerWidget {
  const SeriesScreen({super.key, required this.series});
  final CareerSeries series;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(descentProgressProvider);
    final earned = series.events.fold<int>(
      0,
      (a, e) => a + (p.stars[e.id] ?? 0),
    );
    return Scaffold(
      backgroundColor: HUi.night,
      body: OceanBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              ScreenHeader(
                title: series.name,
                trailing: StarChip('$earned/${series.maxStars}'),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.35,
                  ),
                  itemCount: series.events.length,
                  itemBuilder: (_, i) => _EventTile(event: series.events[i]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EventTile extends ConsumerWidget {
  const _EventTile({required this.event});
  final CareerEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(descentProgressProvider);
    final unlocked = p.eventUnlocked(event);
    final stars = p.stars[event.id] ?? 0;
    final boss = event.isBoss;
    return GestureDetector(
      onTap: unlocked
          ? () {
              HUi.tap();
              showDialog<void>(
                context: context,
                barrierColor: const Color(0xCC000000),
                builder: (_) => Dialog(
                  backgroundColor: Colors.transparent,
                  insetPadding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                  child: EventBriefingSheet(event: event),
                ),
              );
            }
          : null,
      child: HSurface(
        cut: 16,
        dim: !unlocked,
        accent: boss ? HUi.coral : (stars == 3 ? HUi.gold : HUi.rim),
        colors: boss && unlocked
            ? const [Color(0xF2862036), Color(0xF23A0B18), Color(0xF5160409)]
            : null,
        child: Stack(
          children: [
            Positioned(
              right: -8,
              bottom: -8,
              child: Icon(
                modeIcon(event.mode),
                size: 110,
                color: Colors.white.withValues(alpha: 0.10),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      for (var i = 0; i < 3; i++)
                        Icon(
                          Icons.star_rounded,
                          size: 28,
                          color: i < stars ? HUi.gold : const Color(0x33FFFFFF),
                          shadows: i < stars
                              ? const [
                                  Shadow(
                                    color: Color(0xAAFF9A1F),
                                    blurRadius: 10,
                                  ),
                                ]
                              : null,
                        ),
                    ],
                  ),
                  const Spacer(),
                  HText(
                    '${event.index + 1}',
                    size: 30,
                    color: unlocked ? HUi.white : HUi.mist,
                    align: TextAlign.left,
                  ),
                  HText(
                    event.title.toUpperCase(),
                    size: 16,
                    align: TextAlign.left,
                    maxLines: 2,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(modeIcon(event.mode), color: HUi.gold, size: 16),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          event.mode.label,
                          style: HUi.body(
                            11,
                            color: HUi.gold,
                            weight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (!unlocked)
              const Center(
                child: Icon(Icons.lock_rounded, color: Colors.white, size: 46),
              ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- briefing

class EventBriefingSheet extends ConsumerWidget {
  const EventBriefingSheet({super.key, required this.event});
  final CareerEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(descentProgressProvider);
    final best = p.stars[event.id] ?? 0;
    final myClass = p.classOf(p.ship);
    final underpowered = myClass < event.classIndex;
    final labels = event.goalLabels();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: SingleChildScrollView(
          child: RibbonPanel(
            title: event.mode.label,
            tone: event.isBoss ? ChunkyTone.coral : ChunkyTone.teal,
            titleSize: 24,
            padding: const EdgeInsets.fromLTRB(16, 38, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                HText(event.title.toUpperCase(), size: 26, color: HUi.gold),
                const SizedBox(height: 6),
                Text(
                  event.mode.howTo,
                  textAlign: TextAlign.center,
                  style: HUi.body(16),
                ),
                const SizedBox(height: 14),
                for (var i = 0; i < 3; i++)
                  if (labels[i] != '—')
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: HSurface(
                        cut: 10,
                        accent: best > i ? HUi.gold : HUi.rim,
                        dim: best <= i,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        child: Row(
                          children: [
                            for (var k = 0; k <= i; k++)
                              const Icon(
                                Icons.star_rounded,
                                color: HUi.gold,
                                size: 22,
                              ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                labels[i],
                                style: HUi.body(15, weight: FontWeight.w800),
                              ),
                            ),
                            if (best > i)
                              const Icon(
                                Icons.check_circle_rounded,
                                color: HUi.lumen,
                              ),
                          ],
                        ),
                      ),
                    ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      'assets/images/lumen_crystal.png',
                      height: 26,
                      cacheHeight: 80,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '+${event.lumenPerStar} Lumen per new star',
                      style: HUi.body(
                        14,
                        color: HUi.lumen,
                        weight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                if (event.isBoss) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Beat ${event.bossName} to win: ${Career.series[event.series - 1].bossReward}',
                    textAlign: TextAlign.center,
                    style: HUi.body(
                      14,
                      color: HUi.gold,
                      weight: FontWeight.w900,
                    ),
                  ),
                ],
                if (underpowered) ...[
                  const SizedBox(height: 10),
                  HSurface(
                    cut: 10,
                    accent: HUi.coral,
                    colors: const [Color(0xCC5A1020), Color(0xCC260610)],
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: HUi.coral,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Rivals here run ${ShipClass.names[event.classIndex]} hulls. Yours is ${ShipClass.names[myClass]} — upgrade & reforge in the GARAGE.',
                            style: HUi.body(13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                ChunkyButton(
                  label: 'START',
                  icon: Icons.play_arrow_rounded,
                  height: 72,
                  onTap: () {
                    final nav = Navigator.of(context);
                    nav.pop();
                    nav.push(
                      PageRouteBuilder<void>(
                        pageBuilder: (_, _, _) => DescentRaceScreen(
                          config: RaceFactory.career(event, p),
                          event: event,
                        ),
                        transitionsBuilder: (_, a, _, child) =>
                            FadeTransition(opacity: a, child: child),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
