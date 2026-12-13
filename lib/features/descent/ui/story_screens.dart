import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/story/descent_story.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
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
        onTap: _next,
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
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: i <= _page
                                  ? HUi.gold
                                  : const Color(0x446FE3FF),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 60),
                    child: Center(
                      child: SingleChildScrollView(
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
                const Padding(
                  padding: EdgeInsets.only(bottom: 22),
                  child: HText('TAP TO CONTINUE', size: 16, color: HUi.mist),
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

class StoryScreen extends ConsumerWidget {
  const StoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(descentProgressProvider);
    return Scaffold(
      backgroundColor: HUi.night,
      body: OceanBackdrop(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
            children: [
              Row(
                children: [
                  _BackButton(onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 12),
                  const HText('THE LANTERN', size: 34, color: HUi.gold),
                ],
              ),
              const SizedBox(height: 16),
              RibbonPanel(
                title: 'THE STORY SO FAR',
                titleSize: 18,
                padding: const EdgeInsets.fromLTRB(16, 30, 16, 16),
                child: Text(
                  DescentStory.premise,
                  style: HUi.body(15, color: HUi.mist, weight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 20),
              const HText(
                'CHAPTERS',
                size: 22,
                color: HUi.teal,
                align: TextAlign.left,
              ),
              const SizedBox(height: 8),
              for (final c in DescentStory.chapters) ...[
                _ChapterTile(
                  chapter: c,
                  unlocked: p.rank >= c.unlockRank,
                  isNew: p.rank >= c.unlockRank && c.number > p.chaptersSeen,
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 14),
              HText(
                'THE SIGNAL  ${p.fragments}/${DescentStory.fragments.length}',
                size: 22,
                color: HUi.teal,
                align: TextAlign.left,
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < DescentStory.fragments.length; i++) ...[
                _FragmentTile(
                  index: i,
                  decoded: i < p.fragments,
                  isNext: i == p.fragments,
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HIconButton(icon: Icons.arrow_back_rounded, onTap: onTap);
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
    return GestureDetector(
      onTap: unlocked
          ? () {
              HUi.tap();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ChapterReader(chapter: chapter),
                ),
              );
            }
          : null,
      child: HSurface(
        cut: 20,
        accent: isNew ? HUi.gold : (unlocked ? HUi.rim : HUi.mist),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(-0.3, -0.4),
                  colors: unlocked
                      ? const [Color(0xFFFFE27A), HUi.goldDeep]
                      : const [Color(0xFF55708A), Color(0xFF26394B)],
                ),
                border: Border.all(color: Colors.white, width: 2.5),
              ),
              child: Center(
                child: unlocked
                    ? HText('${chapter.number}', size: 28, stroke: HUi.goldLip)
                    : const Icon(
                        Icons.lock_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HText(
                    chapter.title,
                    size: 21,
                    color: unlocked ? HUi.white : HUi.mist,
                    align: TextAlign.left,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    unlocked
                        ? (isNew ? 'NEW — tap to read' : 'Read again')
                        : 'Reach ${DepthRank.of(chapter.unlockRank).name} (${chapter.unlockRank}) to unlock',
                    style: HUi.body(
                      13,
                      color: isNew ? HUi.gold : HUi.mist,
                      weight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            if (unlocked)
              const Icon(
                Icons.chevron_right_rounded,
                color: Colors.white,
                size: 32,
              ),
          ],
        ),
      ),
    );
  }
}

class _FragmentTile extends StatelessWidget {
  const _FragmentTile({
    required this.index,
    required this.decoded,
    required this.isNext,
  });
  final int index;
  final bool decoded;
  final bool isNext;

  @override
  Widget build(BuildContext context) {
    final f = DescentStory.fragments[index];
    final locked = !decoded && !isNext;
    return HSurface(
      cut: 16,
      accent: isNext ? HUi.gold : const Color(0x556FE3FF),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: locked
          ? Row(
              children: [
                const Icon(
                  Icons.lock_rounded,
                  color: Color(0x886FE3FF),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Text(
                  'Transmission ${index + 1} — locked',
                  style: HUi.body(14, color: const Color(0x99B7D6EA)),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${f.stamp}  ${f.source}',
                  style: HUi.body(
                    12,
                    color: isNext ? HUi.gold : HUi.teal,
                    weight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  decoded ? f.text : 'Win a race to decode this transmission.',
                  style: HUi.body(
                    15,
                    color: decoded ? HUi.white : HUi.mist,
                    weight: FontWeight.w600,
                  ),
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
            padding: const EdgeInsets.fromLTRB(20, 30, 20, 22),
            child: Column(
              children: [
                const HText(
                  'HADAL',
                  size: 64,
                  stroke: Color(0xFF3B1F00),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFFFF3C4), HUi.gold, HUi.goldDeep],
                  ),
                ),
                const HText(
                  'SEASON 1 · THE LANTERN',
                  size: 18,
                  color: HUi.teal,
                ),
                const SizedBox(height: 24),
                Expanded(
                  child: SingleChildScrollView(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 1200),
                      builder: (_, k, child) =>
                          Opacity(opacity: k, child: child),
                      child: RibbonPanel(
                        title: 'MERIDIAN',
                        titleSize: 22,
                        padding: const EdgeInsets.fromLTRB(18, 34, 18, 18),
                        child: Text(
                          DescentStory.premise,
                          style: HUi.body(
                            17,
                            weight: FontWeight.w600,
                          ).copyWith(height: 1.55),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ChunkyButton(
                  label: 'BEGIN THE DIVE',
                  sublabel: 'Chapter 1 — The Shift',
                  icon: Icons.play_arrow_rounded,
                  height: 76,
                  onTap: () {
                    ref.read(descentProgressProvider.notifier).markIntroSeen();
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            ChapterReader(chapter: DescentStory.chapters.first),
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

// ----------------------------------------------------------- pilot select

class PilotSelectSheet extends ConsumerStatefulWidget {
  const PilotSelectSheet({super.key});

  @override
  ConsumerState<PilotSelectSheet> createState() => _PilotSelectSheetState();
}

class _PilotSelectSheetState extends ConsumerState<PilotSelectSheet> {
  late final PageController _pc;
  late int _index;

  @override
  void initState() {
    super.initState();
    final current = ref.read(descentProgressProvider).pilot;
    _index = PilotSpec.all.indexWhere((p) => p.id == current);
    _pc = PageController(initialPage: _index, viewportFraction: 0.72);
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = ref.watch(descentProgressProvider);
    final pilot = PilotSpec.all[_index];
    final unlocked = progress.isPilotUnlocked(pilot);
    final selected = progress.pilot == pilot.id;
    return Container(
      height: MediaQuery.of(context).size.height * 0.94,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0B4F7A), Color(0xFF062A45), Color(0xFF041726)],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: HUi.rim, width: 3),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 6),
            Container(
              width: 54,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0x886FE3FF),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 4),
            const HText('CHOOSE YOUR PILOT', size: 22, color: HUi.gold),
            Expanded(
              child: PageView.builder(
                controller: _pc,
                itemCount: PilotSpec.all.length,
                onPageChanged: (i) {
                  HUi.tap();
                  setState(() => _index = i);
                },
                itemBuilder: (_, i) => _PilotCard(
                  pilot: PilotSpec.all[i],
                  unlocked: progress.isPilotUnlocked(PilotSpec.all[i]),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < PilotSpec.all.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: i == _index ? 22 : 10,
                    height: 10,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: i == _index ? HUi.gold : const Color(0x886FE3FF),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(120, 6, 120, 8),
              child: !unlocked && pilot.unlock == PilotUnlockKind.pearls
                  ? ChunkyButton(
                      label: 'UNLOCK · ${pilot.unlockValue} PEARLS',
                      sublabel: 'You have ${progress.pearls}',
                      icon: Icons.lock_open_rounded,
                      height: 56,
                      onTap: () {
                        if (!ref
                            .read(descentProgressProvider.notifier)
                            .buyPilot(pilot.id)) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Not enough Pearls')),
                          );
                        }
                      },
                    )
                  : ChunkyButton(
                      label: selected
                          ? 'SELECTED'
                          : (unlocked
                                ? 'SELECT ${pilot.name.split(' ').first}'
                                : 'LOCKED'),
                      sublabel: unlocked
                          ? 'PERK: ${pilot.perk.name}'
                          : 'Earn ${pilot.unlockValue} career stars',
                      tone: selected
                          ? ChunkyTone.teal
                          : (unlocked ? ChunkyTone.gold : ChunkyTone.steel),
                      icon: selected
                          ? Icons.check_rounded
                          : (unlocked
                                ? Icons.play_arrow_rounded
                                : Icons.lock_rounded),
                      height: 56,
                      enabled: unlocked,
                      onTap: () {
                        ref
                            .read(descentProgressProvider.notifier)
                            .selectPilot(pilot.id);
                        Navigator.of(context).pop();
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PilotCard extends StatelessWidget {
  const _PilotCard({required this.pilot, required this.unlocked});
  final PilotSpec pilot;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    final bio = DescentStory.bios[pilot.id]!;
    final color = Color(pilot.colorArgb);
    // Normalised stats for the bars.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: HSurface(
        cut: 22,
        accent: color,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 190,
                    height: 190,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          color.withValues(alpha: 0.45),
                          color.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                  ColorFiltered(
                    colorFilter: unlocked
                        ? const ColorFilter.mode(
                            Colors.transparent,
                            BlendMode.dst,
                          )
                        : const ColorFilter.mode(
                            Color(0xFF05080C),
                            BlendMode.srcATop,
                          ),
                    child: Image.asset(
                      'assets/images/${pilot.sprite}',
                      cacheHeight: 520,
                      fit: BoxFit.contain,
                      color: pilot.id == PilotId.wick && unlocked
                          ? const Color(0x55FFD166)
                          : null,
                      colorBlendMode: BlendMode.srcATop,
                    ),
                  ),
                  if (!unlocked)
                    const Icon(
                      Icons.lock_rounded,
                      color: Colors.white,
                      size: 54,
                    ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              flex: 6,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    HText(pilot.name, size: 26, color: color),
                    Text(
                      'AGE ${bio.age} · ${bio.tagline}',
                      textAlign: TextAlign.center,
                      style: HUi.body(
                        13,
                        color: HUi.mist,
                        weight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      bio.why,
                      textAlign: TextAlign.center,
                      style: HUi.body(14, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      bio.quote,
                      textAlign: TextAlign.center,
                      style: HUi.body(
                        13,
                        color: color,
                      ).copyWith(fontStyle: FontStyle.italic),
                    ),
                    const SizedBox(height: 10),
                    HSurface(
                      cut: 14,
                      accent: color.withValues(alpha: 0.7),
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          Icon(Icons.bolt_rounded, color: color, size: 30),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                HText(
                                  'PERK: ${pilot.perk.name}',
                                  size: 16,
                                  color: color,
                                  align: TextAlign.left,
                                ),
                                Text(
                                  pilot.perk.text,
                                  style: HUi.body(13, weight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
