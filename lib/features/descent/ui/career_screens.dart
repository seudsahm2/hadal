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
  const ScreenHeader({
    super.key,
    required this.title,
    this.trailing,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Row(
        children: [
          HIconButton(
            icon: Icons.arrow_back_rounded,
            size: 40,
            onTap: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: HText(title, size: 24, color: HUi.white),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: HUi.body(
                        11.5,
                        color: HUi.mist,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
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
          const Icon(Icons.star_rounded, color: HUi.gold, size: 16),
          const SizedBox(width: 5),
          Text(text, style: HUi.display(14)),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- series list

class CareerScreen extends ConsumerWidget {
  const CareerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(descentProgressProvider);
    return Scaffold(
      backgroundColor: HUi.night,
      body: OceanBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              ScreenHeader(
                title: 'CAREER',
                subtitle: 'Five series. Earn stars to open the next.',
                trailing: StarChip('${p.totalStars}/${Career.maxStars}'),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < Career.series.length; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(
                          child: _SeriesCard(
                            series: Career.series[i],
                            number: i + 1,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeriesCard extends ConsumerWidget {
  const _SeriesCard({required this.series, required this.number});
  final CareerSeries series;
  final int number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(descentProgressProvider);
    final unlocked = p.seriesUnlocked(series);
    final earned = series.events.fold<int>(
      0,
      (a, e) => a + (p.stars[e.id] ?? 0),
    );
    final done = earned >= series.maxStars;
    final accent = !unlocked ? HUi.mist : (done ? HUi.gold : HUi.teal);
    return HSurface(
      cut: 14,
      dim: !unlocked,
      accent: accent,
      onTap: unlocked
          ? () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SeriesScreen(series: series),
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Cover art.
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.1),
                      radius: 0.9,
                      colors: [
                        accent.withValues(alpha: unlocked ? 0.16 : 0.04),
                        const Color(0x00000000),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 26, 10, 4),
                  child: Opacity(
                    opacity: unlocked ? 1 : 0.18,
                    child: Image.asset(
                      series.cover,
                      cacheWidth: 360,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  top: 10,
                  child: Text(
                    '0$number',
                    style: HUi.display(
                      15,
                      color: accent.withValues(alpha: 0.9),
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  top: 12,
                  child: HLabel(
                    ShipClass.names[series.classIndex],
                    size: 9,
                    color: HUi.mist,
                  ),
                ),
                if (!unlocked)
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.lock_outline_rounded,
                          color: HUi.white,
                          size: 30,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${series.starsToUnlock} ★ TO OPEN',
                          style: HUi.body(
                            11,
                            color: HUi.white,
                          ).copyWith(letterSpacing: 1.4),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: HText(
                    series.name,
                    size: 17,
                    color: unlocked ? HUi.white : HUi.mist,
                    align: TextAlign.left,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  series.tagline,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: HUi.body(11, color: HUi.mist, weight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                // Progress rail.
                ClipRRect(
                  borderRadius: BorderRadius.circular(1),
                  child: LinearProgressIndicator(
                    value: earned / series.maxStars,
                    minHeight: 3,
                    backgroundColor: const Color(0x1FFFFFFF),
                    valueColor: AlwaysStoppedAnimation(
                      done ? HUi.gold : HUi.teal,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.star_rounded, color: HUi.gold, size: 14),
                    const SizedBox(width: 3),
                    Text(
                      '$earned/${series.maxStars}',
                      style: HUi.body(11.5, color: HUi.white),
                    ),
                    const Spacer(),
                    Flexible(
                      flex: 6,
                      child: Text(
                        series.bossReward,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: HUi.body(
                          10.5,
                          color: HUi.gold,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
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
    final ev = series.events;
    final cols = (ev.length / 2).ceil();
    Widget row(int start) => Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = start; i < start + cols; i++) ...[
            if (i > start) const SizedBox(width: 10),
            Expanded(
              child: i < ev.length
                  ? _EventTile(event: ev[i])
                  : const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
    return Scaffold(
      backgroundColor: HUi.night,
      body: OceanBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              ScreenHeader(
                title: series.name,
                subtitle:
                    '${ShipClass.names[series.classIndex]} class  ·  Boss prize: ${series.bossReward}',
                trailing: StarChip('$earned/${series.maxStars}'),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Column(
                    children: [row(0), const SizedBox(height: 10), row(cols)],
                  ),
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
    final accent = boss ? HUi.coral : (stars == 3 ? HUi.gold : HUi.rim);
    return HSurface(
      cut: 12,
      dim: !unlocked,
      accent: accent,
      colors: boss && unlocked
          ? const [Color(0xF04A1220), Color(0xF2240810), Color(0xF5110308)]
          : null,
      onTap: unlocked
          ? () => showDialog<void>(
              context: context,
              barrierColor: const Color(0xD9000000),
              builder: (_) => Dialog(
                backgroundColor: Colors.transparent,
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                child: EventBriefingSheet(event: event),
              ),
            )
          : null,
      child: Stack(
        children: [
          Positioned(
            right: -6,
            bottom: -10,
            child: Icon(
              modeIcon(event.mode),
              size: 78,
              color: Colors.white.withValues(alpha: unlocked ? 0.06 : 0.03),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      (event.index + 1).toString().padLeft(2, '0'),
                      style: HUi.display(
                        15,
                        color: unlocked
                            ? accent
                            : HUi.mist.withValues(alpha: 0.6),
                      ),
                    ),
                    const Spacer(),
                    if (unlocked)
                      for (var i = 0; i < 3; i++)
                        Icon(
                          Icons.star_rounded,
                          size: 15,
                          color: i < stars ? HUi.gold : const Color(0x2EFFFFFF),
                        )
                    else
                      const Icon(
                        Icons.lock_outline_rounded,
                        size: 16,
                        color: HUi.mist,
                      ),
                  ],
                ),
                const Spacer(),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: HText(
                    event.title,
                    size: 15,
                    align: TextAlign.left,
                    color: unlocked ? HUi.white : HUi.mist,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      modeIcon(event.mode),
                      color: boss ? HUi.coral : HUi.gold,
                      size: 12,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        event.mode.label.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: HUi.body(
                          9.5,
                          color: boss ? HUi.coral : HUi.gold,
                        ).copyWith(letterSpacing: 1.4),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- briefing

class EventBriefingSheet extends ConsumerWidget {
  const EventBriefingSheet({super.key, required this.event});
  final CareerEvent event;

  void _start(BuildContext context, DescentProgress p) {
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
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(descentProgressProvider);
    final best = p.stars[event.id] ?? 0;
    final myClass = p.classOf(p.ship);
    final underpowered = myClass < event.classIndex;
    final labels = event.goalLabels();
    final accent = event.isBoss ? HUi.coral : HUi.teal;

    Widget goal(int i) {
      final done = best > i;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: HSurface(
            cut: 10,
            accent: done ? HUi.gold : HUi.rim,
            dim: !done,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  SizedBox(
                    width: 62,
                    child: Row(
                      children: [
                        for (var k = 0; k < 3; k++)
                          Icon(
                            Icons.star_rounded,
                            size: 19,
                            color: k <= i
                                ? (done
                                      ? HUi.gold
                                      : HUi.gold.withValues(alpha: 0.75))
                                : const Color(0x26FFFFFF),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: HUi.body(15, weight: FontWeight.w700),
                    ),
                  ),
                  Icon(
                    done
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 20,
                    color: done ? HUi.lumen : const Color(0x33FFFFFF),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final goals = [
      for (var i = 0; i < 3; i++)
        if (labels[i] != '—') i,
    ];

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 340),
        child: RibbonPanel(
          title: event.mode.label,
          tone: event.isBoss ? ChunkyTone.coral : ChunkyTone.teal,
          titleSize: 20,
          padding: const EdgeInsets.fromLTRB(22, 30, 22, 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Left: the brief.
              Expanded(
                flex: 10,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HLabel(
                      'EVENT ${event.index + 1}  ·  ${ShipClass.names[event.classIndex]} CLASS',
                      size: 10,
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: HText(
                        event.title,
                        size: 30,
                        color: HUi.white,
                        align: TextAlign.left,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      event.mode.howTo,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: HUi.body(
                        14,
                        color: HUi.mist,
                        weight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Image.asset(
                          'assets/images/lumen_crystal.png',
                          height: 20,
                          cacheHeight: 60,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '+${event.lumenPerStar}',
                          style: HUi.display(16, color: HUi.lumen),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'LUMEN PER NEW STAR',
                          style: HUi.body(
                            10,
                            color: HUi.mist,
                          ).copyWith(letterSpacing: 1.6),
                        ),
                      ],
                    ),
                    if (event.isBoss) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Defeat ${event.bossName}  ·  ${Career.series[event.series - 1].bossReward}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: HUi.body(12, color: HUi.gold),
                      ),
                    ],
                    if (underpowered) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: HUi.coral,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Rivals run ${ShipClass.names[event.classIndex]} hulls · yours is ${ShipClass.names[myClass]}. Upgrade in the Garage.',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: HUi.body(
                                11.5,
                                color: const Color(0xFFFFB3BB),
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    ChunkyButton(
                      label: 'START',
                      icon: Icons.play_arrow_rounded,
                      height: 56,
                      onTap: () => _start(context, p),
                    ),
                  ],
                ),
              ),
              Container(
                width: 1,
                margin: const EdgeInsets.symmetric(horizontal: 20),
                color: const Color(0x1AFFFFFF),
              ),
              // Right: the objectives.
              Expanded(
                flex: 11,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const HLabel('OBJECTIVES', size: 10),
                        const Spacer(),
                        Text(
                          '$best / 3',
                          style: HUi.display(
                            13,
                            color: best > 0 ? HUi.gold : HUi.mist,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.star_rounded,
                          size: 15,
                          color: best > 0 ? HUi.gold : HUi.mist,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final i in goals) goal(i),
                    for (var k = goals.length; k < 3; k++) const Spacer(),
                    const SizedBox(height: 2),
                    Container(height: 1, color: accent.withValues(alpha: 0)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
