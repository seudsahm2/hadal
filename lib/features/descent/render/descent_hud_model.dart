import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

import 'race_pace.dart';

/// Local perspective only. Seat identity never changes ship stats or collisions.
Color pilotTint(RaceSim sim, Racer r) {
  if (sim.viewerSeat == null) return Color(r.pilot.colorArgb);
  if (r.index == sim.viewerSeat) return const Color(0xff94f5e5);
  const rivals = [0xffffad63,0xffb99aff,0xffff7786,0xff78bcff,0xffebd76a];
  return Color(rivals[r.index < sim.viewerSeat! ? r.index : r.index-1]);
}

/// How much a race message matters. A message never replaces one that matters
/// more while that one is still shown.
enum ToastRank { info, normal, danger }

class HudToast {
  const HudToast(
    this.id,
    this.text,
    this.color, {
    this.big = false,
    this.rank = ToastRank.normal,
  });
  final int id;
  final String text;
  final Color color;
  final bool big;
  final ToastRank rank;

  bool yieldsTo(HudToast shown) => rank == shown.rank
      ? shown.big && !big
      : rank.index < shown.rank.index;
}

class RailDot {
  const RailDot(this.progress, this.color, this.isHuman);
  final double progress;
  final Color color;
  final bool isHuman;

  @override
  bool operator ==(Object other) =>
      other is RailDot &&
      (other.progress - progress).abs() < 0.002 &&
      other.color == color &&
      other.isHuman == isHuman;

  @override
  int get hashCode => Object.hash((progress * 500).round(), color, isHuman);
}

class StandingEntry {
  const StandingEntry({
    required this.callsign,
    required this.pilot,
    required this.time,
    required this.isHuman,
    required this.ship,
    this.eliminated = false,
  });
  final String callsign;
  final PilotSpec pilot;
  final ShipSpec ship;
  final bool eliminated;
  final double time;
  final bool isHuman;
}

class RaceOutcome {
  const RaceOutcome({
    required this.place,
    required this.time,
    required this.standings,
    required this.grazes,
    required this.lumen,
    required this.hitsLanded,
    required this.hitsTaken,
    required this.seed,
    this.mode = RaceMode.race,
    this.orbs = 0,
    this.score = 0,
    this.eliminated = false,
    this.specials = 0,
    this.creatureGrazes = 0,
    this.metres = 0,
  });

  final int place;
  final double time;
  final List<StandingEntry> standings;
  final int grazes;
  final int lumen;
  final int hitsLanded;
  final int hitsTaken;
  final int seed;
  final RaceMode mode;
  final int orbs;
  final int score;
  final bool eliminated;
  final int specials;
  final int creatureGrazes;
  final int metres;
}

/// Throttled bridge from the 60 Hz sim to Flutter widgets. Each notifier only
/// fires when its value actually changes, so each HUD element rebuilds alone.
class DescentHudModel {
  final ValueNotifier<int> place = ValueNotifier(1);
  final ValueNotifier<double> boostMeter = ValueNotifier(0);
  final ValueNotifier<bool> boosting = ValueNotifier(false);
  final ValueNotifier<PowerUp?> item = ValueNotifier(null);
  final ValueNotifier<int> countdown = ValueNotifier(3);
  final ValueNotifier<double> raceTime = ValueNotifier(0);
  final ValueNotifier<int> depthMetres = ValueNotifier(6200);
  final ValueNotifier<String> zone = ValueNotifier('TWILIGHT');
  final ValueNotifier<List<RailDot>> rail = ValueNotifier(const []);
  final ValueNotifier<HudToast?> toast = ValueNotifier(null);
  final ValueNotifier<RacePhase> phase = ValueNotifier(RacePhase.countdown);
  final ValueNotifier<RaceOutcome?> outcome = ValueNotifier(null);
  final ValueNotifier<double> special = ValueNotifier(0);

  /// Player hull 0..1 (2 % steps) and whether it is mid-reboot.
  final ValueNotifier<double> hull = ValueNotifier(1);
  final ValueNotifier<bool> breached = ValueNotifier(false);
  final ValueNotifier<bool> specialActive = ValueNotifier(false);

  /// The own race is over. The clock stands still from here, so it cannot
  /// tell the display to change.
  final ValueNotifier<bool> finished = ValueNotifier(false);
  final ValueNotifier<String> modeLine = ValueNotifier('');

  /// Seconds to the pilots just ahead and just behind. Null when there is none.
  final ValueNotifier<({double? ahead, double? behind})> gaps = ValueNotifier((
    ahead: null,
    behind: null,
  ));

  /// Seconds against the best run at the last quarter passed, and when that
  /// was. Negative is faster.
  ({double delta, double at})? split;

  /// Quarter times of the best run so far, set by the game.
  List<double>? best;
  RacePace? _pace;
  int _quarter = 0;
  double _gapsAt = -1;

  /// The pilot's own times once the finish line is crossed.
  List<double>? finishedRun(RaceSim sim) {
    final h = sim.viewPilot, pace = _pace;
    return h == null || pace == null ? null : pace.run(h);
  }

  void _followPace(RaceSim sim, Racer h) {
    var pace = _pace;
    if (pace == null || !identical(pace.sim, sim)) {
      pace = _pace = RacePace(sim);
      split = placed = null;
      _quarter = 0;
      _gapsAt = -1;
    } else {
      pace.sample();
    }
    if (sim.phase != RacePhase.racing || h.finished) {
      gaps.value = (ahead: null, behind: null);
      return;
    }
    final passed = pace.passed(h), best = this.best;
    if (passed.length > _quarter) {
      _quarter = passed.length;
      if (best != null) {
        split = (delta: passed.last - best[_quarter - 1], at: sim.time);
      }
    }
    // Twice a second. Faster numbers cannot be read during a race.
    if (_gapsAt >= 0 && sim.time - _gapsAt < .5) return;
    _gapsAt = sim.time;
    final racing = [
      for (final i in sim.order)
        if (!sim.racers[i].eliminated) sim.racers[i],
    ];
    final at = racing.indexOf(h);
    double? tenths(double? gap) => gap == null ? null : (gap * 10).round() / 10;
    gaps.value = (
      ahead: at > 0 ? tenths(pace.gap(racing[at - 1], h)) : null,
      behind: at >= 0 && at + 1 < racing.length
          ? tenths(pace.gap(h, racing[at + 1]))
          : null,
    );
  }

  /// Something is about to hit the pilot. Whatever can wait stays silent.
  bool danger = false;

  /// The last change of place. [by] is positive for places won.
  ({int by, double at})? placed;

  int _toastId = 0;

  String _lastToast = '';
  DateTime _lastToastAt = DateTime(2000);

  void showToast(
    String text,
    Color color, {
    bool big = false,
    ToastRank rank = ToastRank.normal,
  }) {
    if (danger && rank == ToastRank.info) return;
    final now = DateTime.now();
    if (text == _lastToast && now.difference(_lastToastAt).inMilliseconds < 1500) return;
    _lastToast = text;
    _lastToastAt = now;
    toast.value = HudToast(++_toastId, text, color, big: big, rank: rank);
  }

  void sync(RaceSim sim) {
    final h = sim.viewPilot;
    phase.value = sim.phase;
    countdown.value = sim.phase == RacePhase.countdown
        ? sim.countdown.ceil()
        : 0;
    // Freeze the clock at the player's finish (the sim keeps running for rivals).
    final shown = sim.viewPilot?.finishTime ?? sim.time;
    raceTime.value = (shown * 10).floorToDouble() / 10;
    final dots = <RailDot>[
      for (final r in sim.racers)
        RailDot(sim.progressOf(r), pilotTint(sim,r), r == h),
    ];
    if (!listEquals(dots, rail.value)) rail.value = dots;
    if (h == null) return;
    // The first look at a race, also after a return to it, is no overtake.
    final known = identical(_pace?.sim, sim);
    _followPace(sim, h);
    if (known &&
        sim.phase == RacePhase.racing &&
        sim.time > 0 &&
        !h.finished &&
        h.place != place.value) {
      placed = (by: place.value - h.place, at: sim.time);
    }
    place.value = h.place;
    finished.value = h.finished;
    boostMeter.value = (h.boostMeter * 20).floorToDouble() / 20;
    boosting.value = h.boosting;
    item.value = h.item;
    special.value = (h.special * 20).floorToDouble() / 20;
    hull.value = (h.hull / h.maxHull * 50).ceilToDouble() / 50;
    breached.value = h.breached;
    specialActive.value = h.specialActive;
    modeLine.value = switch (sim.mode) {
      RaceMode.echoTrail => 'ORBS ${h.orbs}',
      RaceMode.targetRange =>
        'SCORE ${h.score} · ${(sim.timeLimit - sim.time).clamp(0, 99).ceil()}s',
      RaceMode.elimination =>
        sim.phase == RacePhase.racing
            ? 'COLLAPSE IN ${sim.nextCollapseIn.ceil()}'
            : '',
      _ => '',
    };
    depthMetres.value = (DescentTuning.metresStart + h.y * DescentTuning.metresPerPx).round();
  }

  void dispose() {
    for (final n in <ChangeNotifier>[
      place,
      boostMeter,
      boosting,
      item,
      countdown,
      raceTime,
      depthMetres,
      zone,
      rail,
      toast,
      phase,
      outcome,
      gaps,
      finished,
    ]) {
      n.dispose();
    }
  }
}
