import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

class HudToast {
  const HudToast(this.id, this.text, this.color, {this.big = false});
  final int id;
  final String text;
  final Color color;
  final bool big;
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
  final ValueNotifier<WeaponType?> item = ValueNotifier(null);
  final ValueNotifier<int> countdown = ValueNotifier(3);
  final ValueNotifier<double> raceTime = ValueNotifier(0);
  final ValueNotifier<int> depthMetres = ValueNotifier(6200);
  final ValueNotifier<String> zone = ValueNotifier('TWILIGHT');
  final ValueNotifier<List<RailDot>> rail = ValueNotifier(const []);
  final ValueNotifier<HudToast?> toast = ValueNotifier(null);
  final ValueNotifier<RacePhase> phase = ValueNotifier(RacePhase.countdown);
  final ValueNotifier<RaceOutcome?> outcome = ValueNotifier(null);
  final ValueNotifier<double> special = ValueNotifier(0);
  final ValueNotifier<bool> specialActive = ValueNotifier(false);
  final ValueNotifier<String> modeLine = ValueNotifier('');

  int _toastId = 0;

  void showToast(String text, Color color, {bool big = false}) {
    toast.value = HudToast(++_toastId, text, color, big: big);
  }

  void sync(RaceSim sim) {
    final h = sim.human;
    phase.value = sim.phase;
    countdown.value = sim.phase == RacePhase.countdown ? sim.countdown.ceil() : 0;
    // Freeze the clock at the player's finish (the sim keeps running for rivals).
    final shown = sim.human?.finishTime ?? sim.time;
    raceTime.value = (shown * 10).floorToDouble() / 10;
    final dots = <RailDot>[
      for (final r in sim.racers)
        RailDot(sim.progressOf(r), Color(r.pilot.colorArgb), r.isHuman),
    ];
    if (!listEquals(dots, rail.value)) rail.value = dots;
    if (h == null) return;
    place.value = h.place;
    boostMeter.value = (h.boostMeter * 20).floorToDouble() / 20;
    boosting.value = h.boosting;
    item.value = h.weapon;
    special.value = (h.special * 20).floorToDouble() / 20;
    specialActive.value = h.specialActive;
    modeLine.value = switch (sim.mode) {
      RaceMode.echoTrail => 'ORBS ${h.orbs}',
      RaceMode.targetRange => 'SCORE ${h.score} · ${(sim.timeLimit - sim.time).clamp(0, 99).ceil()}s',
      RaceMode.elimination => sim.phase == RacePhase.racing
          ? 'COLLAPSE IN ${sim.nextCollapseIn.ceil()}'
          : '',
      _ => '',
    };
    depthMetres.value = (6200 + h.y * 0.2).round();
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
    ]) {
      n.dispose();
    }
  }
}
