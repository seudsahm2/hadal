import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/presentation/battle_lobby.dart';
import 'package:hadal/features/multiplayer/presentation/pilot_menu.dart';
import '../render/frame_policy.dart';
import '../render/graphics_settings.dart';
import '../render/phone_heat.dart';
import 'package:hadal/app/screen_pace.dart';
import 'dart:ui' as timings show FrameTiming, FramePhase;
import 'dart:async';
import 'dart:math' as math;

import 'package:flame/game.dart' hide Matrix4;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/sim/ocean_course.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/render/descent_hud_model.dart';
import 'package:hadal/features/descent/render/combat_marks.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/story/descent_story.dart';
import 'package:hadal/features/descent/ui/descent_ui_kit.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/descent/ui/race_factory.dart';
import 'package:hadal/features/descent/ui/story_screens.dart';
import 'package:hadal/core/dev/dev_mode.dart';
import 'package:hadal/features/descent/ui/underwater_lens.dart';
import 'package:hadal/features/monetization/ads/ad_service.dart';
import 'package:hadal/features/profile/presentation/player_profile_controller.dart';
import 'package:material_ui/material_ui.dart';

part 'shelf_hud.dart';

class DescentRaceScreen extends ConsumerStatefulWidget {
  const DescentRaceScreen({
    super.key,
    required this.config,
    this.event,
    this.preview = false,
    this.battle,
    this.next = RaceFactory.descent,
    this.search,
  });

  /// The race after this one, unless it is a career event or the daily.
  final RaceConfig Function(DescentProgress) next;

  /// An online search that goes on behind this race and may end it.
  final BattleSession? search;
  final BattleSession? battle;
  final bool preview;
  final RaceConfig config;

  /// Career event being played (null = quick race / daily).
  final CareerEvent? event;

  @override
  ConsumerState<DescentRaceScreen> createState() => _DescentRaceScreenState();
}

class _DescentRaceScreenState extends ConsumerState<DescentRaceScreen> with WidgetsBindingObserver {
  late DescentGame _game;
  late RaceConfig _config;
  CareerEvent? _event;
  RaceReward? _reward;
  bool _paused = false;
  bool _doubled = false;

  int? _steerPointer;
  double _anchorX = 0;
  double _anchorY = 0;
  final ValueNotifier<Offset?> _touch = ValueNotifier(null);
  final ValueNotifier<double> _steerValue = ValueNotifier(0);
  static final ValueNotifier<double> _climbVis = ValueNotifier(0);
  static const double _steerRadius = 86;

  /// Soft response: a small dead zone, then a curve that keeps small thumb
  /// moves gentle and saves full authority for a full push.
  static double _shape(double v) {
    final a = v.abs();
    if (a < 0.08) return 0;
    final t = ((a - 0.08) / 0.92).clamp(0.0, 1.0);
    return v.sign * (0.35 * t + 0.65 * t * t);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _config = widget.config;
    _event = widget.event;
    _game = DescentGame(config: _config, onRaceComplete: _onComplete, battle: widget.battle);
    HadalBinding.pace.claim();
    WidgetsBinding.instance.addTimingsCallback(_measure);
    PhoneHeat.status.addListener(_heat);
    PhoneHeat.watch();
    _heat();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted || _leaving) return;
    _foreground=state==AppLifecycleState.resumed;
    _game.resetFrameHistory();
    _game.metrics.breakWindow();
    if (_foreground) return;
    _steerPointer = null;
    _touch.value = null;
    _steerValue.value = 0;
    _climbVis.value = 0;
    if (!_game.readyForInput.value) return;
    _game.setSteer(0);
    _game.setClimb(0);
    _game.setKnife(false);
    if (widget.battle == null && !_paused && _game.hud.outcome.value == null) {
      _togglePause();
    }
  }

  void _heat()=>_game.policy.heat(PhoneHeat.status.value);
  bool _foreground=true;
  @override
  void didHaveMemoryPressure() => _game.resetFrameHistory(memory:true);

  void _measure(List<timings.FrameTiming> frames) {
    if(!mounted || !_foreground || _paused || !_game.readyForInput.value ||
        _game.sim.phase!=RacePhase.racing || _game.hud.outcome.value!=null) {return;}
    final battle=widget.battle;
    if(battle!=null && battle.stage!=BattleStage.racing)return;
    for(final f in frames){
      final stamp=f.timestampInMicroseconds(timings.FramePhase.vsyncStart);
      final build=f.buildDuration.inMicroseconds,raster=f.rasterDuration.inMicroseconds;
      if(_game.adaptive)_game.policy.frame(stamp,build,raster);
      if(_game.adaptive || battle!=null)_game.metrics.frame(stamp,build,raster);
    }
    if(_game.adaptive)_game.metrics.policy=_game.policy;
    // Battery Saver counts in every ocean, also where nothing else adapts.
    HadalBinding.pace.halved=_game.adaptive
        ? _game.policy.target==30
        : GraphicsSettings.mode==GraphicsPreference.battery;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _game.saveGraphics();
    HadalBinding.pace.release();
    WidgetsBinding.instance.removeTimingsCallback(_measure);
    PhoneHeat.status.removeListener(_heat);
    _touch.dispose();
    _steerValue.dispose();
    super.dispose();
  }

  void _onComplete(RaceOutcome o) {
    if(widget.battle!=null)return;
    final ctrl = ref.read(descentProgressProvider.notifier);
    final e = _event;
    final RaceReward reward;
    if (e != null) {
      final stars = e.starsFor(
        place: o.place,
        racers: o.standings.length,
        orbs: o.orbs,
        score: o.score,
        time: o.time,
        eliminated: o.eliminated,
      );
      reward = ctrl.applyCareer(e, o, stars);
    } else {
      reward = ctrl.applyOutcome(o, daily: _config.isDaily);
    }
    HapticFeedback.mediumImpact();
    if (!mounted) return;
    setState(() => _reward = reward);
    // While the results are read, never during a race.
    if (_adDue) unawaited(HadalAdService.instance.prepare(AdKind.interstitial));
  }

  // --------------------------------------------------------------- steering

  void _down(PointerDownEvent e) {
    if (_steerPointer != null) return;
    _steerPointer = e.pointer;
    _anchorX = e.localPosition.dx;
    _anchorY = e.localPosition.dy;
    _touch.value = e.localPosition;
    _steerValue.value = 0;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _steerPointer) return;
    final x = e.localPosition.dx;
    var dx = x - _anchorX;
    if (dx > _steerRadius) {
      _anchorX = x - _steerRadius;
      dx = _steerRadius;
    } else if (dx < -_steerRadius) {
      _anchorX = x + _steerRadius;
      dx = -_steerRadius;
    }
    final v = dx / _steerRadius;
    // Vertical: drag up to climb, down to dive (same floating stick).
    final y = e.localPosition.dy;
    var dy = y - _anchorY;
    if (dy > _steerRadius) {
      _anchorY = y - _steerRadius;
      dy = _steerRadius;
    } else if (dy < -_steerRadius) {
      _anchorY = y + _steerRadius;
      dy = -_steerRadius;
    }
    _steerValue.value = v;
    _touch.value = Offset(_anchorX, _anchorY);
    _game.setSteer(_shape(v));
    _game.setClimb(_shape(-dy / _steerRadius) * 0.85);
    _climbVis.value = dy / _steerRadius;
  }

  void _up(PointerEvent e) {
    if (e.pointer != _steerPointer) return;
    _steerPointer = null;
    _touch.value = null;
    _steerValue.value = 0;
    _game.setSteer(0);
    _game.setClimb(0);
    _climbVis.value = 0;
  }

  // ---------------------------------------------------------------- actions

  void _togglePause() {
    if (widget.battle != null) {
      widget.battle!.neutral();
      showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Leave the race?'),
          content: Text(
            !widget.battle!.individualDnf
                ? 'The race keeps running. Leaving cancels this test race for everyone.'
                : widget.battle!.pilotFinished
                    ? 'Your finish stands. Other pilots can keep racing.'
                    : 'Leaving forfeits your place. Other pilots can keep racing.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('STAY')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('LEAVE')),
          ],
        ),
      ).then((leave) {
        if (mounted && leave == true) {
          widget.battle!.forfeit();
          _quit();
        }
      });
      return;
    }
    _game.resetFrameHistory();
    _game.metrics.breakWindow();
    setState(() => _paused = !_paused);
    if (_paused) {
      _game.pauseEngine();
    } else {
      _game.resumeEngine();
    }
  }

  /// An advertisement must not hide an online race that starts.
  bool get _searching => widget.search?.stage == BattleStage.queued;

  bool get _adDue {
    if (_searching) return false;
    final p = ref.read(descentProgressProvider);
    final noAds = ref.read(playerProfileProvider).hasNoAdsLicense;
    final won = (_game.hud.outcome.value?.place ?? 4) == 1;
    // Policy (HADAL v2 §5): never in the first 5 races, never after a win,
    // at most one per 3 races.
    return !noAds && !won && p.races >= 5 && p.races % 3 == 0;
  }

  Future<void> _maybeInterstitial() async {
    if (_adDue) await HadalAdService.instance.showInterstitialAd();
  }

  void _restartShelfPreview() {
    _config = RaceConfig(
      seed: DateTime.now().microsecondsSinceEpoch & 0x7fffffff,
      setups: _config.setups,
      ocean: _config.ocean,
      laps: _config.laps,
    );
    _restart(_config);
  }

  Future<void> _raceAgain() async {
    if (_leaving || _game.hud.outcome.value == null) return;
    if (widget.preview) {
      setState(() {
        _reward = null;
        _doubled = false;
      });
      _restartShelfPreview();
      return;
    }
    await _maybeInterstitial();
    if (!mounted || _leaving) return;
    final p = ref.read(descentProgressProvider);
    if (_config.isDaily &&
        p.dailyAttempts >= DescentProgress.freeDailyAttempts) {
      _leave();
      return;
    }
    final e = _event;
    final next = e != null
        ? RaceFactory.career(e, p)
        : (_config.isDaily ? RaceFactory.daily(p) : widget.next(p));
    setState(() {
      _config = next;
      _reward = null;
      _doubled = false;
    });
    _restart(next);
  }

  /// Set once this screen has started leaving; nothing may restart the
  /// race or pop a second time after that.
  bool _leaving = false;

  void _leave() {
    if (_leaving || !mounted) return;
    _leaving = true;
    _game.pauseEngine();
    if (!Navigator.of(context).canPop()) {
      // The standalone device preview has no route underneath the race.
      SystemNavigator.pop();
      return;
    }
    Navigator.of(context).pop();
  }

  void _quit() {
    if (_leaving) return;
    _leave();
  }

  Future<void> _home() async {
    if (_leaving) return;
    await _maybeInterstitial();
    _leave();
  }

  /// Career: jump straight into the next event (no dead ends).
  Future<void> _continue() async {
    final e = _event;
    if (e == null || _leaving || _game.hud.outcome.value == null) return;
    final next = Career.next(e);
    final p = ref.read(descentProgressProvider);
    if (next == null ||
        !p.seriesUnlocked(Career.series[next.series - 1]) ||
        !p.eventUnlocked(next)) {
      _leave();
      return;
    }
    await _maybeInterstitial();
    if (!mounted || _leaving) return;
    final cfg = RaceFactory.career(next, p);
    setState(() {
      _event = next;
      _config = cfg;
      _reward = null;
      _doubled = false;
    });
    _restart(cfg);
  }

  void _restart(RaceConfig config) {
    if(_game.sim.track.course.id==config.ocean) {
      _game.restart(config);
    } else {
      _game.pauseEngine();
      _game=DescentGame(config:config,onRaceComplete:_onComplete);
    }
  }

  Future<void> _doubleLumen() async {
    final r = _reward;
    if (r == null || _doubled || _searching) return;
    final ok = await HadalAdService.instance.showRewardedAd(
      RewardedPlacement.doubleLumen,
    );
    if (!mounted) return;
    if (!ok) return tellPilot(context, noAdText);
    ref.read(descentProgressProvider.notifier).doubleLumen(r.lumenGain);
    setState(() => _doubled = true);
  }

  void _openChapter(StoryChapter c) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => ChapterReader(chapter: c),
        transitionsBuilder: (_, a, _, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final hud = _game.hud;
    final races = ref.watch(descentProgressProvider.select((p) => p.races));
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || TapGate.busy || _leaving) return;
        if (hud.outcome.value == null) {
          if (TapGate.accept()) _togglePause();
        } else {
          TapGate.run(_home);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          // All live-race layers may be positioned after countdown.
          // Never derive the game viewport from a shrinking overlay.
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: UnderwaterLens(
                game: _game,
                child: GameWidget(game: _game, key: ObjectKey(_game)),
              ),
            ),
            // DEV: frame timing (UI thread + raster thread graphs).
            if (DevMode.instance.perfOverlay)
              Positioned(
                left: 180,
                right: 180,
                top: 64,
                height: 110,
                child: IgnorePointer(child: PerformanceOverlay.allEnabled()),
              ),
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: _up,
              ),
            ),
            _SteerIndicator(touch: _touch, value: _steerValue),
            SafeArea(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if(_config.ocean==OceanId.sunlitShelf)
                    _ShelfHud(_game,_togglePause)
                  else ...[
                  _TopHud(hud: hud, onPause: _togglePause),
                  Positioned(
                    right: 12,
                    bottom: 10,
                    child: _BoostButton(hud: hud, onPress: _game.pressBoost),
                  ),
                  Positioned(
                    right: 132,
                    bottom: 14,
                    child: _WeaponButton(hud: hud, onPress: _game.pressItem),
                  ),
                  Positioned(
                    left: 24,
                    bottom: 132,
                    child: _RollButton(
                      onRoll: _game.pressRoll,
                      onKnife: _game.setKnife,
                    ),
                  ),
                  Positioned(
                    left: 14,
                    bottom: 22,
                    child: _SpecialButton(
                      hud: hud,
                      pilot: _game.mySetup.pilot,
                      special: () {
                        final me = _game.mySetup;
                        return (me.loadout?.ship ??
                                ShipSpec.of(me.pilot.homeShip))
                            .special;
                      }(),
                      onPress: _game.pressSpecial,
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 68,
                    child: _ModeLine(hud: hud),
                  ),
                  ],
                  if (widget.search case final search?)
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SearchStatus(search),
                      ),
                    ),
                  _ToastLayer(key:ObjectKey(hud),hud: hud,compact:_config.ocean==OceanId.sunlitShelf),
                  _CountdownLayer(
                    hud: hud,
                    showHints: races < 4 && _event == null,
                    event: _event,
                    ocean: _config.ocean,
                  ),
                ],
              ),
            ),
            ValueListenableBuilder<RaceOutcome?>(
              valueListenable: hud.outcome,
              builder: (context, outcome, _) {
                if (outcome == null) return const SizedBox.shrink();
                return _ResultsOverlay(
                  outcome: outcome,
                  reward: _reward,
                  config: _config,
                  event: _event,
                  onContinue: () => TapGate.run(_continue),
                  doubled: _doubled,
                  onAgain: () => TapGate.run(_raceAgain),
                  onHome: () => TapGate.run(_home),
                  onDouble: _searching || !HadalAdService.instance.available
                      ? null
                      : () => TapGate.run(_doubleLumen),
                  onChapter: _openChapter,
                );
              },
            ),
            if (_config.ocean == OceanId.sunlitShelf)
              Positioned.fill(child: ValueListenableBuilder<bool>(
                valueListenable: _game.readyForInput,
                builder: (_, ready, _) => ready ? const SizedBox.shrink() :
                  const AbsorbPointer(child: ColoredBox(
                    color: Color(0xff051c2c),
                    child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('SUNLIT VORTEX SHELF', style: TextStyle(
                        color: Color(0xff9ae9ee), fontWeight: FontWeight.w800, letterSpacing: 3)),
                      SizedBox(height: 14),
                      SizedBox(width: 180,child: LinearProgressIndicator(minHeight: 2)),
                    ])),
                  )),
              )),
            if (_paused)
              _PauseOverlay(
                onResume: _togglePause,
                onRestart: () {
                  if (!_paused) return;
                  _togglePause();
                  setState(() {
                    _reward = null;
                    _doubled = false;
                  });
                  if (widget.preview) {
                    _restartShelfPreview();
                  } else {
                    _game.restart(_config);
                  }
                },
                onQuit: _quit,
                title: _event?.title ?? _config.label,
              ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------- HUD parts

/// Place badge · Lantern distance bar · time · pause.
class _TopHud extends StatelessWidget {
  const _TopHud({required this.hud, required this.onPause});
  final DescentHudModel hud;
  final VoidCallback onPause;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValueListenableBuilder<int>(
                valueListenable: hud.place,
                builder: (_, place, _) => Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    PlaceMedal(place, size: 58),
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 4),
                      child: HText(
                        ordinal(place).substring(1).toLowerCase(),
                        size: 20,
                        color: place == 1 ? HUi.gold : HUi.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              _HullBar(hud: hud),
            ],
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: ValueListenableBuilder<int>(
                valueListenable: hud.depthMetres,
                builder: (_, m, _) {
                  const start = 6200;
                  const end = 11000;
                  final k = ((m - start) / (end - start)).clamp(0.0, 1.0);
                  final left = (end - m).clamp(0, 99999);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 26,
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.centerLeft,
                          children: [
                            Container(
                              height: 16,
                              padding: const EdgeInsets.all(2.5),
                              decoration: BoxDecoration(
                                color: const Color(0xCC041A2C),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: HUi.rim, width: 2),
                              ),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor: k.clamp(0.03, 1.0),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(6),
                                      gradient: const LinearGradient(
                                        colors: [HUi.teal, HUi.gold],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned.fill(
                              child: ValueListenableBuilder<List<RailDot>>(
                                valueListenable: hud.rail,
                                builder: (_, dots, _) =>
                                    CustomPaint(painter: _BarDotsPainter(dots)),
                              ),
                            ),
                            const Positioned(
                              right: -12,
                              child: Icon(
                                Icons.wb_sunny_rounded,
                                color: HUi.gold,
                                size: 26,
                                shadows: [
                                  Shadow(
                                    color: Color(0xAAF59E0B),
                                    blurRadius: 10,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 3),
                      HText(
                        left > 0 ? '$left M TO THE LANTERN' : 'THE LANTERN!',
                        size: 14,
                        color: HUi.gold,
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              GestureDetector(
                onTap: () {
                  if (!TapGate.accept()) return;
                  HUi.tap();
                  onPause();
                },
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [HUi.steel, HUi.steelDeep],
                    ),
                    border: Border.all(color: HUi.rim, width: 2.5),
                    boxShadow: const [
                      BoxShadow(color: HUi.steelLip, offset: Offset(0, 4)),
                    ],
                  ),
                  child: const Icon(
                    Icons.pause_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ValueListenableBuilder<double>(
                valueListenable: hud.raceTime,
                builder: (_, t, _) => HText(t.toStringAsFixed(1), size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BoostButton extends StatefulWidget {
  const _BoostButton({required this.hud, required this.onPress});
  final DescentHudModel hud;
  final VoidCallback onPress;

  @override
  State<_BoostButton> createState() => _BoostButtonState();
}

class _BoostButtonState extends State<_BoostButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) {
        setState(() => _down = true);
        widget.onPress();
      },
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: SizedBox(
        width: 112,
        height: 112,
        child: ValueListenableBuilder<double>(
          valueListenable: widget.hud.boostMeter,
          builder: (_, meter, _) => ValueListenableBuilder<bool>(
            valueListenable: widget.hud.boosting,
            builder: (_, boosting, _) {
              final ready = meter >= 1;
              return CustomPaint(
                painter: _BoostRingPainter(meter, boosting),
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 70),
                    width: 80,
                    height: 80,
                    transform: Matrix4.translationValues(0, _down ? 4 : 0, 0),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: ready
                            ? const [Color(0xFFFFF0B8), HUi.gold, HUi.goldDeep]
                            : const [HUi.steel, HUi.steelDeep, HUi.steelDeep],
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.8),
                        width: 2.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: ready ? HUi.goldLip : HUi.steelLip,
                          offset: Offset(0, _down ? 1 : 5),
                        ),
                        if (ready)
                          const BoxShadow(
                            color: Color(0x88FFD25A),
                            blurRadius: 18,
                          ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.keyboard_double_arrow_down_rounded,
                          color: Colors.white,
                          size: 30,
                          shadows: [
                            Shadow(
                              color: ready ? HUi.goldLip : HUi.steelLip,
                              blurRadius: 2,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        HText(
                          'BOOST ${meter.floor()}',
                          size: 14,
                          stroke: ready ? HUi.goldLip : HUi.steelLip,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _BoostRingPainter extends CustomPainter {
  _BoostRingPainter(this.meter, this.boosting);
  final double meter;
  final bool boosting;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 6;
    if (boosting) {
      canvas.drawCircle(
        c,
        r + 2,
        Paint()
          ..color = const Color(0x66FFD25A)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
    }
    const gap = 0.2;
    const seg = (math.pi * 2 - gap * 3) / 3;
    for (var i = 0; i < 3; i++) {
      final start = -math.pi / 2 + i * (seg + gap) + gap / 2;
      final rect = Rect.fromCircle(center: c, radius: r);
      canvas.drawArc(
        rect,
        start,
        seg,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xCC041A2C),
      );
      final fill = (meter - i).clamp(0.0, 1.0);
      if (fill > 0) {
        canvas.drawArc(
          rect,
          start,
          seg * fill,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round
            ..color = fill >= 1 ? HUi.gold : HUi.teal,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BoostRingPainter old) =>
      old.meter != meter || old.boosting != boosting;
}

class _WeaponButton extends StatelessWidget {
  const _WeaponButton({required this.hud, required this.onPress});
  final DescentHudModel hud;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<PowerUp?>(
      valueListenable: hud.item,
      builder: (_, w, _) => Listener(
        onPointerDown: (_) {
          if (w != null) {
            HapticFeedback.mediumImpact();
            onPress();
          }
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(-0.3, -0.4),
                  colors: w != null
                      ? const [Color(0xFF2A8BC4), HUi.ocean, HUi.oceanDeep]
                      : const [Color(0xAA1C3A55), Color(0xAA0B2238)],
                ),
                border: Border.all(
                  color: w != null
                      ? ItemIcon.colorOf(w)
                      : const Color(0x886FE3FF),
                  width: w != null ? 3.5 : 2,
                ),
                boxShadow: w != null
                    ? [
                        BoxShadow(
                          color: ItemIcon.colorOf(w).withValues(alpha: 0.6),
                          blurRadius: 20,
                        ),
                        BoxShadow(
                          color: ItemIcon.colorOf(w).withValues(alpha: 0.5),
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: w == null
                    ? const Icon(
                        Icons.gps_not_fixed_rounded,
                        color: Color(0x886FE3FF),
                        size: 30,
                      )
                    : ItemIcon(w, size: 72, animate: true),
              ),
            ),
            const SizedBox(height: 2),
            HText(
              w == null ? 'GRAB A POD' : ItemIcon.actionLabel(w),
              size: w == null ? 11 : 16,
              color: w == null ? HUi.mist : ItemIcon.colorOf(w),
            ),
          ],
        ),
      ),
    );
  }
}

class _SteerIndicator extends StatelessWidget {
  const _SteerIndicator({required this.touch, required this.value});
  final ValueNotifier<Offset?> touch;
  final ValueNotifier<double> value;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<Offset?>(
        valueListenable: touch,
        builder: (_, t, _) {
          if (t == null) return const SizedBox.shrink();
          return ListenableBuilder(
            listenable: Listenable.merge([
              value,
              _DescentRaceScreenState._climbVis,
            ]),
            builder: (_, _) => CustomPaint(
              size: Size.infinite,
              painter: _SteerPainter(t, value.value),
            ),
          );
        },
      ),
    );
  }
}

class _SteerPainter extends CustomPainter {
  _SteerPainter(this.anchor, this.value);
  final Offset anchor;
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    const r = _DescentRaceScreenState._steerRadius;
    canvas.drawCircle(anchor, r, Paint()..color = const Color(0x33041A2C));
    canvas.drawCircle(
      anchor,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0x776FE3FF),
    );
    canvas.drawCircle(anchor, 6, Paint()..color = const Color(0x556FE3FF));
    final knob = anchor.translate(
      value * r,
      _DescentRaceScreenState._climbVis.value * r,
    );
    canvas.drawCircle(knob, 24, Paint()..color = const Color(0x55000000));
    canvas.drawCircle(knob, 21, Paint()..color = const Color(0xCCFFD25A));
    canvas.drawCircle(
      knob,
      21,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFFFFFFF),
    );
  }

  @override
  bool shouldRepaint(_SteerPainter old) =>
      old.anchor != anchor || old.value != value;
}

class _ToastLayer extends StatefulWidget {
  const _ToastLayer({super.key,required this.hud,this.compact=false});
  final bool compact;
  final DescentHudModel hud;

  @override
  State<_ToastLayer> createState() => _ToastLayerState();
}

class _ToastLayerState extends State<_ToastLayer> {
  HudToast? _current;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    widget.hud.toast.addListener(_onToast);
  }

  @override
  void dispose() {
    widget.hud.toast.removeListener(_onToast);
    _timer?.cancel();
    super.dispose();
  }

  void _onToast() {
    final t = widget.hud.toast.value;
    if (t == null) return;
    final shown = _current;
    if (shown != null && t.yieldsTo(shown) && _timer?.isActive == true) {
      return;
    }
    setState(() => _current = t);
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: t.big ? 1600 : 1000), () {
      if (mounted) setState(() => _current = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = _current;
    final lines = t?.text.split('\n') ?? const <String>[];
    if(widget.compact){
      return Positioned(right:14, bottom:124,child:IgnorePointer(child:SizedBox(width:155,
        child: t==null?null:FittedBox(alignment:Alignment.centerRight,fit:BoxFit.scaleDown,
        child:HText(lines.first,size:12,color:t.color)))));
    }
    return Positioned(
      left: 140,
      right: 140,
      top: 96,
      child: IgnorePointer(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          transitionBuilder: (child, a) => ScaleTransition(
            scale: Tween(
              begin: 0.6,
              end: 1.0,
            ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
            child: FadeTransition(opacity: a, child: child),
          ),
          child: t == null
              ? const SizedBox.shrink()
              : Column(
                  key: ValueKey(t.id),
                  children: [
                    HText(lines.first, size: t.big ? 30 : 22, color: t.color),
                    if (lines.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xCC041A2C),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(lines[1], style: HUi.body(14)),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _CountdownLayer extends StatelessWidget {
  const _CountdownLayer({
    required this.hud,
    required this.showHints,
    this.event,
    this.ocean = OceanId.sunlitShelf,
  });
  final DescentHudModel hud;
  final bool showHints;
  final CareerEvent? event;

  /// The ocean world being raced (title card during the countdown).
  final OceanId ocean;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<RacePhase>(
        valueListenable: hud.phase,
        builder: (_, phase, _) {
          if (phase != RacePhase.countdown) return const SizedBox.shrink();
          if (ocean == OceanId.sunlitShelf) {
            return Align(
              alignment: const Alignment(0, 0.16),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ValueListenableBuilder<int>(
                  valueListenable: hud.countdown,
                  builder: (_, seconds, _) => Text('$seconds',
                    style: const TextStyle(fontSize: 52, height: 1.1,
                      color: Colors.white, fontWeight: FontWeight.w800,
                      shadows: [Shadow(color: Color(0x99021d34), blurRadius: 10)])),
                ),
                if (showHints) const SizedBox(height: 8),
                if (showHints) Container(
                  constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.56),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                  decoration: BoxDecoration(color: const Color(0xbb021b2c),
                    borderRadius: BorderRadius.circular(8)),
                  child: const Text('Drag to steer. Hold ROLL for combos.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, height: 1.35,
                      color: Color(0xffc0f4f1), fontWeight: FontWeight.w600)),
                ),
              ]),
            );
          }
          final laps = OceanCourse.of(ocean).laps;
          return Stack(
            children: [
              // Ocean world title card.
              Align(
                alignment: const Alignment(0, -0.62),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HText(ocean.label, size: 26, color: HUi.gold),
                    const SizedBox(height: 2),
                    Text(
                      laps > 1 ? '$laps LAPS' : 'ONE LAP TO THE LANTERN',
                      style: HUi.body(13, weight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              Align(
                alignment: const Alignment(-0.25, -0.2),
                child: ValueListenableBuilder<int>(
                  valueListenable: hud.countdown,
                  builder: (_, n, _) => AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (c, a) => ScaleTransition(
                      scale: Tween(begin: 2.0, end: 1.0).animate(
                        CurvedAnimation(parent: a, curve: Curves.easeOutBack),
                      ),
                      child: FadeTransition(opacity: a, child: c),
                    ),
                    child: HText(
                      n <= 0 ? 'DIVE!' : '$n',
                      key: ValueKey(n),
                      size: 120,
                      stroke: const Color(0xFF3B1F00),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFFFFF3C4), HUi.gold, HUi.goldDeep],
                      ),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: const Alignment(0.94, 0.25),
                child: SizedBox(
                  width: 360,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (event != null) ...[
                        Padding(
                          padding: EdgeInsets.zero,
                          child: RibbonPanel(
                            title: event!.mode.label,
                            titleSize: 20,
                            tone: event!.isBoss
                                ? ChunkyTone.coral
                                : ChunkyTone.teal,
                            padding: const EdgeInsets.fromLTRB(14, 26, 14, 14),
                            child: Column(
                              children: [
                                Text(
                                  event!.mode.howTo,
                                  textAlign: TextAlign.center,
                                  style: HUi.body(15),
                                ),
                                const SizedBox(height: 8),
                                for (var i = 0; i < 3; i++)
                                  if (event!.goalLabels()[i] != '—')
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        for (var k = 0; k <= i; k++)
                                          const Icon(
                                            Icons.star_rounded,
                                            color: HUi.gold,
                                            size: 18,
                                          ),
                                        const SizedBox(width: 6),
                                        Text(
                                          event!.goalLabels()[i],
                                          style: HUi.body(
                                            14,
                                            weight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      if (showHints) ...[
                        Padding(
                          padding: EdgeInsets.zero,
                          child: RibbonPanel(
                            title: 'HOW TO WIN',
                            titleSize: 20,
                            padding: const EdgeInsets.fromLTRB(14, 26, 14, 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: const [
                                _Hint(
                                  icon: Icons.flag_rounded,
                                  text: 'Be FIRST to reach the Lantern',
                                ),
                                _Hint(
                                  icon: Icons.swipe_rounded,
                                  text:
                                      'Drag anywhere: left/right to steer, up/down to fly',
                                ),
                                _Hint(
                                  icon: Icons.bolt_rounded,
                                  text: 'Tap BOOST right before "DIVE!"',
                                ),
                                _Hint(
                                  icon: Icons.auto_awesome_rounded,
                                  text:
                                      'Fly under rock arches for boost. Hold ROLL to knife-edge slits',
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, color: HUi.gold, size: 22),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: HUi.body(15))),
        ],
      ),
    );
  }
}

class _PauseOverlay extends StatelessWidget {
  const _PauseOverlay({
    required this.onResume,
    required this.onRestart,
    required this.onQuit,
    required this.title,
  });
  final VoidCallback onResume;
  final VoidCallback onRestart;
  final VoidCallback onQuit;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        builder: (_, k, child) => Opacity(
          opacity: k,
          child: Transform.translate(
            offset: Offset(0, 24 * (1 - k)),
            child: child,
          ),
        ),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              radius: 1.0,
              colors: [Color(0xB3020A14), Color(0xF2010408)],
            ),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: HSurface(
                  cut: 24,
                  padding: const EdgeInsets.fromLTRB(26, 22, 26, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const HLabel('RACE PAUSED', size: 12, color: HUi.rim),
                      const SizedBox(height: 4),
                      HText(
                        title,
                        size: 26,
                        align: TextAlign.left,
                        maxLines: 1,
                      ),
                      const SizedBox(height: 18),
                      ChunkyButton(
                        label: 'RESUME',
                        icon: Icons.play_arrow_rounded,
                        height: 60,
                        onTap: onResume,
                      ),
                      const SizedBox(height: 12),
                      ChunkyButton(
                        label: 'RESTART RACE',
                        tone: ChunkyTone.teal,
                        icon: Icons.replay_rounded,
                        height: 52,
                        onTap: onRestart,
                      ),
                      const SizedBox(height: 12),
                      ChunkyButton(
                        label: 'QUIT TO MENU',
                        tone: ChunkyTone.steel,
                        icon: Icons.logout_rounded,
                        height: 52,
                        onTap: onQuit,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ results

class _ResultsOverlay extends StatelessWidget {
  const _ResultsOverlay({
    required this.outcome,
    required this.reward,
    required this.config,
    required this.event,
    required this.onContinue,
    required this.doubled,
    required this.onAgain,
    required this.onHome,
    required this.onDouble,
    required this.onChapter,
  });

  final RaceOutcome outcome;
  final RaceReward? reward;
  final RaceConfig config;
  final CareerEvent? event;
  final VoidCallback onContinue;
  final bool doubled;
  final VoidCallback onAgain;
  final VoidCallback onHome;
  final VoidCallback? onDouble;
  final void Function(StoryChapter) onChapter;

  @override
  Widget build(BuildContext context) {
    final won = outcome.place == 1;
    final r = reward;
    final winnerTime = outcome.standings.first.time;
    final e = event;
    final stars = r?.stars ?? 0;
    final (title, tone) = e != null
        ? (stars >= 3
              ? ('PERFECT', ChunkyTone.gold)
              : stars > 0
              ? (
                  e.mode == RaceMode.race
                      ? 'FINISHED ${ordinal(outcome.place)}'
                      : 'CLEARED',
                  ChunkyTone.teal,
                )
              : ('TRY AGAIN', ChunkyTone.coral))
        : switch (outcome.place) {
            1 => ('VICTORY', ChunkyTone.gold),
            2 => ('2ND PLACE', ChunkyTone.teal),
            3 => ('3RD PLACE', ChunkyTone.steel),
            _ => ('TRY AGAIN', ChunkyTone.coral),
          };
    final soloMode =
        e != null &&
        (e.mode == RaceMode.timeTrial ||
            e.mode == RaceMode.targetRange ||
            e.mode == RaceMode.echoTrail);
    return Positioned.fill(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutBack,
        builder: (_, k, child) => Opacity(
          opacity: k.clamp(0.0, 1.0),
          child: Transform.scale(scale: 0.85 + 0.15 * k, child: child),
        ),
        child: Container(
          color: const Color(0xE002070D),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 11,
                    child: _FitTop(
                      child: RibbonPanel(
                        title: title,
                        tone: tone,
                        titleSize: 26,
                        padding: const EdgeInsets.fromLTRB(16, 32, 16, 14),
                        child: Column(
                          children: [
                            if (e != null) ...[
                              Text(
                                e.title.toUpperCase(),
                                style: HUi.body(
                                  14,
                                  color: HUi.mist,
                                  weight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 6),
                              _StarRow(stars: stars),
                              const SizedBox(height: 6),
                              if (e.mode == RaceMode.echoTrail)
                                HText(
                                  '${outcome.orbs} ORBS',
                                  size: 26,
                                  color: HUi.lumen,
                                ),
                              if (e.mode == RaceMode.targetRange)
                                HText(
                                  'SCORE ${outcome.score}',
                                  size: 26,
                                  color: HUi.gold,
                                ),
                              if (e.mode == RaceMode.timeTrial)
                                HText(
                                  formatRaceTime(outcome.time),
                                  size: 30,
                                  color: HUi.gold,
                                ),
                              const SizedBox(height: 4),
                              for (var i = 0; i < 3; i++)
                                if (e.goalLabels()[i] != '—')
                                  Text(
                                    '${'★' * (i + 1)}  ${e.goalLabels()[i]}',
                                    style: HUi.body(
                                      13,
                                      color: stars > i ? HUi.gold : HUi.mist,
                                      weight: FontWeight.w800,
                                    ),
                                  ),
                            ] else
                              Text(
                                won
                                    ? 'You touched the Lantern first. Something is rising…'
                                    : 'Only the first touch gets a Return.',
                                textAlign: TextAlign.center,
                                style: HUi.body(15, color: HUi.mist),
                              ),
                            const SizedBox(height: 12),
                            if (!soloMode)
                              for (var i = 0; i < outcome.standings.length; i++)
                                _StandingRow(
                                  place: i + 1,
                                  entry: outcome.standings[i],
                                  gap: outcome.standings[i].time - winnerTime,
                                ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                _Stat('GRAZES', '${outcome.grazes}', HUi.lumen),
                                _Stat(
                                  'HITS LANDED',
                                  '${outcome.hitsLanded}',
                                  HUi.gold,
                                ),
                                _Stat(
                                  'HITS TAKEN',
                                  '${outcome.hitsTaken}',
                                  HUi.coral,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 9,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _FitTop(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (r != null) ...[
                                  const SizedBox(height: 6),
                                  RewardStrip(
                                    reward: r,
                                    doubled: doubled,
                                    onDouble: onDouble,
                                  ),
                                  const SizedBox(height: 12),
                                  _RankRow(
                                    reward: r,
                                    config: config,
                                    outcome: outcome,
                                  ),
                                  const SizedBox(height: 14),
                                ],
                                if (r?.unlockedShip != null) ...[
                                  _UnlockCard(
                                    title: 'NEW SHIP!',
                                    name: r!.unlockedShip!.name,
                                    image:
                                        'assets/images/${r.unlockedShip!.sprite}',
                                    tint: r.unlockedShip!.tintArgb,
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                if (r?.unlockedPilot != null) ...[
                                  _UnlockCard(
                                    title: 'NEW PILOT!',
                                    name: r!.unlockedPilot!.name,
                                    image:
                                        'assets/images/${r.unlockedPilot!.sprite}',
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                if (r?.unlockedSeries != null) ...[
                                  _UnlockCard(
                                    title: 'SERIES UNLOCKED!',
                                    name: r!.unlockedSeries!.name,
                                    image: r.unlockedSeries!.cover,
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                if (e == null)
                                  if (r?.newFragment != null)
                                    _FragmentCard(index: r!.newFragment!)
                                  else
                                    const _NextFragmentTeaser(),
                                if (r?.newChapter != null) ...[
                                  const SizedBox(height: 12),
                                  ChunkyButton(
                                    label:
                                        'NEW CHAPTER ${r!.newChapter!.number}',
                                    sublabel: r.newChapter!.title,
                                    tone: ChunkyTone.teal,
                                    icon: Icons.auto_stories_rounded,
                                    height: 50,
                                    onTap: () => onChapter(r.newChapter!),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              flex: 5,
                              child: ChunkyButton(
                                label: 'HOME',
                                tone: ChunkyTone.steel,
                                icon: Icons.home_rounded,
                                height: 52,
                                onTap: onHome,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 7,
                              child: ChunkyButton(
                                label: e != null
                                    ? 'RETRY'
                                    : (config.isDaily ? 'RETRY' : 'RACE AGAIN'),
                                tone: e != null
                                    ? ChunkyTone.teal
                                    : ChunkyTone.gold,
                                icon: Icons.replay_rounded,
                                height: 52,
                                onTap: onAgain,
                              ),
                            ),
                          ],
                        ),
                        if (e != null &&
                            stars > 0 &&
                            Career.next(e) != null) ...[
                          const SizedBox(height: 10),
                          ChunkyButton(
                            label: 'CONTINUE',
                            sublabel: 'Next: ${Career.next(e)!.title}',
                            icon: Icons.skip_next_rounded,
                            height: 54,
                            onTap: onContinue,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lays [child] out at the available width and scales it down (anchored to
/// the top) if it is taller than the space: results never scroll.
class _FitTop extends StatelessWidget {
  const _FitTop({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topCenter,
      child: SizedBox(width: c.maxWidth, child: child),
    ),
  );
}

class _StandingRow extends StatelessWidget {
  const _StandingRow({
    required this.place,
    required this.entry,
    required this.gap,
  });
  final int place;
  final StandingEntry entry;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final me = entry.isHuman;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: HSurface(
        cut: 10,
        accent: me ? HUi.gold : HUi.rim,
        dim: !me,
        selected: me,
        padding: const EdgeInsets.fromLTRB(8, 5, 14, 5),
        child: Row(
          children: [
            PlaceMedal(place, size: 30),
            const SizedBox(width: 8),
            Opacity(
              opacity: entry.eliminated ? 0.35 : 1,
              child: Image.asset(
                'assets/images/${entry.ship.sprite}',
                height: 30,
                width: 48,
                cacheHeight: 120,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.callsign.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: HUi.display(13.5, color: me ? HUi.gold : HUi.white),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    entry.eliminated
                        ? 'ELIMINATED'
                        : '${entry.ship.name}  ·  ${entry.pilot.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: HUi.body(
                      10.5,
                      color: entry.eliminated ? HUi.coral : HUi.mist,
                      weight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              entry.eliminated
                  ? 'OUT'
                  : (place == 1
                        ? formatRaceTime(entry.time)
                        : '+${gap.toStringAsFixed(2)}'),
              style: HUi.display(
                14,
                color: me ? HUi.gold : HUi.white,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: HUi.display(20, color: color)),
          const SizedBox(height: 2),
          Text(
            label,
            style: HUi.body(9, color: HUi.mist).copyWith(letterSpacing: 1.6),
          ),
        ],
      ),
    );
  }
}

/// Green reward strip with the ×2 video button (the "you got" moment).
class RewardStrip extends StatelessWidget {
  const RewardStrip({
    required this.reward,
    required this.doubled,
    required this.onDouble,
  });
  final RaceReward reward;
  final bool doubled;
  final VoidCallback? onDouble;

  @override
  Widget build(BuildContext context) {
    final amount = doubled ? reward.lumenGain * 2 : reward.lumenGain;
    return SizedBox(
      height: 58,
      child: HSurface(
        cut: 12,
        accent: HUi.lumen,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            Image.asset(
              'assets/images/lumen_crystal.png',
              height: 32,
              cacheHeight: 100,
            ),
            const SizedBox(width: 10),
            Text('+$amount', style: HUi.display(26, color: HUi.lumen)),
            const SizedBox(width: 8),
            Text(
              'LUMEN',
              style: HUi.body(10, color: HUi.mist).copyWith(letterSpacing: 2),
            ),
            const Spacer(),
            if (!doubled && onDouble != null)
              GestureDetector(
                onTap: () {
                  if (!TapGate.accept()) return;
                  HUi.tap();
                  onDouble!();
                },
                child: HPill(
                  color: HUi.gold,
                  filled: true,
                  padding: const EdgeInsets.fromLTRB(10, 5, 12, 5),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.smart_display_rounded,
                        color: Color(0xFF231505),
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'WATCH AD  ×2',
                        style: HUi.display(12, color: const Color(0xFF231505)),
                      ),
                    ],
                  ),
                ),
              )
            else if (doubled)
              Text(
                'DOUBLED',
                style: HUi.body(
                  11,
                  color: HUi.lumen,
                ).copyWith(letterSpacing: 2),
              ),
          ],
        ),
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({
    required this.reward,
    required this.config,
    required this.outcome,
  });
  final RaceReward reward;
  final RaceConfig config;
  final RaceOutcome outcome;

  @override
  Widget build(BuildContext context) {
    if (config.isDaily) {
      return HText(
        reward.dailyImproved
            ? 'NEW DAILY BEST · ${formatRaceTime(outcome.time)}'
            : 'DAILY SHIFT · ${formatRaceTime(outcome.time)}',
        size: 18,
        color: reward.dailyImproved ? HUi.gold : HUi.white,
      );
    }
    final rank = DepthRank.of(reward.newRank);
    final next = DepthRank.next(reward.newRank);
    final d = reward.rankDelta;
    return Column(
      children: [
        Row(
          children: [
            const Icon(Icons.emoji_events_rounded, color: HUi.gold, size: 26),
            const SizedBox(width: 6),
            HText(rank.name, size: 18, align: TextAlign.left),
            const Spacer(),
            HText(
              d > 0 ? '+$d' : '$d',
              size: 22,
              color: d > 0 ? HUi.lumen : (d < 0 ? HUi.coral : HUi.mist),
            ),
          ],
        ),
        if (next != null) ...[
          const SizedBox(height: 6),
          Container(
            height: 14,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: HUi.ink,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: const Color(0x886FE3FF)),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor:
                    ((reward.newRank - rank.min) / (next.min - rank.min)).clamp(
                      0.03,
                      1.0,
                    ),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    gradient: const LinearGradient(
                      colors: [HUi.goldDeep, HUi.gold],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${next.min - reward.newRank} more to ${next.name}',
            style: HUi.body(12, color: HUi.mist),
          ),
        ],
      ],
    );
  }
}

class _FragmentCard extends StatelessWidget {
  const _FragmentCard({required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    final f = DescentStory.fragments[index];
    return RibbonPanel(
      title: 'SIGNAL DECODED',
      tone: ChunkyTone.gold,
      titleSize: 20,
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${f.stamp}  ${f.source}',
            style: HUi.body(12, color: HUi.gold, weight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          _Typewriter(f.text),
          const SizedBox(height: 6),
          Text(
            '${index + 1} of ${DescentStory.fragments.length}',
            style: HUi.body(11, color: HUi.mist),
          ),
        ],
      ),
    );
  }
}

class _NextFragmentTeaser extends ConsumerWidget {
  const _NextFragmentTeaser();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(descentProgressProvider.select((p) => p.fragments));
    if (n >= DescentStory.fragments.length) return const SizedBox.shrink();
    final f = DescentStory.fragments[n];
    return HSurface(
      cut: 18,
      accent: Color(0x886FE3FF),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const Icon(Icons.lock_rounded, color: HUi.gold, size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const HText(
                  'WIN TO DECODE THE NEXT SIGNAL',
                  size: 15,
                  color: HUi.gold,
                  align: TextAlign.left,
                ),
                const SizedBox(height: 4),
                Text(
                  '${f.stamp}  ${f.source}',
                  style: HUi.body(13, color: HUi.mist),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Typewriter extends StatelessWidget {
  const _Typewriter(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: text.length),
      duration: Duration(milliseconds: 26 * text.length),
      builder: (_, n, _) => Text(text.substring(0, n), style: HUi.body(17)),
    );
  }
}

class _StarRow extends StatelessWidget {
  const _StarRow({required this.stars});
  final int stars;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 3; i++)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Duration(milliseconds: 500 + i * 250),
            curve: Curves.elasticOut,
            builder: (_, k, child) =>
                Transform.scale(scale: i < stars ? k : 1, child: child),
            child: Padding(
              padding: EdgeInsets.only(bottom: i == 1 ? 14 : 0),
              child: Icon(
                Icons.star_rounded,
                size: i == 1 ? 74 : 60,
                color: i < stars ? HUi.gold : const Color(0xFF1C3A55),
                shadows: [
                  Shadow(
                    color: i < stars ? HUi.goldLip : const Color(0xFF041A2C),
                    offset: const Offset(0, 4),
                  ),
                  if (i < stars)
                    const Shadow(color: Color(0x99FFD25A), blurRadius: 18),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _UnlockCard extends StatelessWidget {
  const _UnlockCard({
    required this.title,
    required this.name,
    required this.image,
    this.tint = 0,
  });
  final String title;
  final String name;
  final String image;
  final int tint;

  @override
  Widget build(BuildContext context) {
    return RibbonPanel(
      title: title,
      tone: ChunkyTone.gold,
      titleSize: 22,
      padding: const EdgeInsets.fromLTRB(16, 30, 16, 16),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            height: 80,
            child: Image.asset(
              image,
              cacheHeight: 240,
              fit: BoxFit.contain,
              color: tint == 0 ? null : Color(tint),
              colorBlendMode: BlendMode.srcATop,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: HText(
              name,
              size: 26,
              color: HUi.gold,
              align: TextAlign.left,
            ),
          ),
        ],
      ),
    );
  }
}

/// Ship SPECIAL button: fills as the special charges, glows when ready.
class _SpecialButton extends StatelessWidget {
  const _SpecialButton({
    required this.hud,
    required this.pilot,
    required this.special,
    required this.onPress,
  });
  final DescentHudModel hud;
  final PilotSpec pilot;
  final ShipSpecial special;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) {
    final color = Color(pilot.colorArgb);
    return ValueListenableBuilder<double>(
      valueListenable: hud.special,
      builder: (_, v, _) {
        final ready = v >= 1;
        return Listener(
          onPointerDown: (_) {
            if (ready) {
              HapticFeedback.heavyImpact();
              onPress();
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 84,
                height: 84,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 84,
                      height: 84,
                      child: CircularProgressIndicator(
                        value: v.clamp(0.0, 1.0),
                        strokeWidth: 7,
                        backgroundColor: const Color(0xCC041A2C),
                        valueColor: AlwaysStoppedAnimation(
                          ready ? HUi.gold : color,
                        ),
                      ),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          center: const Alignment(-0.3, -0.4),
                          colors: ready
                              ? [Color.lerp(color, Colors.white, 0.4)!, color]
                              : const [Color(0xFF1C3A55), Color(0xFF0B2238)],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(
                            alpha: ready ? 0.9 : 0.3,
                          ),
                          width: 2.5,
                        ),
                        boxShadow: ready
                            ? [
                                BoxShadow(
                                  color: color.withValues(alpha: 0.8),
                                  blurRadius: 22,
                                ),
                              ]
                            : null,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Opacity(
                          opacity: ready ? 1 : 0.45,
                          child: Image.asset(
                            'assets/images/${pilot.sprite}',
                            cacheHeight: 160,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              HText(
                ready ? special.name : 'SPECIAL',
                size: ready ? 15 : 12,
                color: ready ? HUi.gold : HUi.mist,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Mode tracker line (orbs / score+time / collapse countdown).
class _ModeLine extends StatelessWidget {
  const _ModeLine({required this.hud});
  final DescentHudModel hud;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<String>(
        valueListenable: hud.modeLine,
        builder: (_, line, _) => line.isEmpty
            ? const SizedBox.shrink()
            : Center(
                child: HSurface(
                  cut: 14,
                  accent: HUi.gold,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  child: HText(
                    line,
                    size: 18,
                    color: line.startsWith('COLLAPSE') ? HUi.coral : HUi.gold,
                  ),
                ),
              ),
      ),
    );
  }
}

/// Racer markers on the Lantern progress bar.
class _BarDotsPainter extends CustomPainter {
  _BarDotsPainter(this.dots);
  final List<RailDot> dots;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    for (final d in dots.where((d) => !d.isHuman)) {
      final x = d.progress * size.width;
      canvas.drawCircle(
        Offset(x, cy),
        7,
        Paint()..color = const Color(0xFF041A2C),
      );
      canvas.drawCircle(Offset(x, cy), 5.5, Paint()..color = d.color);
    }
    for (final d in dots.where((d) => d.isHuman)) {
      final x = d.progress * size.width;
      canvas.drawCircle(Offset(x, cy), 11, Paint()..color = Colors.white);
      canvas.drawCircle(Offset(x, cy), 8.5, Paint()..color = HUi.gold);
    }
  }

  @override
  bool shouldRepaint(_BarDotsPainter old) => old.dots != dots;
}

/// Skill-move button: TAP = barrel roll (dodges shots, small dash),
/// HOLD = knife-edge (wings vertical to thread narrow slits).
class _RollButton extends StatefulWidget {
  const _RollButton({required this.onRoll, required this.onKnife});
  final VoidCallback onRoll;
  final ValueChanged<bool> onKnife;

  @override
  State<_RollButton> createState() => _RollButtonState();
}

class _RollButtonState extends State<_RollButton> {
  Timer? _hold;
  bool _knife = false;

  void _down(PointerDownEvent _) {
    _hold?.cancel();
    _hold = Timer(const Duration(milliseconds: 300), () {
      HapticFeedback.selectionClick();
      setState(() => _knife = true);
      widget.onKnife(true);
    });
  }

  void _up(PointerEvent _) {
    final wasHold = _knife;
    _hold?.cancel();
    _hold = null;
    if (wasHold) {
      setState(() => _knife = false);
      widget.onKnife(false);
    } else {
      HapticFeedback.lightImpact();
      widget.onRoll();
    }
  }

  @override
  void dispose() {
    _hold?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const teal = Color(0xFF7DF9FF);
    return Listener(
      onPointerDown: _down,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                center: const Alignment(-0.3, -0.4),
                colors: _knife
                    ? const [Color(0xFFB8FDFF), Color(0xFF1FA6B8)]
                    : const [Color(0xFF1C3A55), Color(0xFF0B2238)],
              ),
              border: Border.all(
                color: teal.withValues(alpha: _knife ? 1 : 0.6),
                width: 2.5,
              ),
              boxShadow: _knife
                  ? [
                      BoxShadow(
                        color: teal.withValues(alpha: 0.7),
                        blurRadius: 20,
                      ),
                    ]
                  : null,
            ),
            child: Transform.rotate(
              angle: _knife ? 1.5708 : 0,
              child: const Icon(
                Icons.flight_rounded,
                color: Colors.white,
                size: 34,
              ),
            ),
          ),
          const SizedBox(height: 2),
          HText(
            _knife ? 'KNIFE' : 'ROLL',
            size: 12,
            color: _knife ? teal : HUi.mist,
          ),
        ],
      ),
    );
  }
}

/// Hull integrity under the place badge: teal → amber → red, pulsing when
/// critical, "REBOOTING" while a breach plays out.
class _HullBar extends StatelessWidget {
  const _HullBar({required this.hud});
  final DescentHudModel hud;

  static const int _segments = 10;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: hud.breached,
    builder: (_, breached, _) => ValueListenableBuilder<double>(
      valueListenable: hud.hull,
      builder: (_, hull, _) {
        final critical = hull < HullTuning.criticalFraction;
        final color = breached
            ? const Color(0xFFFF5A4E)
            : hull < HullTuning.criticalFraction
            ? const Color(0xFFFF5A4E)
            : hull < 0.5
            ? HUi.gold
            : HUi.teal;
        final lit = (hull * _segments).ceil();
        final bar = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shield_rounded, size: 13, color: color),
            const SizedBox(width: 3),
            if (breached)
              HText('REBOOTING', size: 11, color: color)
            else
              for (var i = 0; i < _segments; i++)
                Container(
                  width: 7,
                  height: 9,
                  margin: const EdgeInsets.only(right: 1.5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(1.5),
                    color: i < lit
                        ? color
                        : Colors.white.withValues(alpha: 0.12),
                  ),
                ),
          ],
        );
        if (!critical && !breached) return bar;
        return _Pulse(child: bar);
      },
    ),
  );
}

class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});
  final Widget child;
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(begin: 0.35, end: 1.0).animate(_c),
    child: widget.child,
  );
}
