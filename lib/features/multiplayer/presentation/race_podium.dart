import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/hadal_ui.dart';
import 'package:hadal/features/descent/ui/ship_model_view.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/race_rewards.dart';
import 'package:material_ui/material_ui.dart';

/// The first three on the sea floor, then [results]. A tap goes on at once.
/// Without a second finisher there is nothing to celebrate against, and the
/// results come first.
class RaceEnding extends ConsumerStatefulWidget {
  const RaceEnding({super.key, required this.session, required this.results});
  final BattleSession session;
  final Widget results;

  static const shown = Duration(milliseconds: 5500);

  @override
  ConsumerState<RaceEnding> createState() => _RaceEndingState();
}

class _RaceEndingState extends ConsumerState<RaceEnding> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final finishers = widget.session.times.whereType<double>().length;
    if (finishers > 1) _timer = Timer(RaceEnding.shown, _goOn);
  }

  void _goOn() {
    _timer?.cancel();
    if (mounted) setState(() => _timer = null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.session.raceId;
    // Ask for the saved race already now, so that it is there after the podium.
    if (id.isNotEmpty) ref.watch(raceRewardsProvider(id));
    if (_timer == null) return widget.results;
    return Semantics(
      button: true,
      label: 'Show the results',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _goOn,
        child: RacePodium(widget.session),
      ),
    );
  }
}

class RacePodium extends StatefulWidget {
  const RacePodium(this.session, {super.key});
  final BattleSession session;

  @override
  State<RacePodium> createState() => _RacePodiumState();
}

class _RacePodiumState extends State<RacePodium>
    with SingleTickerProviderStateMixin {
  late final _rise = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..forward();

  @override
  void dispose() {
    _rise.dispose();
    super.dispose();
  }

  /// Third place comes up first, the winner last.
  Widget _step(int seat, int order, int steps) {
    final s = widget.session, place = s.placeOf(seat)!;
    final start = (steps - 1 - order) * .22;
    final curve = CurvedAnimation(
      parent: _rise,
      curve: Interval(
        start,
        math.min(1, start + .56),
        curve: Curves.easeOutCubic,
      ),
    );
    final me = seat == s.seat;
    final height = switch (place) {
      1 => 118.0,
      2 => 88.0,
      _ => 66.0,
    };
    final ship = s.roster[seat].loadout?.ship ?? ShipSpec.all.first;
    final gap = s.resultGap(seat);
    return Expanded(
      flex: place == 1 ? 12 : 10,
      child: AnimatedBuilder(
        animation: curve,
        builder: (_, child) => Opacity(
          opacity: curve.value,
          child: Transform.translate(
            offset: Offset(0, 60 * (1 - curve.value)),
            child: child,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: place == 1 ? 170 : 130),
                child: ShipModelView(
                  ship: ship,
                  accent: place == 1 ? HUi.gold : HUi.rim,
                  // One turning hull is enough work for a warm phone.
                  spin: order == 0,
                  fallback: Image.asset(
                    'assets/images/${ship.sprite}',
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            SizedBox(
              height: height,
              width: double.infinity,
              child: CustomPaint(
                painter: _Plinth(place),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      children: [
                        Row(
                          children: [
                            PlaceMedal(place, size: 22),
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 150),
                              child: Text(
                                s.nameAt(seat),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: HUi.body(
                                  16,
                                  color: me ? HUi.teal : HUi.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          gap ?? s.resultTime(seat),
                          style: HUi.body(
                            14,
                            color: place == 1 ? HUi.gold : HUi.mist,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final top = [
      for (final i in s.order)
        if (s.placeOf(i) != null) i,
    ].take(3).toList();
    final margin = s.photoFinish;
    return FittedBox(
      child: SizedBox(
        width: 780,
        height: 350,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.15,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(40, 12, 40, 0),
            child: Column(
              children: [
                HText(
                  s.resultTitle,
                  size: 30,
                  color: s.placeOf(s.seat) == 1 ? HUi.gold : HUi.white,
                ),
                SizedBox(
                  height: 20,
                  child: margin == null
                      ? null
                      : HLabel('Photo finish  ·  $margin s', size: 12),
                ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // The winner in the middle, second on the left.
                      if (top.length > 1) _step(top[1], 1, top.length),
                      _step(top[0], 0, top.length),
                      if (top.length > 2)
                        _step(top[2], 2, top.length)
                      else
                        const Spacer(flex: 10),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 7),
                  child: HLabel('Tap to continue', size: 10),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A block of dark basalt with a lit upper edge.
class _Plinth extends CustomPainter {
  const _Plinth(this.place);
  final int place;

  @override
  void paint(Canvas canvas, Size size) {
    const cut = 12.0;
    final front = Path()
      ..moveTo(4, cut)
      ..lineTo(size.width - 4, cut)
      ..lineTo(size.width - 4, size.height)
      ..lineTo(4, size.height)
      ..close();
    final top = Path()
      ..moveTo(4, cut)
      ..lineTo(4 + cut * 1.6, 0)
      ..lineTo(size.width - 4 - cut * 1.6, 0)
      ..lineTo(size.width - 4, cut)
      ..close();
    final edge = place == 1 ? HUi.gold : HUi.rim;
    canvas
      ..drawPath(
        front,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xff143449), Color(0x00061c2b)],
          ).createShader(Offset.zero & size),
      )
      ..drawPath(
        top,
        Paint()..color = Color.lerp(const Color(0xff1c465d), edge, .22)!,
      )
      ..drawLine(
        const Offset(4, cut),
        Offset(size.width - 4, cut),
        Paint()
          ..strokeWidth = 1.5
          ..color = edge.withValues(alpha: .8),
      );
  }

  @override
  bool shouldRepaint(_Plinth old) => old.place != place;
}
