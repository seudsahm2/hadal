import 'package:hadal/core/ui/tap_gate.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/story/descent_story.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/descent/ui/meta_panels.dart';
import 'package:material_ui/material_ui.dart';

// ---------------------------------------------------------------- chapter

class ChapterReader extends ConsumerStatefulWidget {
  const ChapterReader({super.key, required this.chapter});
  final StoryChapter chapter;

  @override
  ConsumerState<ChapterReader> createState() => _ChapterReaderState();
}

class _ChapterReaderState extends ConsumerState<ChapterReader> {
  int _page = 0;

  int get _pages => widget.chapter.panels.length + 2; // title + panels + hook

  void _next() {
    HapticFeedback.selectionClick();
    HUi.tap();
    if (_page >= _pages - 1) {
      ref
          .read(descentProgressProvider.notifier)
          .markChapterSeen(widget.chapter.number);
      Navigator.of(context).pop();
      return;
    }
    setState(() => _page++);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.chapter;
    Widget content;
    if (_page == 0) {
      content = Column(
        key: const ValueKey('title'),
        mainAxisSize: MainAxisSize.min,
        children: [
          HText('CHAPTER ${c.number}', size: 26, color: HUi.teal),
          const SizedBox(height: 14),
          HText(
            c.title,
            size: 54,
            stroke: const Color(0xFF3B1F00),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFF3C4), HUi.gold, HUi.goldDeep],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'SEASON 1 · THE LANTERN',
            style: HUi.body(14, color: HUi.mist, weight: FontWeight.w800),
          ),
        ],
      );
    } else if (_page <= c.panels.length) {
      final p = c.panels[_page - 1];
      content = Column(
        key: ValueKey(_page),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (p.pilot != null) ...[
            Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Color(
                      PilotSpec.of(p.pilot!).colorArgb,
                    ).withValues(alpha: 0.45),
                    Colors.transparent,
                  ],
                ),
              ),
              child: Image.asset(
                'assets/images/${PilotSpec.of(p.pilot!).sprite}',
                cacheHeight: 420,
              ),
            ),
            const SizedBox(height: 10),
          ],
          RibbonPanel(
            title: p.speaker,
            titleSize: 18,
            tone: p.pilot != null ? ChunkyTone.gold : ChunkyTone.teal,
            padding: const EdgeInsets.fromLTRB(18, 30, 18, 20),
            child: Text(
              p.text,
              textAlign: TextAlign.center,
              style: HUi.body(20, weight: FontWeight.w700),
            ),
          ),
        ],
      );
    } else {
      content = Column(
        key: const ValueKey('hook'),
        mainAxisSize: MainAxisSize.min,
        children: [
          HText(c.hook, size: 32, color: HUi.gold),
          const SizedBox(height: 22),
          Text(
            'Win races to decode the Signal.',
            style: HUi.body(15, color: HUi.mist),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: HUi.night,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (TapGate.accept(holdMs: 220)) _next();
        },
        child: OceanBackdrop(
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 8, 0),
                  child: Row(
                    children: [
                      for (var i = 0; i < _pages; i++)
                        Expanded(
                          child: Container(
                            height: 3,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: i <= _page
                                  ? HUi.gold
                                  : const Color(0x26FFFFFF),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      const SizedBox(width: 10),
                      HIconButton(
                        icon: Icons.close_rounded,
                        size: 34,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 60),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: 640,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 380),
                            transitionBuilder: (child, a) => FadeTransition(
                              opacity: a,
                              child: ScaleTransition(
                                scale: Tween(begin: 0.94, end: 1.0).animate(a),
                                child: child,
                              ),
                            ),
                            child: content,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(bottom: 18),
                  child: HLabel('TAP TO CONTINUE', size: 10),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- story hub

class StoryScreen extends ConsumerStatefulWidget {
  const StoryScreen({super.key});

  @override
  ConsumerState<StoryScreen> createState() => _StoryScreenState();
}

class _StoryScreenState extends ConsumerState<StoryScreen> {
  /// -1 = the premise; otherwise the index of a decoded transmission.
  int _reading = -1;

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(descentProgressProvider);
    final frags = DescentStory.fragments;
    final f = _reading >= 0 ? frags[_reading] : null;
    return Scaffold(
      backgroundColor: HUi.night,
      body: OceanBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    HIconButton(
                      icon: Icons.arrow_back_rounded,
                      size: 40,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const HText('THE LANTERN', size: 24),
                        const SizedBox(height: 3),
                        Text(
                          'Season 1  ·  ${DescentStory.chapters.length} chapters  ·  ${frags.length} transmissions',
                          style: HUi.body(
                            11.5,
                            color: HUi.mist,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Chapters.
                      Expanded(
                        flex: 9,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const HLabel('CHAPTERS', size: 9.5),
                            const SizedBox(height: 6),
                            for (final c in DescentStory.chapters) ...[
                              Expanded(
                                child: _ChapterTile(
                                  chapter: c,
                                  unlocked: p.rank >= c.unlockRank,
                                  isNew:
                                      p.rank >= c.unlockRank &&
                                      c.number > p.chaptersSeen,
                                ),
                              ),
                              if (c != DescentStory.chapters.last)
                                const SizedBox(height: 6),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      // Reading pane + signal grid.
                      Expanded(
                        flex: 11,
                        child: HSurface(
                          cut: 14,
                          accent: f == null ? HUi.rim : HUi.teal,
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  HLabel(
                                    f == null
                                        ? 'THE STORY SO FAR'
                                        : '${f.stamp}  ·  ${f.source}',
                                    size: 9.5,
                                    color: f == null ? HUi.mist : HUi.teal,
                                  ),
                                  const Spacer(),
                                  if (f != null)
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () =>
                                          setState(() => _reading = -1),
                                      child: const HLabel(
                                        'BACK TO STORY',
                                        size: 9,
                                        color: HUi.gold,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 200),
                                  child: Align(
                                    key: ValueKey(_reading),
                                    alignment: Alignment.topLeft,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.topLeft,
                                      child: SizedBox(
                                        width: 400,
                                        child: Text(
                                          f?.text ?? DescentStory.premise,
                                          style: HUi.body(
                                            13,
                                            color: f == null
                                                ? HUi.mist
                                                : HUi.white,
                                            weight: FontWeight.w600,
                                          ).copyWith(height: 1.5),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Container(
                                height: 1,
                                margin: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                color: const Color(0x17FFFFFF),
                              ),
                              Row(
                                children: [
                                  const HLabel('THE SIGNAL', size: 9.5),
                                  const Spacer(),
                                  Text(
                                    '${p.fragments}/${frags.length} DECODED',
                                    style: HUi.body(
                                      9.5,
                                      color: HUi.teal,
                                    ).copyWith(letterSpacing: 1.4),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              for (var r = 0; r < 2; r++) ...[
                                if (r > 0) const SizedBox(height: 5),
                                Row(
                                  children: [
                                    for (var i = r * 9; i < r * 9 + 9; i++) ...[
                                      if (i > r * 9) const SizedBox(width: 5),
                                      Expanded(
                                        child: _SignalCell(
                                          index: i,
                                          exists: i < frags.length,
                                          decoded: i < p.fragments,
                                          isNext: i == p.fragments,
                                          active: i == _reading,
                                          onTap: () =>
                                              setState(() => _reading = i),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                              const SizedBox(height: 6),
                              Text(
                                p.fragments < frags.length
                                    ? 'Win a race to decode the next transmission.'
                                    : 'Every transmission decoded.',
                                style: HUi.body(
                                  10.5,
                                  color: HUi.mist,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SignalCell extends StatelessWidget {
  const _SignalCell({
    required this.index,
    required this.exists,
    required this.decoded,
    required this.isNext,
    required this.active,
    required this.onTap,
  });
  final int index;
  final bool exists;
  final bool decoded;
  final bool isNext;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (!exists) return const SizedBox(height: 26);
    final c = active
        ? HUi.gold
        : decoded
        ? HUi.teal
        : isNext
        ? HUi.gold.withValues(alpha: 0.6)
        : const Color(0x22FFFFFF);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: decoded
          ? () {
              HUi.tap();
              onTap();
            }
          : null,
      child: Container(
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: decoded
              ? c.withValues(alpha: active ? 0.22 : 0.10)
              : const Color(0x08FFFFFF),
          borderRadius: BorderRadius.circular(2),
          border: Border.all(color: c),
        ),
        child: decoded
            ? Text(
                (index + 1).toString().padLeft(2, '0'),
                style: HUi.body(9.5, color: active ? HUi.gold : HUi.white),
              )
            : Icon(
                isNext ? Icons.graphic_eq_rounded : Icons.lock_outline_rounded,
                size: 11,
                color: isNext ? HUi.gold : const Color(0x55FFFFFF),
              ),
      ),
    );
  }
}

class _ChapterTile extends StatelessWidget {
  const _ChapterTile({
    required this.chapter,
    required this.unlocked,
    required this.isNew,
  });
  final StoryChapter chapter;
  final bool unlocked;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    final accent = isNew ? HUi.gold : (unlocked ? HUi.rim : HUi.mist);
    return HSurface(
      cut: 10,
      accent: accent,
      dim: !unlocked,
      selected: isNew,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      onTap: unlocked
          ? () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ChapterReader(chapter: chapter),
              ),
            )
          : null,
      child: Row(
        children: [
          Text(
            chapter.number.toString().padLeft(2, '0'),
            style: HUi.display(
              16,
              color: unlocked ? accent : HUi.mist.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  chapter.title.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: HUi.display(
                    13.5,
                    color: unlocked ? HUi.white : HUi.mist,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  unlocked
                      ? (isNew ? 'New chapter' : 'Read again')
                      : 'Reach ${DepthRank.of(chapter.unlockRank).name} to unlock',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: HUi.body(
                    10.5,
                    color: isNew ? HUi.gold : HUi.mist,
                    weight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            unlocked ? Icons.chevron_right_rounded : Icons.lock_outline_rounded,
            color: unlocked ? HUi.white : HUi.mist,
            size: unlocked ? 22 : 16,
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ intro

class IntroScreen extends ConsumerWidget {
  const IntroScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: HUi.night,
      body: OceanBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 18, 28, 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 8,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const HLabel('SEASON 1', size: 10, color: HUi.teal),
                      const SizedBox(height: 6),
                      const HText(
                        'HADAL',
                        size: 56,
                        align: TextAlign.left,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFFFF4D6), HUi.gold, HUi.goldDeep],
                        ),
                      ),
                      const SizedBox(height: 4),
                      const HText(
                        'THE LANTERN',
                        size: 20,
                        align: TextAlign.left,
                      ),
                      const SizedBox(height: 26),
                      SizedBox(
                        width: 280,
                        child: ChunkyButton(
                          label: 'BEGIN THE DIVE',
                          sublabel: 'Chapter 1  ·  The Shift',
                          icon: Icons.play_arrow_rounded,
                          height: 58,
                          onTap: () {
                            ref
                                .read(descentProgressProvider.notifier)
                                .markIntroSeen();
                            Navigator.of(context).pushReplacement(
                              MaterialPageRoute<void>(
                                builder: (_) => ChapterReader(
                                  chapter: DescentStory.chapters.first,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  flex: 11,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 1200),
                    builder: (_, k, child) => Opacity(opacity: k, child: child),
                    child: Center(
                      child: FitPanel(
                        maxWidth: 520,
                        child: RibbonPanel(
                          title: 'MERIDIAN',
                          titleSize: 18,
                          padding: const EdgeInsets.fromLTRB(20, 30, 20, 18),
                          child: Text(
                            DescentStory.premise,
                            style: HUi.body(14, weight: FontWeight.w600)
                                .copyWith(
                                  height: 1.6,
                                  color: const Color(0xFFDCE7F0),
                                ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------- pilot select

class PilotSelectSheet extends ConsumerStatefulWidget {
  const PilotSelectSheet({super.key});

  @override
  ConsumerState<PilotSelectSheet> createState() => _PilotSelectSheetState();
}

class _PilotSelectSheetState extends ConsumerState<PilotSelectSheet> {
  late int _index;

  @override
  void initState() {
    super.initState();
    final current = ref.read(descentProgressProvider).pilot;
    _index = PilotSpec.all.indexWhere((p) => p.id == current);
  }

  @override
  Widget build(BuildContext context) {
    final progress = ref.watch(descentProgressProvider);
    final pilot = PilotSpec.all[_index];
    final unlocked = progress.isPilotUnlocked(pilot);
    final selected = progress.pilot == pilot.id;
    final color = Color(pilot.colorArgb);
    final bio = DescentStory.bios[pilot.id]!;

    final Widget action;
    if (!unlocked && pilot.unlock == PilotUnlockKind.pearls) {
      action = ChunkyButton(
        label: 'UNLOCK  ·  ${pilot.unlockValue}',
        sublabel: 'Pearls  ·  you have ${progress.pearls}',
        icon: Icons.lock_open_rounded,
        height: 50,
        onTap: () {
          if (!ref.read(descentProgressProvider.notifier).buyPilot(pilot.id)) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Not enough Pearls')));
          }
        },
      );
    } else {
      action = ChunkyButton(
        label: selected
            ? 'IN THE SEAT'
            : (unlocked ? 'SELECT ${pilot.name.split(' ').first}' : 'LOCKED'),
        sublabel: unlocked ? null : 'Earn ${pilot.unlockValue} career stars',
        tone: selected || !unlocked ? ChunkyTone.steel : ChunkyTone.gold,
        icon: selected
            ? Icons.check_rounded
            : (unlocked
                  ? Icons.play_arrow_rounded
                  : Icons.lock_outline_rounded),
        height: 50,
        enabled: unlocked,
        onTap: () {
          ref.read(descentProgressProvider.notifier).selectPilot(pilot.id);
          Navigator.of(context).pop();
        },
      );
    }

    return Container(
      height: MediaQuery.of(context).size.height * 0.92,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFA0C1C2E), Color(0xFC060F1B)],
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
        border: Border(top: BorderSide(color: Color(0x40FFFFFF))),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 3,
                decoration: BoxDecoration(
                  color: const Color(0x40FFFFFF),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const HText('PILOTS', size: 20),
                  const SizedBox(width: 12),
                  Text(
                    'Each pilot flies a home hull and brings one perk.',
                    style: HUi.body(
                      11.5,
                      color: HUi.mist,
                      weight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  HIconButton(
                    icon: Icons.close_rounded,
                    size: 32,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Roster.
                    SizedBox(
                      width: 190,
                      child: Column(
                        children: [
                          for (var i = 0; i < PilotSpec.all.length; i++) ...[
                            if (i > 0) const SizedBox(height: 6),
                            Expanded(
                              child: _RosterRow(
                                pilot: PilotSpec.all[i],
                                active: i == _index,
                                current: progress.pilot == PilotSpec.all[i].id,
                                unlocked: progress.isPilotUnlocked(
                                  PilotSpec.all[i],
                                ),
                                onTap: () => setState(() => _index = i),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    // Portrait.
                    Expanded(
                      flex: 9,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                radius: 0.7,
                                colors: [
                                  color.withValues(
                                    alpha: unlocked ? 0.22 : 0.06,
                                  ),
                                  color.withValues(alpha: 0),
                                ],
                              ),
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            child: Opacity(
                              key: ValueKey(pilot.id),
                              opacity: unlocked ? 1 : 0.25,
                              child: Image.asset(
                                'assets/images/${pilot.sprite}',
                                cacheHeight: 520,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                          if (!unlocked)
                            const Icon(
                              Icons.lock_outline_rounded,
                              color: HUi.white,
                              size: 40,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    // Dossier.
                    Expanded(
                      flex: 10,
                      child: HSurface(
                        cut: 14,
                        accent: color,
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            HLabel('AGE ${bio.age}', size: 9.5, color: color),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: HText(
                                pilot.name,
                                size: 22,
                                align: TextAlign.left,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              bio.tagline,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: HUi.body(
                                11.5,
                                color: HUi.mist,
                                weight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.topLeft,
                                child: SizedBox(
                                  width: 280,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        bio.why,
                                        style: HUi.body(
                                          12.5,
                                          weight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        bio.quote,
                                        style: HUi.body(
                                          12,
                                          color: color,
                                        ).copyWith(fontStyle: FontStyle.italic),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              height: 1,
                              margin: const EdgeInsets.symmetric(vertical: 8),
                              color: const Color(0x17FFFFFF),
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.bolt_rounded,
                                  color: color,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      HLabel(
                                        'PERK  ·  ${pilot.perk.name}',
                                        size: 9.5,
                                        color: color,
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        pilot.perk.text,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: HUi.body(
                                          11.5,
                                          weight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            action,
                          ],
                        ),
                      ),
                    ),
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

class _RosterRow extends StatelessWidget {
  const _RosterRow({
    required this.pilot,
    required this.active,
    required this.current,
    required this.unlocked,
    required this.onTap,
  });
  final PilotSpec pilot;
  final bool active;
  final bool current;
  final bool unlocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(pilot.colorArgb);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HUi.tap();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          color: active
              ? color.withValues(alpha: 0.12)
              : const Color(0x0AFFFFFF),
          borderRadius: BorderRadius.circular(3),
          border: Border.all(
            color: active
                ? color.withValues(alpha: 0.45)
                : const Color(0x14FFFFFF),
          ),
        ),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 3,
              margin: const EdgeInsets.symmetric(vertical: 8),
              color: active ? color : const Color(0x00000000),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pilot.name.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: HUi.display(
                      12.5,
                      color: unlocked ? HUi.white : HUi.mist,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    pilot.perk.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: HUi.body(
                      10,
                      color: unlocked ? color : HUi.mist,
                      weight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            if (current)
              const Icon(Icons.check_rounded, size: 16, color: HUi.lumen)
            else if (!unlocked)
              const Icon(Icons.lock_outline_rounded, size: 14, color: HUi.mist),
            const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }
}
