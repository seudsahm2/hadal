import 'dart:async';
import 'dart:math' as math;

import 'package:flame/game.dart' hide Matrix4;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/render/descent_hud_model.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/story/descent_story.dart';
import 'package:hadal/features/descent/ui/descent_ui_kit.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/descent/ui/race_factory.dart';
import 'package:hadal/features/descent/ui/story_screens.dart';
import 'package:hadal/features/monetization/ads/ad_service.dart';
import 'package:hadal/features/profile/presentation/player_profile_controller.dart';
import 'package:material_ui/material_ui.dart';

class DescentRaceScreen extends ConsumerStatefulWidget {
  const DescentRaceScreen({super.key, required this.config, this.event});
  final RaceConfig config;

  /// Career event being played (null = quick race / daily).
  final CareerEvent? event;

  @override
  ConsumerState<DescentRaceScreen> createState() => _DescentRaceScreenState();
}

class _DescentRaceScreenState extends ConsumerState<DescentRaceScreen> {
  late DescentGame _game;
  late RaceConfig _config;
  CareerEvent? _event;
  RaceReward? _reward;
  bool _paused = false;
  bool _doubled = false;

  int? _steerPointer;
  double _anchorX = 0;
  final ValueNotifier<Offset?> _touch = ValueNotifier(null);
  final ValueNotifier<double> _steerValue = ValueNotifier(0);
  static const double _steerRadius = 46;

  @override
  void initState() {
    super.initState();
    _config = widget.config;
    _event = widget.event;
    _game = DescentGame(config: _config, onRaceComplete: _onComplete);
  }

  @override
  void dispose() {
    _touch.dispose();
    _steerValue.dispose();
    super.dispose();
  }

  void _onComplete(RaceOutcome o) {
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
    if (mounted) setState(() => _reward = reward);
  }

  // --------------------------------------------------------------- steering

  void _down(PointerDownEvent e) {
    if (_steerPointer != null) return;
    _steerPointer = e.pointer;
    _anchorX = e.localPosition.dx;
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
    _steerValue.value = v;
    _touch.value = Offset(_anchorX, e.localPosition.dy);
    _game.setSteer(v);
  }

  void _up(PointerEvent e) {
    if (e.pointer != _steerPointer) return;
    _steerPointer = null;
    _touch.value = null;
    _steerValue.value = 0;
    _game.setSteer(0);
  }

  // ---------------------------------------------------------------- actions

  void _togglePause() {
    setState(() => _paused = !_paused);
    if (_paused) {
      _game.pauseEngine();
    } else {
      _game.resumeEngine();
    }
  }

  Future<void> _maybeInterstitial() async {
    final p = ref.read(descentProgressProvider);
    final noAds = ref.read(playerProfileProvider).hasNoAdsLicense;
    final won = (_game.hud.outcome.value?.place ?? 4) == 1;
    // Policy (HADAL v2 §5): never in the first 5 races, never after a win,
    // at most one per 3 races.
    if (noAds || won || p.races < 5 || p.races % 3 != 0) return;
    await HadalAdService.instance.showInterstitialAd();
  }

  Future<void> _raceAgain() async {
    await _maybeInterstitial();
    final p = ref.read(descentProgressProvider);
    if (_config.isDaily && p.dailyAttempts >= DescentProgress.freeDailyAttempts) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final e = _event;
    final next = e != null
        ? RaceFactory.career(e, p)
        : (_config.isDaily ? RaceFactory.daily(p) : RaceFactory.descent(p));
    setState(() {
      _config = next;
      _reward = null;
      _doubled = false;
    });
    _game.restart(next);
  }

  Future<void> _home() async {
    await _maybeInterstitial();
    if (mounted) Navigator.of(context).pop();
  }

  /// Career: jump straight into the next event (no dead ends).
  Future<void> _continue() async {
    final e = _event;
    if (e == null) return;
    final next = Career.next(e);
    final p = ref.read(descentProgressProvider);
    if (next == null || !p.seriesUnlocked(Career.series[next.series - 1]) || !p.eventUnlocked(next)) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    await _maybeInterstitial();
    final cfg = RaceFactory.career(next, p);
    setState(() {
      _event = next;
      _config = cfg;
      _reward = null;
      _doubled = false;
    });
    _game.restart(cfg);
  }

  Future<void> _doubleLumen() async {
    final r = _reward;
    if (r == null || _doubled) return;
    final ok = await HadalAdService.instance.showRewardedAd(RewardedPlacement.doubleLumen);
    if (!ok || !mounted) return;
    ref.read(descentProgressProvider.notifier).doubleLumen(r.lumenGain);
    setState(() => _doubled = true);
  }

  void _openChapter(StoryChapter c) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => ChapterReader(chapter: c),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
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
        if (!didPop && hud.outcome.value == null) _togglePause();
        if (!didPop && hud.outcome.value != null) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            Positioned.fill(child: GameWidget(game: _game)),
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
                children: [
                  _TopHud(hud: hud, onPause: _togglePause),
                  Positioned(right: 4, top: 150, bottom: 260, child: _DepthRail(hud: hud)),
                  Positioned(right: 14, bottom: 22, child: _BoostButton(hud: hud, onPress: _game.pressBoost)),
                  Positioned(right: 24, bottom: 152, child: _WeaponButton(hud: hud, onPress: _game.pressItem)),
                  Positioned(
                    left: 14,
                    bottom: 22,
                    child: _SpecialButton(
                      hud: hud,
                      pilot: _config.setups.firstWhere((x) => x.isHuman).pilot,
                      onPress: _game.pressSpecial,
                    ),
                  ),
                  Positioned(left: 0, right: 0, top: 96, child: _ModeLine(hud: hud)),
                  _ToastLayer(hud: hud),
                  _CountdownLayer(hud: hud, showHints: races < 4 && _event == null, event: _event),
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
                  onContinue: _continue,
                  doubled: _doubled,
                  onAgain: _raceAgain,
                  onHome: _home,
                  onDouble: _doubleLumen,
                  onChapter: _openChapter,
                );
              },
            ),
            if (_paused) _PauseOverlay(onResume: _togglePause, onQuit: () => Navigator.of(context).pop()),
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
          ValueListenableBuilder<int>(
            valueListenable: hud.place,
            builder: (_, place, _) => Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                PlaceMedal(place, size: 58),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 4),
                  child: HText(ordinal(place).substring(1).toLowerCase(), size: 20, color: place == 1 ? HUi.gold : HUi.white),
                ),
              ],
            ),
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
                      Container(
                        height: 18,
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          color: const Color(0xCC041A2C),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: HUi.rim, width: 2),
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: k.clamp(0.03, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(7),
                                gradient: const LinearGradient(colors: [HUi.teal, HUi.gold]),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      HText(left > 0 ? '$left M TO THE LANTERN' : 'THE LANTERN!', size: 14, color: HUi.gold),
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
                    boxShadow: const [BoxShadow(color: HUi.steelLip, offset: Offset(0, 4))],
                  ),
                  child: const Icon(Icons.pause_rounded, color: Colors.white, size: 28),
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

class _DepthRail extends StatelessWidget {
  const _DepthRail({required this.hud});
  final DescentHudModel hud;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 22,
      child: ValueListenableBuilder<List<RailDot>>(
        valueListenable: hud.rail,
        builder: (_, dots, _) => CustomPaint(painter: _RailPainter(dots)),
      ),
    );
  }
}

class _RailPainter extends CustomPainter {
  _RailPainter(this.dots);
  final List<RailDot> dots;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(cx - 4, 0, 8, size.height), const Radius.circular(4)),
      Paint()..color = const Color(0x99041A2C),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(cx - 4, 0, 8, size.height), const Radius.circular(4)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xAA6FE3FF),
    );
    canvas.drawCircle(
      Offset(cx, size.height + 10),
      10,
      Paint()
        ..color = HUi.gold
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(Offset(cx, size.height + 10), 5, Paint()..color = const Color(0xFFFFF4D6));
    for (final d in dots.where((d) => !d.isHuman)) {
      final o = Offset(cx, d.progress * size.height);
      canvas.drawCircle(o, 6, Paint()..color = const Color(0xFF041A2C));
      canvas.drawCircle(o, 4.5, Paint()..color = d.color);
    }
    for (final d in dots.where((d) => d.isHuman)) {
      final o = Offset(cx, d.progress * size.height);
      canvas.drawCircle(o, 9.5, Paint()..color = Colors.white);
      canvas.drawCircle(o, 7, Paint()..color = HUi.gold);
    }
  }

  @override
  bool shouldRepaint(_RailPainter old) => old.dots != dots;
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
                      border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 2.5),
                      boxShadow: [
                        BoxShadow(color: ready ? HUi.goldLip : HUi.steelLip, offset: Offset(0, _down ? 1 : 5)),
                        if (ready) const BoxShadow(color: Color(0x88FFD25A), blurRadius: 18),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.keyboard_double_arrow_down_rounded, color: Colors.white, size: 30, shadows: [Shadow(color: ready ? HUi.goldLip : HUi.steelLip, blurRadius: 2, offset: const Offset(0, 2))]),
                        HText('BOOST ${meter.floor()}', size: 14, stroke: ready ? HUi.goldLip : HUi.steelLip),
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
  bool shouldRepaint(_BoostRingPainter old) => old.meter != meter || old.boosting != boosting;
}

class _WeaponButton extends StatelessWidget {
  const _WeaponButton({required this.hud, required this.onPress});
  final DescentHudModel hud;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<WeaponType?>(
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
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(-0.3, -0.4),
                  colors: w != null
                      ? const [Color(0xFF2A8BC4), HUi.ocean, HUi.oceanDeep]
                      : const [Color(0xAA1C3A55), Color(0xAA0B2238)],
                ),
                border: Border.all(color: w != null ? HUi.gold : const Color(0x886FE3FF), width: w != null ? 3.5 : 2),
                boxShadow: w != null
                    ? const [BoxShadow(color: Color(0x99FFD25A), blurRadius: 20), BoxShadow(color: HUi.goldLip, offset: Offset(0, 4))]
                    : null,
              ),
              child: Center(
                child: w == null
                    ? const Icon(Icons.gps_not_fixed_rounded, color: Color(0x886FE3FF), size: 30)
                    : Padding(padding: const EdgeInsets.all(10), child: ItemIcon(w, size: 58)),
              ),
            ),
            const SizedBox(height: 2),
            HText(w == null ? 'GET A WEAPON' : 'FIRE!', size: w == null ? 11 : 16, color: w == null ? HUi.mist : HUi.gold),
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
          return ValueListenableBuilder<double>(
            valueListenable: value,
            builder: (_, v, _) => CustomPaint(size: Size.infinite, painter: _SteerPainter(t, v)),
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
    final track = RRect.fromRectAndRadius(Rect.fromCenter(center: anchor, width: 112, height: 16), const Radius.circular(8));
    canvas.drawRRect(track, Paint()..color = const Color(0x55041A2C));
    canvas.drawRRect(
      track,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0x886FE3FF),
    );
    final knob = anchor.translate(value * 46, 0);
    canvas.drawCircle(knob, 17, Paint()..color = const Color(0x66000000));
    canvas.drawCircle(knob, 15, Paint()..color = const Color(0xCCFFD25A));
    canvas.drawCircle(
      knob,
      15,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_SteerPainter old) => old.anchor != anchor || old.value != value;
}

class _ToastLayer extends StatefulWidget {
  const _ToastLayer({required this.hud});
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
    if (_current != null && _current!.big && !t.big && _timer?.isActive == true) return;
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
    return Positioned(
      left: 16,
      right: 40,
      top: 104,
      child: IgnorePointer(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          transitionBuilder: (child, a) => ScaleTransition(
            scale: Tween(begin: 0.6, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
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
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xCC041A2C),
                            borderRadius: BorderRadius.circular(12),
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
  const _CountdownLayer({required this.hud, required this.showHints, this.event});
  final DescentHudModel hud;
  final bool showHints;
  final CareerEvent? event;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<RacePhase>(
        valueListenable: hud.phase,
        builder: (_, phase, _) {
          if (phase != RacePhase.countdown) return const SizedBox.shrink();
          return Align(
            alignment: const Alignment(0, -0.35),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ValueListenableBuilder<int>(
                  valueListenable: hud.countdown,
                  builder: (_, n, _) => AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (c, a) => ScaleTransition(
                      scale: Tween(begin: 2.0, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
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
                if (event != null) ...[
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 26),
                    child: RibbonPanel(
                      title: event!.mode.label,
                      titleSize: 20,
                      tone: event!.isBoss ? ChunkyTone.coral : ChunkyTone.teal,
                      padding: const EdgeInsets.fromLTRB(14, 26, 14, 14),
                      child: Column(
                        children: [
                          Text(event!.mode.howTo, textAlign: TextAlign.center, style: HUi.body(15)),
                          const SizedBox(height: 8),
                          for (var i = 0; i < 3; i++)
                            if (event!.goalLabels()[i] != '—')
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (var k = 0; k <= i; k++) const Icon(Icons.star_rounded, color: HUi.gold, size: 18),
                                  const SizedBox(width: 6),
                                  Text(event!.goalLabels()[i], style: HUi.body(14, weight: FontWeight.w800)),
                                ],
                              ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (showHints) ...[
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: RibbonPanel(
                      title: 'HOW TO WIN',
                      titleSize: 20,
                      padding: const EdgeInsets.fromLTRB(14, 26, 14, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          _Hint(icon: Icons.flag_rounded, text: 'Be FIRST to touch the Lantern at the bottom'),
                          _Hint(icon: Icons.swipe_rounded, text: 'Touch & drag anywhere to steer'),
                          _Hint(icon: Icons.bolt_rounded, text: 'Tap BOOST right before "DIVE!"'),
                          _Hint(icon: Icons.auto_awesome_rounded, text: 'Ride behind rivals & skim crystals for boost'),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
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
  const _PauseOverlay({required this.onResume, required this.onQuit});
  final VoidCallback onResume;
  final VoidCallback onQuit;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0xCC02060A),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: RibbonPanel(
              title: 'PAUSED',
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 6),
                  ChunkyButton(label: 'RESUME', icon: Icons.play_arrow_rounded, onTap: onResume),
                  const SizedBox(height: 12),
                  ChunkyButton(label: 'QUIT RACE', tone: ChunkyTone.coral, icon: Icons.logout_rounded, height: 56, onTap: onQuit),
                ],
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
  final VoidCallback onDouble;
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
            ? ('PERFECT!', ChunkyTone.gold)
            : stars > 0
            ? ('${e.mode == RaceMode.race ? ordinal(outcome.place) : 'NICE'}!', ChunkyTone.teal)
            : ('TRY AGAIN', ChunkyTone.coral))
        : switch (outcome.place) {
            1 => ('VICTORY!', ChunkyTone.gold),
            2 => ('2ND PLACE', ChunkyTone.teal),
            3 => ('3RD PLACE', ChunkyTone.steel),
            _ => ('TRY AGAIN', ChunkyTone.coral),
          };
    final soloMode = e != null &&
        (e.mode == RaceMode.timeTrial || e.mode == RaceMode.targetRange || e.mode == RaceMode.echoTrail);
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
          color: const Color(0xD902070D),
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              children: [
                RibbonPanel(
                  title: title,
                  tone: tone,
                  titleSize: 34,
                  padding: const EdgeInsets.fromLTRB(14, 40, 14, 16),
                  child: Column(
                    children: [
                      if (e != null) ...[
                        Text(e.title.toUpperCase(), style: HUi.body(14, color: HUi.mist, weight: FontWeight.w900)),
                        const SizedBox(height: 6),
                        _StarRow(stars: stars),
                        const SizedBox(height: 6),
                        if (e.mode == RaceMode.echoTrail) HText('${outcome.orbs} ORBS', size: 26, color: HUi.lumen),
                        if (e.mode == RaceMode.targetRange) HText('SCORE ${outcome.score}', size: 26, color: HUi.gold),
                        if (e.mode == RaceMode.timeTrial) HText(formatRaceTime(outcome.time), size: 30, color: HUi.gold),
                        const SizedBox(height: 4),
                        for (var i = 0; i < 3; i++)
                          if (e.goalLabels()[i] != '—')
                            Text(
                              '${'★' * (i + 1)}  ${e.goalLabels()[i]}',
                              style: HUi.body(13, color: stars > i ? HUi.gold : HUi.mist, weight: FontWeight.w800),
                            ),
                      ] else
                        Text(
                          won ? 'You touched the Lantern first. Something is rising…' : 'Only the first touch gets a Return.',
                          textAlign: TextAlign.center,
                          style: HUi.body(15, color: HUi.mist),
                        ),
                      const SizedBox(height: 12),
                      if (!soloMode)
                        for (var i = 0; i < outcome.standings.length; i++)
                          _StandingRow(place: i + 1, entry: outcome.standings[i], gap: outcome.standings[i].time - winnerTime),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _Stat('GRAZES', '${outcome.grazes}', HUi.lumen),
                          _Stat('HITS LANDED', '${outcome.hitsLanded}', HUi.gold),
                          _Stat('HITS TAKEN', '${outcome.hitsTaken}', HUi.coral),
                        ],
                      ),
                      if (r != null) ...[
                        const SizedBox(height: 14),
                        _RewardStrip(reward: r, doubled: doubled, onDouble: onDouble),
                        const SizedBox(height: 12),
                        _RankRow(reward: r, config: config, outcome: outcome),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (r?.unlockedShip != null) ...[
                  _UnlockCard(
                    title: 'NEW SHIP!',
                    name: r!.unlockedShip!.name,
                    image: 'assets/images/${r.unlockedShip!.sprite}',
                    tint: r.unlockedShip!.tintArgb,
                  ),
                  const SizedBox(height: 12),
                ],
                if (r?.unlockedPilot != null) ...[
                  _UnlockCard(title: 'NEW PILOT!', name: r!.unlockedPilot!.name, image: 'assets/images/${r.unlockedPilot!.sprite}'),
                  const SizedBox(height: 12),
                ],
                if (r?.unlockedSeries != null) ...[
                  _UnlockCard(title: 'SERIES UNLOCKED!', name: r!.unlockedSeries!.name, image: r.unlockedSeries!.cover),
                  const SizedBox(height: 12),
                ],
                if (e == null)
                  if (r?.newFragment != null) _FragmentCard(index: r!.newFragment!) else const _NextFragmentTeaser(),
                if (r?.newChapter != null) ...[
                  const SizedBox(height: 12),
                  ChunkyButton(
                    label: 'NEW CHAPTER ${r!.newChapter!.number}',
                    sublabel: r.newChapter!.title,
                    tone: ChunkyTone.teal,
                    icon: Icons.auto_stories_rounded,
                    onTap: () => onChapter(r.newChapter!),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: ChunkyButton(label: 'HOME', tone: ChunkyTone.steel, icon: Icons.home_rounded, height: 66, onTap: onHome),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 7,
                      child: ChunkyButton(
                        label: e != null ? 'RETRY' : (config.isDaily ? 'RETRY' : 'RACE AGAIN'),
                        tone: e != null ? ChunkyTone.teal : ChunkyTone.gold,
                        icon: Icons.replay_rounded,
                        height: 66,
                        onTap: onAgain,
                      ),
                    ),
                  ],
                ),
                if (e != null && stars > 0 && Career.next(e) != null) ...[
                  const SizedBox(height: 12),
                  ChunkyButton(
                    label: 'CONTINUE',
                    sublabel: 'Next: ${Career.next(e)!.title}',
                    icon: Icons.skip_next_rounded,
                    height: 72,
                    onTap: onContinue,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StandingRow extends StatelessWidget {
  const _StandingRow({required this.place, required this.entry, required this.gap});
  final int place;
  final StandingEntry entry;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final me = entry.isHuman;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: me ? const Color(0x55FFD25A) : const Color(0x66041A2C),
        border: Border.all(color: me ? HUi.gold : const Color(0x336FE3FF), width: me ? 2.5 : 1),
      ),
      child: Row(
        children: [
          PlaceMedal(place, size: 38),
          const SizedBox(width: 8),
          Opacity(
            opacity: entry.eliminated ? 0.35 : 1,
            child: Image.asset('assets/images/${entry.ship.sprite}', height: 40, cacheHeight: 120),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HText(entry.callsign, size: 17, color: me ? HUi.gold : HUi.white, align: TextAlign.left),
                Text(entry.eliminated ? 'ELIMINATED' : '${entry.ship.name} · ${entry.pilot.name}', style: HUi.body(12, color: entry.eliminated ? HUi.coral : HUi.mist)),
              ],
            ),
          ),
          HText(entry.eliminated ? 'OUT' : (place == 1 ? formatRaceTime(entry.time) : '+${gap.toStringAsFixed(2)}'), size: 17, color: me ? HUi.gold : HUi.white),
        ],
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
          HText(value, size: 28, color: color),
          Text(label, style: HUi.body(11, color: HUi.mist, weight: FontWeight.w800)),
        ],
      ),
    );
  }
}

/// Green reward strip with the ×2 video button (the "you got" moment).
class _RewardStrip extends StatelessWidget {
  const _RewardStrip({required this.reward, required this.doubled, required this.onDouble});
  final RaceReward reward;
  final bool doubled;
  final VoidCallback onDouble;

  @override
  Widget build(BuildContext context) {
    final amount = doubled ? reward.lumenGain * 2 : reward.lumenGain;
    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF5BE38E), Color(0xFF1FA85A)],
        ),
        border: Border.all(color: const Color(0xFFB9FFD0), width: 2.5),
        boxShadow: const [BoxShadow(color: Color(0xFF0E5E31), offset: Offset(0, 5))],
      ),
      child: Row(
        children: [
          Image.asset('assets/images/lumen_crystal.png', height: 46, cacheHeight: 140),
          const SizedBox(width: 8),
          HText('+$amount', size: 34, stroke: const Color(0xFF0B4424)),
          const SizedBox(width: 6),
          HText('LUMEN', size: 16, stroke: const Color(0xFF0B4424)),
          const Spacer(),
          if (!doubled)
            GestureDetector(
              onTap: () {
                HUi.tap();
                onDouble();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [HUi.gold, HUi.goldDeep]),
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: const [BoxShadow(color: HUi.goldLip, offset: Offset(0, 4))],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.smart_display_rounded, color: Colors.white, size: 26),
                    SizedBox(width: 4),
                    HText('×2', size: 22, stroke: HUi.goldLip),
                  ],
                ),
              ),
            )
          else
            const HText('DOUBLED!', size: 18, stroke: Color(0xFF0B4424)),
        ],
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({required this.reward, required this.config, required this.outcome});
  final RaceReward reward;
  final RaceConfig config;
  final RaceOutcome outcome;

  @override
  Widget build(BuildContext context) {
    if (config.isDaily) {
      return HText(
        reward.dailyImproved ? 'NEW DAILY BEST · ${formatRaceTime(outcome.time)}' : 'DAILY SHIFT · ${formatRaceTime(outcome.time)}',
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
            HText(d > 0 ? '+$d' : '$d', size: 22, color: d > 0 ? HUi.lumen : (d < 0 ? HUi.coral : HUi.mist)),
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
                widthFactor: ((reward.newRank - rank.min) / (next.min - rank.min)).clamp(0.03, 1.0),
                child: Container(
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), gradient: const LinearGradient(colors: [HUi.goldDeep, HUi.gold])),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text('${next.min - reward.newRank} more to ${next.name}', style: HUi.body(12, color: HUi.mist)),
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
          Text('${f.stamp}  ${f.source}', style: HUi.body(12, color: HUi.gold, weight: FontWeight.w900)),
          const SizedBox(height: 6),
          _Typewriter(f.text),
          const SizedBox(height: 6),
          Text('${index + 1} of ${DescentStory.fragments.length}', style: HUi.body(11, color: HUi.mist)),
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
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: const Color(0xCC062A45),
        border: Border.all(color: const Color(0x886FE3FF), width: 2),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_rounded, color: HUi.gold, size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const HText('WIN TO DECODE THE NEXT SIGNAL', size: 15, color: HUi.gold, align: TextAlign.left),
                const SizedBox(height: 4),
                Text('${f.stamp}  ${f.source}', style: HUi.body(13, color: HUi.mist)),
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
            builder: (_, k, child) => Transform.scale(scale: i < stars ? k : 1, child: child),
            child: Padding(
              padding: EdgeInsets.only(bottom: i == 1 ? 14 : 0),
              child: Icon(
                Icons.star_rounded,
                size: i == 1 ? 74 : 60,
                color: i < stars ? HUi.gold : const Color(0xFF1C3A55),
                shadows: [
                  Shadow(color: i < stars ? HUi.goldLip : const Color(0xFF041A2C), offset: const Offset(0, 4)),
                  if (i < stars) const Shadow(color: Color(0x99FFD25A), blurRadius: 18),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _UnlockCard extends StatelessWidget {
  const _UnlockCard({required this.title, required this.name, required this.image, this.tint = 0});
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
          Expanded(child: HText(name, size: 26, color: HUi.gold, align: TextAlign.left)),
        ],
      ),
    );
  }
}

/// Pilot SPECIAL button: fills as the special charges, glows when ready.
class _SpecialButton extends StatelessWidget {
  const _SpecialButton({required this.hud, required this.pilot, required this.onPress});
  final DescentHudModel hud;
  final PilotSpec pilot;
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
                        valueColor: AlwaysStoppedAnimation(ready ? HUi.gold : color),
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
                          colors: ready ? [Color.lerp(color, Colors.white, 0.4)!, color] : const [Color(0xFF1C3A55), Color(0xFF0B2238)],
                        ),
                        border: Border.all(color: Colors.white.withValues(alpha: ready ? 0.9 : 0.3), width: 2.5),
                        boxShadow: ready ? [BoxShadow(color: color.withValues(alpha: 0.8), blurRadius: 22)] : null,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Opacity(
                          opacity: ready ? 1 : 0.45,
                          child: Image.asset('assets/images/${pilot.sprite}', cacheHeight: 160),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              HText(ready ? pilot.special.name : 'SPECIAL', size: ready ? 15 : 12, color: ready ? HUi.gold : HUi.mist),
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
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xCC041A2C),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: HUi.gold, width: 2),
                  ),
                  child: HText(line, size: 18, color: line.startsWith('COLLAPSE') ? HUi.coral : HUi.gold),
                ),
              ),
      ),
    );
  }
}
