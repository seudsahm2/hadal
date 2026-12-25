part of 'descent_race_screen.dart';

class _ShelfHud extends StatefulWidget {
  const _ShelfHud(this.game, this.pause);
  final DescentGame game;
  final VoidCallback pause;
  @override
  State<_ShelfHud> createState() => _ShelfHudState();
}

class _ShelfHudState extends State<_ShelfHud> {
  DescentGame get game => widget.game;
  int? _rollFinger;
  double _startY = 0;
  Duration _downAt = Duration.zero;
  int _axis = 0;
  bool _consumed = false;
  bool get _held => _rollFinger != null;

  void _release(PointerEvent? e, {bool cancel = false}) {
    if (!_held || (e != null && e.pointer != _rollFinger)) return;
    game.setKnife(false);
    if (!cancel &&
        !_consumed &&
        e != null &&
        (e.timeStamp - _downAt).inMilliseconds < 240) {
      game.pressRoll();
    }
    setState(() {
      _rollFinger = null;
      _axis = 0;
      _consumed = false;
    });
  }

  void _pressMove(FlightMove move) {
    if (_consumed) return;
    final racer = game.sim.viewPilot;
    if (racer == null) return;
    setState(() => _consumed = true);
    game.setKnife(false);
    if (racer.rollCooldown > 0 || racer.stunned || racer.steerLock > 0) {
      game.hud.showToast(
        racer.rollCooldown > 0 ? 'MOVE RECHARGING' : 'CONTROLS LOCKED',
        amber,
      );
      return;
    }
    game.requestMove(move);
  }

  static const ice = Color(0xff94f5e5), amber = Color(0xffffbd73);
  Widget label(String s, [double size = 11, Color color = Colors.white]) =>
      Text(
        s,
        maxLines: 1,
        overflow: TextOverflow.fade,
        softWrap: false,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.25,
          color: color,
          shadows: const [Shadow(color: Color(0xcc002133), blurRadius: 5)],
        ),
      );

  /// Seconds to the next pilot. Keeps its place while there is none, so the
  /// other one does not jump.
  Widget gap(IconData icon, double? seconds, String side) => SizedBox(
    width: 42,
    child: seconds == null
        ? const SizedBox(height: 14)
        : Semantics(
            label: '$seconds seconds $side',
            excludeSemantics: true,
            child: Row(
              children: [
                Icon(icon, size: 14, color: ice),
                Flexible(
                  child: label(
                    seconds < 10
                        ? seconds.toStringAsFixed(1)
                        : '${math.min(99, seconds.round())}',
                    10,
                  ),
                ),
              ],
            ),
          ),
  );

  /// How quickly the race host answers. Colour and bars say the same, so the
  /// colour is never needed to read it.
  Widget signal() {
    final bars = game.metrics.signal, ping = game.metrics.ping;
    final color = bars >= 3
        ? Colors.white70
        : bars == 2
        ? amber
        : const Color(0xffff7d73);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          switch (bars) {
            0 => Icons.signal_cellular_connected_no_internet_0_bar_rounded,
            1 => Icons.signal_cellular_alt_1_bar_rounded,
            2 => Icons.signal_cellular_alt_2_bar_rounded,
            _ => Icons.signal_cellular_alt_rounded,
          },
          size: 12,
          color: color,
        ),
        const SizedBox(width: 3),
        label(ping == null || bars == 0 ? '—' : '$ping ms', 9, color),
      ],
    );
  }

  Widget nextPilot() => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: game.watchNext,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: const Color(0xb5041b2a),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: ice.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            label('NEXT PILOT', 11),
            const SizedBox(width: 6),
            const Icon(Icons.skip_next_rounded, size: 20, color: ice),
          ],
        ),
      ),
    ),
  );

  Widget control(
    String title,
    IconData? icon,
    double charge,
    VoidCallback tap, {
    Enum? action,
    Color tint = ice,
    bool large = false,
    bool knife = false,
    FlightMove? combo,
  }) {
    final size = large ? 74.0 : 64.0;
    final move = _held && combo != null
        ? (combo == FlightMove.brake
              ? combo
              : _axis < 0
              ? FlightMove.rise
              : _axis > 0
              ? FlightMove.dive
              : combo)
        : null;
    if (move != null) {
      title = switch (move) {
        FlightMove.port => 'LEFT',
        FlightMove.starboard => 'RIGHT',
        FlightMove.rise => 'VAULT',
        FlightMove.dive => 'DIVE',
        FlightMove.brake => 'BRAKE',
      };
      icon = switch (move) {
        FlightMove.port => Icons.west_rounded,
        FlightMove.starboard => Icons.east_rounded,
        FlightMove.rise => Icons.north_rounded,
        FlightMove.dive => Icons.south_rounded,
        FlightMove.brake => Icons.speed_rounded,
      };
      action = null;
      tint = amber;
      charge =
          1 - (game.sim.viewPilot?.rollCooldown ?? 0) / DescentTuning.rollCooldown;
    }
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (knife) {
          if (_held || game.hud.phase.value != RacePhase.racing) return;
          setState(() {
            _rollFinger = e.pointer;
            _downAt = e.timeStamp;
            _startY = e.position.dy;
          });
          game.setKnife(true);
        } else if (_held && combo != null) {
          // Read the current gesture even when both fingers land in one frame.
          _pressMove(
            combo == FlightMove.brake
                ? combo
                : _axis < 0
                ? FlightMove.rise
                : _axis > 0
                ? FlightMove.dive
                : combo,
          );
        } else {
          tap();
        }
      },
      onPointerMove: knife
          ? (e) {
              if (e.pointer != _rollFinger || _consumed) return;
              final dy = e.position.dy - _startY;
              final axis = dy.abs() > 24 ? dy.sign.toInt() : 0;
              if (_axis != axis) setState(() => _axis = axis);
            }
          : null,
      onPointerUp: knife ? (e) => _release(e) : null,
      onPointerCancel: knife ? (e) => _release(e, cancel: true) : null,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xb5041b2a),
          shape: BoxShape.circle,
          border: Border.all(color: tint.withValues(alpha: 0.45)),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: CircularProgressIndicator(
                  value: charge.clamp(0.0, 1.0),
                  strokeWidth: 2.6,
                  color: tint,
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (action != null)
                  Semantics(
                    label: action is PowerUp
                        ? action.label
                        : (action as ShipSpecial).name,
                    child: action is PowerUp
                        ? ItemIcon(action, size: 34, animate: true)
                        : RawImage(
                            image: CombatMarks.image(action),
                            width: 34,
                            height: 34,
                            filterQuality: FilterQuality.medium,
                          ),
                  )
                else
                  Icon(
                    icon!,
                    size: large ? 26 : 21,
                    color: charge >= 1 ? tint : Colors.white70,
                  ),
                label(title, 8.5),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hud = game.hud;
    final me = game.config.setups.firstWhere(
      (s) => s.isHuman,
      orElse: () => game.config.setups.first,
    );
    final special =
        (me.loadout?.ship ?? ShipSpec.of(me.pilot.homeShip)).special;
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: Listenable.merge([
          game.guardianCue,
          game.watching,
          hud.raceTime,
          hud.place,
          hud.specialActive,
          hud.modeLine,
          hud.item,
          hud.special,
          hud.boostMeter,
          hud.hull,
          hud.phase,
          hud.gaps,
          hud.finished,
        ]),
        builder: (_, child) {
          final active = hud.phase.value == RacePhase.racing;
          final pilot = game.readyForInput.value ? game.sim.viewPilot : null;
          final y = pilot?.y ?? 0.0;
          var warning = active ? game.guardianCue.value : '';
          final track = game.readyForInput.value ? game.sim.track : null;
          if (active && track != null && warning.isEmpty) {
            final s = track.local(y);
            for (final p in track.passages) {
              if (p.y <= s) continue;
              if (p.y - s < 1130) warning = p.cue;
              break;
            }
          }
          final over = game.battle != null && hud.finished.value;
          final watched = over ? game.watching.value : null;
          if (over) {
            warning = watched == null
                ? 'FINISHED'
                : 'WATCHING   ${game.sim.racers[watched.seat].callsign.toUpperCase()}';
          }
          final lap = track?.lapAt(y) ?? 1;
          final laps = track?.laps ?? game.config.laps ?? 1;
          final area = switch (track?.local(y) ?? y) {
            < 2450 => 'SUNLIT SHELF',
            < 5250 => 'THE RIFT',
            < 8300 => 'LIMESTONE VAULT',
            < 15500 => 'TIDAL ACROPOLIS',
            < 20200 => 'SALVAGE STATION',
            < 28800 => 'KARST FOREST',
            < 31900 => 'CALDERA',
            < 37700 => 'LEVIATHAN FALL',
            _ => 'CHARYBDIS',
          };
          final splits = pilot?.lapSplits;
          final last = splits == null || splits.isEmpty ? null : splits.last;
          final splitText = last != null && game.sim.time - last < 2.3
              ? 'LAP ${splits!.length}    ${(last - (splits.length > 1 ? splits[splits.length - 2] : 0)).toStringAsFixed(2)} s'
              : null;
          final change = hud.placed;
          final moved =
              active && change != null && game.sim.time - change.at < 1.2
              ? change
              : null;
          final placeColor = moved == null
              ? Colors.white
              : moved.by > 0
              ? ice
              : amber;
          final split = hud.split;
          final paceText = active && !hud.danger && split != null && game.sim.time - split.at < 2.3
              ? 'YOUR BEST   ${split.delta <= 0 ? '−' : '+'}${split.delta.abs().toStringAsFixed(2)} s'
              : null;
          final item = hud.item.value;
          final compact = MediaQuery.sizeOf(context).width < 690;
          return Stack(
            children: [
              const Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 83,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xb6021422), Color(0x00021422)],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                top: 8,
                child: IgnorePointer(
                  child: Row(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          label('${hud.place.value}', 31, placeColor),
                          if (moved != null)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: -11,
                              child: Icon(
                                moved.by > 0
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: placeColor,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 6),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label(
                            hud.breached.value
                                ? 'REBOOT'
                                : 'HULL   ${(hud.hull.value * 100).round()}%',
                            10,
                          ),
                          const SizedBox(height: 4),
                          SizedBox(
                            width: 80,
                            child: LinearProgressIndicator(
                              value: hud.hull.value,
                              color: hud.hull.value < 0.3 ? amber : ice,
                              backgroundColor: Colors.white24,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              gap(Icons.arrow_drop_up_rounded, hud.gaps.value.ahead, 'ahead'),
                              gap(Icons.arrow_drop_down_rounded, hud.gaps.value.behind, 'behind'),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (hud.phase.value != RacePhase.countdown)
                Positioned(
                  left: 135,
                  right: 135,
                  top: 13,
                  child: IgnorePointer(
                    child: Column(
                      children: [
                        label(
                          warning.isEmpty
                              ? (laps == 1
                                    ? area
                                    : lap == laps
                                    ? 'FINAL LAP   ·   $area'
                                    : 'LAP $lap/$laps   ·   $area')
                              : warning,
                          compact ? 10 : 12,
                          warning.isEmpty ? ice : amber,
                        ),
                        SizedBox(
                          height: 28,
                          width: double.infinity,
                          child: RepaintBoundary(
                            child: ValueListenableBuilder<List<RailDot>>(
                              valueListenable: hud.rail,
                              builder: (_, dots, _) => CustomPaint(
                                painter: _RaceStrip(
                                  dots,
                                  game.config.setups
                                      .map((e) => e.callsign)
                                      .toList(),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_held && !_consumed && !over)
                          label(
                            _axis == 0
                                ? 'SLIDE ROLL UP OR DOWN FOR HEIGHT'
                                : 'TAP EITHER RIGHT BUTTON',
                            9,
                            amber,
                          )
                        else if (splitText != null)
                          label(splitText, 11, amber)
                        else if (paceText != null)
                          label(paceText, 11, split!.delta <= 0 ? ice : amber)
                        else if (active &&
                            !hud.danger &&
                            pilot != null &&
                            pilot.cleanPasses >= 2)
                          label('CLEAN RUN  x${pilot.cleanPasses}', 10, ice)
                        else if (hud.modeLine.value.isNotEmpty)
                          label(hud.modeLine.value),
                      ],
                    ),
                  ),
                ),
              Positioned(
                top: 4,
                right: 8,
                child: Row(
                  children: [
                    IgnorePointer(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          label(
                            '${hud.raceTime.value.toStringAsFixed(1)} s',
                            13,
                          ),
                          if (game.battle != null && active) signal(),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        _release(null, cancel: true);
                        widget.pause();
                      },
                      icon: Icon(
                        game.battle == null ? Icons.pause_rounded : Icons.exit_to_app_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ],
                ),
              ),
              if (watched != null && watched.more)
                Positioned(right: 15, bottom: 14, child: nextPilot()),
              if (!over) Positioned(
                left: 15,
                bottom: 8,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    control(
                      'ROLL',
                      Icons.rotate_right_rounded,
                      1 -
                          (pilot?.rollCooldown ?? 0) /
                              DescentTuning.rollCooldown,
                      game.pressRoll,
                      knife: true,
                    ),
                    const SizedBox(height: 10),
                    control(
                      'SPEC',
                      null,
                      hud.special.value,
                      game.pressSpecial,
                      combo: FlightMove.brake,
                      action: special,
                      tint: hud.specialActive.value ? amber : ice,
                    ),
                    const SizedBox(height: 3),
                    IgnorePointer(
                      child: label(_held ? 'MOVE MODE' : special.name, 8, ice),
                    ),
                  ],
                ),
              ),
              if (!over) Positioned(
                right: 15,
                bottom: 14,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (!_held && item != null) label(item.label, 10, ItemIcon.colorOf(item)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        control(
                          item == null ? 'EMPTY' : ItemIcon.actionLabel(item),
                          Icons.center_focus_strong_rounded,
                          item == null ? 0 : 1,
                          game.pressItem,
                          combo: FlightMove.port,
                          action: item,
                          tint: item == null
                              ? Colors.white54
                              : ItemIcon.colorOf(item),
                        ),
                        const SizedBox(width: 12),
                        control(
                          'BOOST',
                          Icons.keyboard_double_arrow_up_rounded,
                          hud.boostMeter.value,
                          game.pressBoost,
                          combo: FlightMove.starboard,
                          large: true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// Keep the telemetry dot on the measured race coordinate, and fan the
// callsign flags out when racers are drafting or tied on the grid.
class _RaceStrip extends CustomPainter {
  const _RaceStrip(this.dots, this.names);
  final List<RailDot> dots;
  final List<String> names;
  @override
  void paint(Canvas canvas, Size size) {
    if (dots.isEmpty || size.width < 8) return;
    const dark = Color(0xff051c2b);
    final p = Paint()..strokeCap = StrokeCap.round;
    final w = size.width - 6;
    double x(int i) => 3 + dots[i].progress * w;
    final order = List.generate(dots.length, (i) => i)
      ..sort((a, b) {
        final c = x(a).compareTo(x(b));
        return c == 0 ? b.compareTo(a) : c;
      });
    final span = math.min(32.0, size.width / dots.length);
    final mid = List<double>.filled(dots.length, 0);
    var left = span / 2;
    for (final i in order) {
      mid[i] = math.max(left, x(i));
      left = mid[i] + span;
    }
    var right = size.width - span / 2;
    for (final i in order.reversed) {
      mid[i] = math.min(right, mid[i]);
      right = mid[i] - span;
    }
    const start = Offset(3, 23);
    final end = Offset(w + 3, 23);
    canvas.drawLine(
      start,
      end,
      p
        ..strokeWidth = 5
        ..color = dark,
    );
    canvas.drawLine(
      start,
      end,
      p
        ..strokeWidth = 2
        ..color = Colors.white38,
    );
    final player = dots.indexWhere((e) => e.isHuman);
    if (player >= 0) {
      canvas.drawLine(
        start,
        Offset(x(player), 23),
        p..color = _ShelfHudState.ice,
      );
    }
    for (var j = 1; j < 10; j++) {
      final at = Offset(3 + w * j / 10, 23);
      canvas.drawLine(
        at - const Offset(0, 2),
        at + const Offset(0, 2),
        p
          ..strokeWidth = 1
          ..color = Colors.white60,
      );
    }
    for (final i in [
      ...order.where((i) => i != player),
      if (player >= 0) player,
    ]) {
      final human = i == player;
      final tint = human
          ? _ShelfHudState.ice
          : Color.lerp(dots[i].color, Colors.white, .26)!;
      final at = Offset(x(i), 23);
      final center = Offset(mid[i], 9);
      canvas.drawLine(
        center,
        at,
        p
          ..color = tint
          ..strokeWidth = 1.2,
      );
      canvas.drawCircle(at, human ? 5 : 3.6, p..color = dark);
      canvas.drawCircle(at, human ? 3.5 : 2.2, p..color = tint);
      final flag = RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: span * .92, height: 14),
        const Radius.circular(4),
      );
      canvas.drawRRect(flag, p..color = human ? tint : dark);
      final name = i < names.length
          ? names[i].split('·').last.toUpperCase()
          : '';
      final code = human
          ? 'YOU'
          : name.isEmpty
          ? '#${i + 1}'
          : String.fromCharCodes(name.runes.take(3));
      final tp = TextPainter(
        text: TextSpan(
          text: code,
          style: TextStyle(
            color: human ? dark : tint,
            fontWeight: FontWeight.w900,
            fontFamily: 'Roboto',
            fontSize: math.min(9, span * .28),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(_RaceStrip old) => old.dots != dots || old.names != names;
}
