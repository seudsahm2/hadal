import '../render/frame_policy.dart';
import '../render/graphics_settings.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/multiplayer/data/friends.dart';
import 'package:hadal/features/multiplayer/data/rivals.dart';
import 'package:hadal/features/multiplayer/presentation/pilot_menu.dart';
import 'package:hadal/features/multiplayer/presentation/shelf_battle_screen.dart';
import 'package:hadal/features/multiplayer/data/running_race.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/core/dev/dev_mode.dart';
import 'package:hadal/features/descent/ui/account_panel.dart';
import 'package:hadal/features/descent/ui/dev_panel.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/progress/save_sync.dart';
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
import 'package:hadal/features/descent/ui/save_panels.dart';
import 'package:hadal/features/descent/ui/story_screens.dart';
import 'package:hadal/features/monetization/ads/ad_consent.dart';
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
      if (RunningRace.pending) {
        // The gift can wait, the seat cannot.
        _push(const ShelfBattleScreen(back: true));
      } else if (!p.introSeen) {
        _push(const IntroScreen());
      } else if (p.giftAvailable(todayKey())) {
        _panel(const GiftPanel());
      } else {
        _inFront();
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
    await Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => screen,
        transitionDuration: const Duration(milliseconds: 380),
        transitionsBuilder: (_, a, _, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
    if (mounted) {
      // Brings in what the online races paid.
      if (screen is ShelfBattleScreen) {
        unawaited(ref.read(saveSyncProvider.notifier).sync());
      }
      _attract.resumeEngine();
      _bob.repeat();
      HadalAudioEngine.instance.playMusic(HadalMusic.menu);
      _inFront();
    }
  }

  Future<void> _graphics() async {
    final current=GraphicsSettings.mode;
    final reports=GraphicsSettings.reports;
    _attract.pauseEngine();
    final choice=await showDialog<GraphicsPreference>(
      context:context,builder:(ctx)=>AlertDialog(
        backgroundColor:const Color(0xff062233),scrollable:true,
        title:const Text('Sunlit Shelf graphics',style:TextStyle(color:Colors.white,fontWeight:FontWeight.w800)),
        content:SizedBox(width:400,child:Column(mainAxisSize:MainAxisSize.min,children:[
          for(final mode in GraphicsPreference.values)
            ListTile(
              dense:true, visualDensity:VisualDensity.compact, contentPadding:EdgeInsets.zero,
              leading:Icon(current==mode?Icons.radio_button_checked:Icons.radio_button_unchecked,color:const Color(0xff94f5e5)),
              title:Text(['Auto','Battery Saver','Quality'][mode.index],style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w700)),
              subtitle:Text(['Balance detail and frame rate as you race.','Aim for 30 world frames per second.','Start with more detail and adapt under load.'][mode.index],style:const TextStyle(color:Colors.white70)),
              onTap:()=>Navigator.pop(ctx,mode)),
        ])),
        actions:[
          if(reports.isNotEmpty)TextButton(onPressed:()=>showDialog<void>(context:ctx,builder:(dialog)=>AlertDialog(
            scrollable:true,title:const Text('Recent Shelf races'),
            content:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              for(final entry in reports)Padding(padding:const EdgeInsets.symmetric(vertical:10),child:Text(entry,style:const TextStyle(fontSize:13))),
            ]),
            actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('CLOSE'))],
          )),child:const Text('RACE STATS')),
          TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('CLOSE'))],
      ));
    if(mounted)_attract.resumeEngine();
    if(choice!=null)await GraphicsSettings.select(choice);
  }

  Future<void> _panel(Widget panel) async {
    _attract.pauseEngine();
    await showPanel(context, panel);
    if (!mounted) return;
    _attract.resumeEngine();
    _inFront();
  }

  /// Questions belong here, where they never cover a race.
  void _inFront() {
    _offerChoice();
    unawaited(
      AdConsent.instance.ask(
        calm: () => mounted && (ModalRoute.of(context)?.isCurrent ?? false),
      ),
    );
  }

  /// Asks once by itself, and only while the home screen is in front. After
  /// that the account button carries the reminder.
  bool _choiceOffered = false;
  void _offerChoice() {
    if (_choiceOffered ||
        ref.read(saveSyncProvider).status != SaveStatus.choose ||
        !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return;
    }
    _choiceOffered = true;
    _panel(const SaveChoicePanel());
  }

  void _descend() => _push(
    DescentRaceScreen(
      config: RaceFactory.descent(ref.read(descentProgressProvider)),
    ),
  );

  Future<void> _daily() async {
    final p = ref.read(descentProgressProvider);
    if (p.dailyAttempts >= DescentProgress.freeDailyAttempts) {
      final ads = HadalAdService.instance;
      unawaited(ads.prepare(AdKind.rewarded));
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
                  'Today\'s trench shifts again at 03:17 UTC.'
                  '${ads.available ? '\nWatch an ad for one more dive?' : ''}',
                  textAlign: TextAlign.center,
                  style: HUi.body(16),
                ),
                const SizedBox(height: 18),
                if (ads.available) ...[
                  ChunkyButton(
                    label: 'WATCH AD  +1 DIVE',
                    icon: Icons.play_circle_fill_rounded,
                    height: 58,
                    onTap: () => Navigator.pop(ctx, true),
                  ),
                  const SizedBox(height: 10),
                ],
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
      final ok = await ads.showRewardedAd(RewardedPlacement.extraDailyShift);
      if (!ok) {
        if (mounted) tellPilot(context, noAdText);
        return;
      }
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
    final choosing =
        ref.watch(saveSyncProvider.select((s) => s.status)) ==
        SaveStatus.choose;
    ref.listen(saveSyncProvider, (_, _) => _offerChoice());
    final pilot = PilotSpec.of(p.pilot);
    final ship = ShipSpec.of(p.ship);
    final cls = p.classOf(p.ship);
    final newChapter = p.chaptersUnlocked > p.chaptersSeen;
    final dailyLeft = (DescentProgress.freeDailyAttempts - p.dailyAttempts)
        .clamp(0, 9);
    final pilotColor = Color(pilot.colorArgb);
    final giftReady = p.giftAvailable(todayKey());

    Widget iconBtn(
      IconData icon, {
      required VoidCallback onTap,
      bool alert = false,
      Color color = HUi.white,
    }) => Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          HIconButton(icon: icon, size: 34, accent: HUi.rim, onTap: onTap),
          if (alert)
            Positioned(
              right: 2,
              top: -2,
              child: Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: HUi.coral,
                  shape: BoxShape.circle,
                  border: Border.all(color: HUi.night, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );

    Widget currency(Widget icon, String v, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(left: 8),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (!TapGate.accept()) return;
          HUi.tap();
          onTap();
        },
        child: Container(
          height: 34,
          padding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
          decoration: BoxDecoration(
            color: const Color(0xB3061220),
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: const Color(0x26FFFFFF)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 18, height: 18, child: Center(child: icon)),
              const SizedBox(width: 8),
              Text(v, style: HUi.display(14)),
              const SizedBox(width: 8),
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: HUi.gold.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(2),
                ),
                child: const Icon(Icons.add_rounded, size: 15, color: HUi.gold),
              ),
            ],
          ),
        ),
      ),
    );

    Widget navTile(
      String label,
      IconData icon,
      VoidCallback onTap, {
      bool badge = false,
    }) => Expanded(
      child: HSurface(
        cut: 10,
        accent: HUi.rim,
        dim: true,
        onTap: onTap,
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: HUi.white.withValues(alpha: 0.9), size: 20),
                  const SizedBox(height: 5),
                  Text(
                    label,
                    style: HUi.body(
                      9.5,
                      color: HUi.mist,
                    ).copyWith(letterSpacing: 1.6),
                  ),
                ],
              ),
            ),
            if (badge)
              Positioned(
                right: 8,
                top: 7,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: HUi.coral,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: Text('NEW', style: HUi.body(8, color: HUi.white)),
                ),
              ),
          ],
        ),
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
                      Color(0x9903121F),
                      Color(0x5503121F),
                      Color(0xB303121F),
                      Color(0xEB020A14),
                    ],
                    stops: [0.0, 0.38, 0.6, 1.0],
                  ),
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xA6020A14),
                      Color(0x00020A14),
                      Color(0x00020A14),
                      Color(0xB3020A14),
                    ],
                    stops: [0.0, 0.22, 0.75, 1.0],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
              child: Column(
                children: [
                  // ------------------------------------------------ top bar
                  Row(
                    children: [
                      Expanded(child:FittedBox(alignment:Alignment.centerLeft,fit:BoxFit.scaleDown,child:
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _titleTapped,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const HText(
                              'HADAL',
                              size: 26,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0xFFFFF4D6),
                                  HUi.gold,
                                  HUi.goldDeep,
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: HLabel(
                                'THE LANTERN',
                                size: 9.5,
                                color: HUi.teal.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ))),

                      currency(
                        Image.asset(
                          'assets/images/lumen_crystal.png',
                          cacheHeight: 60,
                        ),
                        '${p.lumen}',
                        () => _panel(const StorePanel(initialTab: 2)),
                      ),
                      currency(
                        const PearlIcon(size: 15),
                        '${p.pearls}',
                        () => _panel(const StorePanel(initialTab: 1)),
                      ),
                      const SizedBox(width: 6),
                      iconBtn(
                        Icons.card_giftcard_rounded,
                        alert: giftReady,
                        onTap: () => _panel(const GiftPanel()),
                      ),
                      iconBtn(
                        Icons.emoji_events_outlined,
                        alert: p.hasUnclaimed,
                        onTap: () => _panel(const AchievementsPanel()),
                      ),
                      iconBtn(
                        Icons.insights_rounded,
                        onTap: () => _panel(const StatsPanel()),
                      ),
                      iconBtn(
                        Icons.person_outline_rounded,
                        alert: choosing,
                        onTap: () => _panel(const AccountPanel()),
                      ),
                      iconBtn(
                        Icons.storefront_rounded,
                        onTap: () => _panel(const StorePanel()),
                      ),
                      Tooltip(message:'Graphics', child:iconBtn(Icons.display_settings_rounded,onTap: _graphics)),
                      if (DevMode.instance.enabled)
                        iconBtn(
                          Icons.developer_mode_rounded,
                          onTap: () async {
                            await _panel(const DevPanel());
                            if (mounted) setState(() {});
                          },
                        ),
                    ],
                  ),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // -------------------------------------- hero ship
                        Expanded(
                          flex: 11,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              if (TapGate.accept()) _push(const GarageScreen());
                            },
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: AnimatedBuilder(
                                    animation: _bob,
                                    builder: (_, child) => Transform.translate(
                                      offset: Offset(
                                        0,
                                        math.sin(_bob.value * math.pi * 2) * 5,
                                      ),
                                      child: child,
                                    ),
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Positioned(
                                          bottom: 6,
                                          child: Container(
                                            width: 240,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(200),
                                              gradient: RadialGradient(
                                                colors: [
                                                  pilotColor.withValues(
                                                    alpha: 0.28,
                                                  ),
                                                  pilotColor.withValues(
                                                    alpha: 0,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        FittedBox(
                                          child: SizedBox(
                                            width: 330,
                                            height: 200,
                                            child: ShipModelView(
                                              ship: ship,
                                              accent: pilotColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                HLabel(
                                  'PILOT  ·  ${pilot.name.toUpperCase()}',
                                  size: 9.5,
                                  color: pilotColor.withValues(alpha: 0.95),
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: HText(
                                          ship.name,
                                          size: 28,
                                          align: TextAlign.left,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    HPill(
                                      color: HUi.gold,
                                      padding: const EdgeInsets.fromLTRB(
                                        8,
                                        3,
                                        10,
                                        3,
                                      ),
                                      child: Text(
                                        '${ShipClass.names[cls]} CLASS',
                                        style: HUi.body(
                                          10,
                                          color: HUi.gold,
                                        ).copyWith(letterSpacing: 1.4),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    Text(
                                      '${ship.special.name}  ·  ${pilot.perk.name}',
                                      style: HUi.body(
                                        11.5,
                                        color: HUi.mist,
                                        weight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      'GARAGE  ›',
                                      style: HUi.body(
                                        10,
                                        color: HUi.teal,
                                      ).copyWith(letterSpacing: 1.6),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 20),
                        // -------------------------------------- menu
                        Expanded(
                          flex: 8,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: ChunkyButton(
                                      label: 'CAREER',
                                      sublabel:
                                          '${p.totalStars} / ${Career.maxStars} stars',
                                      icon: Icons.flag_rounded,
                                      height: 64,
                                      fontSize: 15,
                                      onTap: () => _push(const CareerScreen()),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Consumer(
                                      builder: (context, ref, _) {
                                        final beaten = rivalNews(context, ref);
                                        final news =
                                            friendsOnScreen(
                                              context,
                                              ref,
                                            )?.news ??
                                            (beaten > 0
                                                ? 'Record beaten'
                                                : null);
                                        return ChunkyButton(
                                          label: 'MULTIPLAYER',
                                          sublabel: news ?? '2–6 pilots',
                                          icon: news == null
                                              ? Icons.groups_rounded
                                              : Icons.mail_rounded,
                                          tone: ChunkyTone.teal,
                                          height: 64,
                                          fontSize: 13,
                                          onTap: () =>
                                              _push(const ShelfBattleScreen()),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: ChunkyButton(
                                      label: 'QUICK RACE',
                                      tone: ChunkyTone.steel,
                                      icon: Icons.bolt_rounded,
                                      height: 48,
                                      fontSize: 13,
                                      onTap: _descend,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: ChunkyButton(
                                      label: 'DAILY',
                                      sublabel: dailyLeft > 0
                                          ? '$dailyLeft dives left'
                                          : 'watch for +1',
                                      tone: ChunkyTone.steel,
                                      icon: Icons.today_rounded,
                                      height: 48,
                                      fontSize: 13,
                                      onTap: _daily,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                height: 62,
                                child: Row(
                                  children: [
                                    navTile(
                                      'GARAGE',
                                      Icons.tune_rounded,
                                      () => _push(const GarageScreen()),
                                    ),
                                    const SizedBox(width: 8),
                                    navTile(
                                      'PILOTS',
                                      Icons.person_outline_rounded,
                                      _pilots,
                                    ),
                                    const SizedBox(width: 8),
                                    navTile(
                                      'POWER-UPS',
                                      Icons.auto_awesome_outlined,
                                      () => _push(const PowerUpGuideScreen()),
                                    ),
                                    const SizedBox(width: 8),
                                    navTile(
                                      'STORY',
                                      Icons.menu_book_outlined,
                                      () => _push(const StoryScreen()),
                                      badge: newChapter,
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
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
