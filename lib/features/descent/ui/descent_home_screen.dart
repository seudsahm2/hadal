import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/core/dev/dev_mode.dart';
import 'package:hadal/features/descent/ui/dev_panel.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/career_screens.dart';
import 'package:hadal/features/descent/ui/garage_screen.dart';
import 'package:hadal/features/descent/ui/meta_panels.dart';
import 'package:hadal/features/descent/ui/descent_race_screen.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/descent/ui/ship_model_view.dart';
import 'package:hadal/features/descent/ui/race_factory.dart';
import 'package:hadal/features/descent/ui/story_screens.dart';
import 'package:hadal/features/monetization/ads/ad_service.dart';
import 'package:material_ui/material_ui.dart';

class DescentHomeScreen extends ConsumerStatefulWidget {
  const DescentHomeScreen({super.key});

  @override
  ConsumerState<DescentHomeScreen> createState() => _DescentHomeScreenState();
}

class _DescentHomeScreenState extends ConsumerState<DescentHomeScreen>
    with SingleTickerProviderStateMixin {
  late final DescentGame _attract = DescentGame(
    config: RaceFactory.attract(DateTime.now().millisecond * 7919 + 17),
  );
  late final AnimationController _bob = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();

  // Hidden developer mode: 7 taps on the HADAL title within 3 s.
  int _titleTaps = 0;
  DateTime _firstTap = DateTime(2000);

  void _titleTapped() {
    if (!DevMode.allowed) return;
    final now = DateTime.now();
    if (now.difference(_firstTap).inMilliseconds > 3000) {
      _firstTap = now;
      _titleTaps = 0;
    }
    _titleTaps++;
    if (_titleTaps >= 7) {
      _titleTaps = 0;
      setState(() => DevMode.instance.enabled = true);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('Developer mode on - DEV button in the top bar'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    HadalAudioEngine.instance.preloadV2().then((_) {
      HadalAudioEngine.instance.playMusic(HadalMusic.menu);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = ref.read(descentProgressProvider);
      if (!p.introSeen) {
        _push(const IntroScreen());
      } else if (p.giftAvailable(todayKey())) {
        _panel(const GiftPanel());
      }
    });
  }

  @override
  void dispose() {
    _bob.dispose();
    super.dispose();
  }

  /// Pause the live background while another screen covers it (battery).
  Future<void> _push(Widget screen) async {
    _attract.pauseEngine();
    _bob.stop();
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => screen,
        transitionDuration: const Duration(milliseconds: 380),
        transitionsBuilder: (_, a, _, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
    if (mounted) {
      _attract.resumeEngine();
      _bob.repeat();
      HadalAudioEngine.instance.playMusic(HadalMusic.menu);
    }
  }

  Future<void> _panel(Widget panel) async {
    _attract.pauseEngine();
    await showPanel(context, panel);
    if (mounted) _attract.resumeEngine();
  }

  void _descend() => _push(
    DescentRaceScreen(
      config: RaceFactory.descent(ref.read(descentProgressProvider)),
    ),
  );

  Future<void> _daily() async {
    final p = ref.read(descentProgressProvider);
    if (p.dailyAttempts >= DescentProgress.freeDailyAttempts) {
      final watch = await showDialog<bool>(
        context: context,
        barrierColor: const Color(0xCC000000),
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(24),
          child: RibbonPanel(
            title: 'OUT OF DIVES',
            tone: ChunkyTone.coral,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Today\'s trench shifts again at 03:17 UTC.\nWatch a short transmission for one more dive?',
                  textAlign: TextAlign.center,
                  style: HUi.body(16),
                ),
                const SizedBox(height: 18),
                ChunkyButton(
                  label: 'WATCH  +1 DIVE',
                  icon: Icons.play_circle_fill_rounded,
                  height: 58,
                  onTap: () => Navigator.pop(ctx, true),
                ),
                const SizedBox(height: 10),
                ChunkyButton(
                  label: 'LATER',
                  tone: ChunkyTone.steel,
                  height: 50,
                  onTap: () => Navigator.pop(ctx, false),
                ),
              ],
            ),
          ),
        ),
      );
      if (watch != true) return;
      final ok = await HadalAdService.instance.showRewardedAd(
        RewardedPlacement.extraDailyShift,
      );
      if (!ok) return;
      ref.read(descentProgressProvider.notifier).grantDailyAttempt();
    }
    if (!mounted) return;
    await _push(
      DescentRaceScreen(
        config: RaceFactory.daily(ref.read(descentProgressProvider)),
      ),
    );
  }

  void _pilots() {
    _attract.pauseEngine();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const PilotSelectSheet(),
    ).whenComplete(() {
      if (mounted) _attract.resumeEngine();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(descentProgressProvider);
    final pilot = PilotSpec.of(p.pilot);
    final ship = ShipSpec.of(p.ship);
    final cls = p.classOf(p.ship);
    final newChapter = p.chaptersUnlocked > p.chaptersSeen;
    final dailyLeft = (DescentProgress.freeDailyAttempts - p.dailyAttempts)
        .clamp(0, 9);
    final pilotColor = Color(pilot.colorArgb);
    final giftReady = p.giftAvailable(todayKey());

    Widget topIcon({
      required Widget child,
      required String label,
      VoidCallback? onTap,
      bool alert = false,
    }) => GestureDetector(
      onTap: () {
        HUi.tap();
        onTap?.call();
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          SizedBox(
            height: 38,
            child: HPill(
              padding: const EdgeInsets.fromLTRB(10, 3, 14, 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(width: 26, height: 26, child: child),
                  const SizedBox(width: 6),
                  Text(label, style: HUi.display(15)),
                ],
              ),
            ),
          ),
          if (alert)
            Positioned(
              right: -4,
              top: -6,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: HUi.coralDeep,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Center(
                  child: HText('!', size: 12, strokeWidth: 2),
                ),
              ),
            ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: GameWidget(game: _attract)),
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Color(0x8803121F),
                      Color(0x6603121F),
                      Color(0xCC03121F),
                      Color(0xE603121F),
                    ],
                    stops: [0.0, 0.4, 0.62, 1.0],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              child: Column(
                children: [
                  // Top bar: achievements · completion · gift | currencies · shop.
                  Row(
                    children: [
                      topIcon(
                        child: const Icon(
                          Icons.emoji_events_rounded,
                          color: HUi.gold,
                          size: 28,
                        ),
                        label:
                            '${p.achievementsDone}/${Achievement.all.length}',
                        alert: p.hasUnclaimed,
                        onTap: () => _panel(const AchievementsPanel()),
                      ),
                      const SizedBox(width: 8),
                      topIcon(
                        child: const Icon(
                          Icons.bar_chart_rounded,
                          color: HUi.lumen,
                          size: 28,
                        ),
                        label: '${p.completion.toStringAsFixed(0)}%',
                        onTap: () => _panel(const StatsPanel()),
                      ),
                      const SizedBox(width: 8),
                      topIcon(
                        child: const Icon(
                          Icons.card_giftcard_rounded,
                          color: HUi.coral,
                          size: 26,
                        ),
                        label: giftReady ? 'GIFT' : 'DAY ${p.giftStreak}',
                        alert: giftReady,
                        onTap: () => _panel(const GiftPanel()),
                      ),
                      const Spacer(),
                      topIcon(
                        child: Image.asset(
                          'assets/images/lumen_crystal.png',
                          cacheHeight: 96,
                        ),
                        label: '${p.lumen}  +',
                        onTap: () => _panel(const StorePanel(initialTab: 2)),
                      ),
                      const SizedBox(width: 8),
                      topIcon(
                        child: const Center(child: PearlIcon(size: 24)),
                        label: '${p.pearls}  +',
                        onTap: () => _panel(const StorePanel(initialTab: 1)),
                      ),
                      const SizedBox(width: 8),
                      topIcon(
                        child: const Icon(
                          Icons.workspace_premium_rounded,
                          color: HUi.gold,
                          size: 26,
                        ),
                        label: 'SHOP',
                        onTap: () => _panel(const StorePanel()),
                      ),
                      if (DevMode.instance.enabled) ...[
                        const SizedBox(width: 8),
                        topIcon(
                          child: const Icon(
                            Icons.developer_mode_rounded,
                            color: HUi.coral,
                            size: 26,
                          ),
                          label: 'DEV',
                          onTap: () async {
                            await _panel(const DevPanel());
                            if (mounted) setState(() {});
                          },
                        ),
                      ],
                    ],
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        // Left: title + ship showcase.
                        Expanded(
                          flex: 5,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(height: 8),
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: _titleTapped,
                                  child: const HText(
                                    'HADAL',
                                    size: 64,
                                    stroke: Color(0xFF3B1F00),
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Color(0xFFFFF3C4),
                                        HUi.gold,
                                        HUi.goldDeep,
                                      ],
                                    ),
                                  ),
                                ),
                                const HText(
                                  'THE LANTERN',
                                  size: 18,
                                  color: HUi.teal,
                                ),
                                const SizedBox(height: 6),
                                GestureDetector(
                                  onTap: () => _push(const GarageScreen()),
                                  child: Column(
                                    children: [
                                      AnimatedBuilder(
                                        animation: _bob,
                                        builder: (_, child) =>
                                            Transform.translate(
                                              offset: Offset(
                                                0,
                                                math.sin(
                                                      _bob.value * math.pi * 2,
                                                    ) *
                                                    6,
                                              ),
                                              child: Transform.rotate(
                                                angle:
                                                    math.sin(
                                                      _bob.value * math.pi * 2,
                                                    ) *
                                                    0.04,
                                                child: child,
                                              ),
                                            ),
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            Container(
                                              width: 150,
                                              height: 150,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                gradient: RadialGradient(
                                                  colors: [
                                                    pilotColor.withValues(
                                                      alpha: 0.5,
                                                    ),
                                                    pilotColor.withValues(
                                                      alpha: 0,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            SizedBox(
                                              width: 260,
                                              height: 160,
                                              child: ShipModelView(
                                                ship: ship,
                                                accent: pilotColor,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      HText(
                                        '${pilot.name.split(' ').first} · ${ship.name}',
                                        size: 20,
                                        color: pilotColor,
                                      ),
                                      Text(
                                        '${ShipClass.names[cls]} CLASS  ·  ${ship.special.name}  ·  ${pilot.perk.name}',
                                        style: HUi.body(
                                          12,
                                          color: HUi.mist,
                                          weight: FontWeight.w900,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Right: actions.
                        Expanded(
                          flex: 4,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              ChunkyButton(
                                label: 'CAREER',
                                sublabel:
                                    '★ ${p.totalStars} / ${Career.maxStars}  ·  bosses · new ships',
                                icon: Icons.flag_rounded,
                                height: 70,
                                fontSize: 32,
                                onTap: () => _push(const CareerScreen()),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: ChunkyButton(
                                      label: 'QUICK RACE',
                                      tone: ChunkyTone.teal,
                                      icon: Icons.bolt_rounded,
                                      height: 54,
                                      fontSize: 18,
                                      onTap: _descend,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: ChunkyButton(
                                      label: 'DAILY',
                                      sublabel: dailyLeft > 0
                                          ? '$dailyLeft dives left'
                                          : 'Watch for +1',
                                      tone: ChunkyTone.teal,
                                      icon: Icons.today_rounded,
                                      height: 54,
                                      fontSize: 18,
                                      onTap: _daily,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceEvenly,
                                children: [
                                  RoundModeButton(
                                    label: 'GARAGE',
                                    size: 58,
                                    onTap: () => _push(const GarageScreen()),
                                    child: const FittedBox(
                                      child: Icon(
                                        Icons.build_rounded,
                                        color: HUi.gold,
                                        shadows: [
                                          Shadow(color: HUi.ink, blurRadius: 4),
                                        ],
                                      ),
                                    ),
                                  ),
                                  RoundModeButton(
                                    label: 'PILOTS',
                                    size: 58,
                                    onTap: _pilots,
                                    child: Image.asset(
                                      'assets/images/${pilot.sprite}',
                                      cacheHeight: 200,
                                    ),
                                  ),
                                  RoundModeButton(
                                    label: 'ARSENAL',
                                    size: 58,
                                    onTap: () =>
                                        _push(const PowerUpGuideScreen()),
                                    child: Image.asset(
                                      'assets/images/proj_hydro_shock_nova.png',
                                      cacheWidth: 200,
                                    ),
                                  ),
                                  RoundModeButton(
                                    label: 'STORY',
                                    size: 58,
                                    badge: newChapter ? 'NEW' : null,
                                    onTap: () => _push(const StoryScreen()),
                                    child: const FittedBox(
                                      child: Icon(
                                        Icons.auto_stories_rounded,
                                        color: HUi.gold,
                                        shadows: [
                                          Shadow(color: HUi.ink, blurRadius: 4),
                                        ],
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
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
