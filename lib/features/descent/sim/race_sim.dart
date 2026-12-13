import 'dart:math' as math;

import 'package:hadal/features/descent/sim/bot_pilot.dart';
import 'package:hadal/features/descent/sim/descent_rng.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/ocean_course.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/trench_track.dart';

class RacerSetup {
  const RacerSetup({
    required this.pilot,
    required this.callsign,
    this.isHuman = false,
    this.botTier = 2,
    this.loadout,
  });

  final PilotSpec pilot;
  final ShipLoadout? loadout;
  final String callsign;
  final bool isHuman;
  final int botTier;
}

/// Deterministic fixed-step race world (HADAL v2 §2, §7, combat rulebook).
///
/// Given the same seed, racers and input stream it produces identical results.
class RaceSim {
  RaceSim({
    required this.seed,
    required List<RacerSetup> setups,
    this.mode = RaceMode.race,
    this.timeLimit = 0,
    OceanId ocean = OceanId.sunlitShelf,
  }) : track = TrenchTrack.generate(seed, laps: OceanCourse.of(ocean).laps, course: OceanCourse.of(ocean)),
       _itemRng = DescentRng(seed ^ 0x5A17),
       racers = [
         for (var i = 0; i < setups.length; i++)
           Racer(
             index: i,
             pilot: setups[i].pilot,
             isHuman: setups[i].isHuman,
             callsign: setups[i].callsign,
             botTier: setups[i].botTier,
             loadout:
                 setups[i].loadout ??
                 ShipLoadout.of(ShipSpec.of(setups[i].pilot.homeShip)),
           ),
       ] {
    order = List<int>.generate(racers.length, (i) => i);
    bots = [
      for (final r in racers)
        BotPilot(r, r.isHuman ? 3 : r.botTier, seed * 31 + r.index * 7919),
    ];
    // Staggered grid behind the gate: alternating sides, a row apart, so
    // nobody starts wing-to-wing. The player starts on the second slot.
    final slots = List<int>.generate(racers.length, (i) => i);
    final hi = racers.indexWhere((r) => r.isHuman);
    if (hi >= 0 && racers.length > 1) {
      slots[hi] = 1;
      slots[1] = hi;
    }
    for (var i = 0; i < racers.length; i++) {
      final r = racers[i];
      final k = slots[i];
      r.x = TrenchTrack.center + (k.isEven ? -95.0 : 95.0);
      r.y = DescentTuning.startY - 120 - k * 60.0;
      r.h = DescentTuning.cruiseAltitude + (k.isEven ? 0 : 14);
      r.prevX = r.x;
      r.prevY = r.y;
      r.prevH = r.h;
      r.place = k + 1;
    }
    if (mode == RaceMode.echoTrail && racers.length > 1) {
      // The Echo leader starts ahead, alone in the centre lane.
      racers[1]
        ..x = TrenchTrack.center
        ..y = DescentTuning.startY + 320
        ..prevX = TrenchTrack.center
        ..prevY = DescentTuning.startY + 320;
    }
    if (mode == RaceMode.targetRange) _spawnDrones();
    jellyClearUntil = List<double>.filled(track.jellies.length, -1);
    urchinBurstAt = List<double>.filled(track.urchins.length, -999);
  }

  static const double dt = DescentTuning.dt;
  static const double eliminationInterval = 12.0;
  static const double firstElimination = 15.0;

  final int seed;
  final RaceMode mode;

  /// Seconds before the event ends regardless of position (0 = none).
  final double timeLimit;
  final List<Orb> orbs = List<Orb>.generate(64, (_) => Orb());
  final List<Drone> drones = [];
  double _orbClock = 0;
  double _nextElimination = firstElimination;
  bool _warned = false;
  bool modeOver = false;
  double get nextCollapseIn => math.max(0, _nextElimination - time);
  int eliminations = 0;
  final TrenchTrack track;
  final List<Racer> racers;
  late final List<BotPilot> bots;
  late final List<int> order;
  final DescentRng _itemRng;

  final List<Shot> shots = List<Shot>.generate(32, (_) => Shot());
  final List<Pulse> pulses = List<Pulse>.generate(6, (_) => Pulse());
  final List<AnchorTrap> anchors = List<AnchorTrap>.generate(6, (_) => AnchorTrap());
  final List<Tether> tethers = List<Tether>.generate(4, (_) => Tether());
  final List<InkCloud> spores = List<InkCloud>.generate(10, (_) => InkCloud());
  late final List<double> jellyClearUntil;
  late final List<double> urchinBurstAt;

  final RaceEventBuffer events = RaceEventBuffer();

  RacePhase phase = RacePhase.countdown;
  double countdown = DescentTuning.countdownSeconds;
  double time = 0;
  double postFinishTime = 0;
  int ticks = 0;

  Racer? get human {
    for (final r in racers) {
      if (r.isHuman) return r;
    }
    return null;
  }

  Racer get leader => racers[order[0]];

  bool jellyActive(int i) => time >= jellyClearUntil[i];
  bool urchinReady(int i) =>
      time - urchinBurstAt[i] >= DescentTuning.urchinRespawn;

  /// Projected finish time (real if finished, estimated otherwise).
  double projectedFinish(Racer r) {
    if (r.finished) return r.finishTime!;
    final speed = math.max(r.vy, 600.0);
    return time + (track.finishY - r.y) / speed;
  }

  double progressOf(Racer r) =>
      ((r.y - DescentTuning.startY) / (track.finishY - DescentTuning.startY))
          .clamp(0.0, 1.0);

  // ------------------------------------------------------------------ step

  void step() {
    events.clear();
    ticks++;
    for (final r in racers) {
      r.prevX = r.x;
      r.prevY = r.y;
      r.prevH = r.h;
    }

    if (phase == RacePhase.countdown) {
      _stepCountdown();
      return;
    }

    time += dt;
    if (phase == RacePhase.finished) postFinishTime += dt;

    for (var i = 0; i < racers.length; i++) {
      final r = racers[i];
      if (r.eliminated) continue;
      if (!r.isHuman || r.finished) {
        bots[i].think(this);
      }
    }
    for (final c in track.caches) {
      if (c.cooldown > 0) c.cooldown -= dt;
    }
    for (final r in racers) {
      if (r.eliminated) continue;
      _integrate(r);
    }
    _bumps();
    _weapons();
    _ecosystem();
    _modes();
    _rank();

    final h = human;
    if (phase == RacePhase.racing) {
      final done =
          modeOver ||
          (h != null
              ? (h.finished || h.eliminated)
              : racers.every((r) => r.finished || r.eliminated));
      if (done) phase = RacePhase.finished;
    }
  }

  void _stepCountdown() {
    final before = countdown;
    countdown -= dt;
    if (before.ceil() != countdown.ceil() && countdown > 0) {
      events.add(RaceEventType.countdownTick, -1, 0, 0, countdown.ceil());
    }
    for (var i = 0; i < racers.length; i++) {
      final r = racers[i];
      if (!r.isHuman) bots[i].countdownThink(this);
      if (r.boostPressed) {
        r.boostPressed = false;
        if (countdown <= DescentTuning.launchWindowSeconds) {
          r.launchQueued = true;
        } else if (!r.launchFouled) {
          r.launchFouled = true;
          events.add(RaceEventType.launchFoul, i, r.x, r.y);
        }
      }
      r.itemPressed = false;
      r.rollPressed = false;
    }
    if (countdown <= 0) {
      phase = RacePhase.racing;
      events.add(RaceEventType.dive, -1, 0, 0);
      for (final r in racers) {
        if (r.launchQueued && !r.launchFouled) {
          r.vy = DescentTuning.cruiseSpeed * 0.9;
          r.boostTimer = 1.0;
          events.add(RaceEventType.launchBoost, r.index, r.x, r.y);
        } else if (r.launchFouled) {
          r.vy = 40;
        } else {
          r.vy = DescentTuning.cruiseSpeed * 0.45;
        }
      }
    }
  }

  // ------------------------------------------------------------ integration

  void _integrate(Racer r) {
    final ld = r.loadout;

    r.stunTimer = math.max(0, r.stunTimer - dt);
    r.steerLock = math.max(0, r.steerLock - dt);
    r.boostTimer = math.max(0, r.boostTimer - dt);
    r.scrapeCooldown = math.max(0, r.scrapeCooldown - dt);
    r.jellyCooldown = math.max(0, r.jellyCooldown - dt);
    r.creatureCooldown = math.max(0, r.creatureCooldown - dt);
    r.bumpCooldown = math.max(0, r.bumpCooldown - dt);
    r.ventCooldown = math.max(0, r.ventCooldown - dt);
    r.hitFlash = math.max(0, r.hitFlash - dt);
    r.viewInk = math.max(0, r.viewInk - dt);
    r.sporeTimer = math.max(0, r.sporeTimer - dt);
    r.specialTimer = math.max(0, r.specialTimer - dt);
    r.cloakTimer = math.max(0, r.cloakTimer - dt);
    r.aegisTimer = math.max(0, r.aegisTimer - dt);
    r.aegisShatter = math.max(0, r.aegisShatter - dt);
    r.disruptTimer = math.max(0, r.disruptTimer - dt);
    r.anchoredTimer = math.max(0, r.anchoredTimer - dt);
    r.surgeTimer = math.max(0, r.surgeTimer - dt);
    if (r.surgeTimer <= 0) r.surgeMul = 1;
    _hullTick(r);
    r.weaponCooldown = math.max(0, r.weaponCooldown - dt);
    r.rollTimer = math.max(0, r.rollTimer - dt);
    r.rollCooldown = math.max(0, r.rollCooldown - dt);
    if (phase == RacePhase.racing && !r.finished && r.special < 1) {
      final before = r.special;
      r.special = math.min(1.0, r.special + dt / r.shipSpecial.cooldown);
      if (before < 1 && r.special >= 1) {
        events.add(RaceEventType.specialReady, r.index, r.x, r.y);
      }
    }
    if (r.specialPressed) {
      r.specialPressed = false;
      if (r.special >= 1 && !r.finished && !r.stunned) _activateSpecial(r);
    }
    _runSpecial(r);
    if (mode == RaceMode.targetRange &&
        r.isHuman &&
        r.item == null &&
        r.weaponCooldown <= 0) {
      r.item = PowerUp.apexTrident;
    }

    if (r.boostPressed) {
      r.boostPressed = false;
      if (!r.finished && !r.stunned && r.boostMeter >= 1.0) {
        r.boostMeter -= 1.0;
        r.boostTimer += DescentTuning.boostSeconds * _boostPerk(r);
        events.add(RaceEventType.boost, r.index, r.x, r.y);
      }
    }
    if (r.itemPressed) {
      r.itemPressed = false;
      if (r.item != null && !r.stunned && !r.finished) _fire(r);
    }
    // Skill moves: barrel roll (dodge + dash) and knife-edge (thin profile).
    if (r.rollPressed) {
      r.rollPressed = false;
      if (r.rollCooldown <= 0 && !r.stunned && !r.finished) {
        r.rollTimer = DescentTuning.rollSeconds;
        r.rollCooldown = DescentTuning.rollCooldown;
        r.rollDir = r.steer.abs() > 0.15 ? r.steer.sign : (r.vx >= 0 ? 1 : -1);
        r.vx += r.rollDir * DescentTuning.rollDash;
        r.boostMeter += DescentTuning.rollBoost;
        r.stunts++;
        events.add(RaceEventType.barrelRoll, r.index, r.x, r.y);
      }
    }
    final knifeTarget = r.knifeHeld && !r.stunned && !r.rolling ? 1.0 : 0.0;
    r.knife += (knifeTarget - r.knife) * math.min(1.0, 9 * dt);

    _zones(r);

    // Descent speed.
    var target = DescentTuning.cruiseSpeed * ld.cruiseMul;
    if (r.boosting) target *= DescentTuning.boostMultiplier;
    if (r.isUsing(ShipSpecial.zeroDragWarp)) target *= AbilityTuning.warpMultiplier;
    if (r.surgeTimer > 0) target *= r.surgeMul;
    if (r.anchoredTimer > 0) target *= PowerUpTuning.anchorSlow;
    if (r.isUsing(ShipSpecial.magWinch)) target *= AbilityTuning.winchSurge;
    if (r.drafting) target *= DescentTuning.draftMultiplier;
    if (r.inCurrent) target *= DescentTuning.currentBoost;
    if (r.inKelp && !r.boosting) target *= DescentTuning.kelpDrag;
    final h = human;
    if (!r.isHuman) target *= DescentTuning.botPace[(r.botTier - 1).clamp(0, 2)];
    if (!r.isHuman && h != null && !r.finished && !h.finished) {
      final gap = r.y - h.y;
      if (gap > 850) target *= DescentTuning.rubberAhead;
      if (gap < -950) target *= DescentTuning.rubberBehind;
    }
    // Echo Trail: the leader paces itself ~320 units ahead of the player.
    if (mode == RaceMode.echoTrail &&
        r.index == 1 &&
        h != null &&
        !h.finished) {
      final gap = r.y - h.y;
      target = (h.vy + (320 - gap) * 1.6).clamp(500.0, 2100.0);
    }
    if (r.stunned) {
      target = DescentTuning.cruiseSpeed * DescentTuning.stunnedMultiplier;
    }
    if (r.breached) target = DescentTuning.cruiseSpeed * HullTuning.breachSpeed;
    if (r.finished) target = DescentTuning.cruiseSpeed * 0.55;

    if (r.vy < target) {
      final acc =
          (r.boosting || r.surgeTimer > 0 || r.isUsing(ShipSpecial.zeroDragWarp) || r.isUsing(ShipSpecial.magWinch)
              ? DescentTuning.boostAccel
              : DescentTuning.descentAccel) *
          ld.accelMul;
      r.vy = math.min(target, r.vy + acc * dt);
    } else {
      r.vy = math.max(target, r.vy - DescentTuning.descentDecel * dt);
    }

    // Lateral thrust with water drag.
    // Stunned hulls still answer the stick, just sluggishly.
    final steer = r.steerLock > 0
        ? 0.0
        : r.steer.clamp(-1.0, 1.0) * (r.stunned ? 0.4 : 1.0);
    // Bank-to-turn: the stick rolls the hull first; lift from the bank then
    // carries it sideways. Heavier hulls roll slower and carry momentum.
    final heft = 1 / math.sqrt(ld.mass.clamp(0.6, 2.0));
    final bankTarget = steer * DescentTuning.maxBank;
    final maxStep = DescentTuning.bankRate * heft * ld.lateralMul * dt;
    r.bank += ((bankTarget - r.bank) * math.min(1.0, 7 * dt)).clamp(-maxStep, maxStep);
    final knifeK = 1 - 0.15 * r.knife;
    final lift = math.sin(r.bank) / math.sin(DescentTuning.maxBank);
    r.vx += lift * DescentTuning.lateralAccel * ld.lateralMul * knifeK * dt;
    r.vx -= r.vx * DescentTuning.lateralDamping * dt;
    final cap = DescentTuning.lateralMaxSpeed * ld.lateralMul * 1.6;
    r.vx = r.vx.clamp(-cap, cap);

    // Pitch-to-climb: the nose rises first, then the hull follows it.
    final climb = r.steerLock > 0 ? 0.0 : r.climb.clamp(-1.0, 1.0) * (r.stunned ? 0.4 : 1.0);
    final pitchTarget = climb * DescentTuning.maxPitch;
    final pStep = DescentTuning.pitchRate * heft * dt;
    r.pitch += ((pitchTarget - r.pitch) * math.min(1.0, 6 * dt)).clamp(-pStep, pStep);
    final vhTarget = r.pitch / DescentTuning.maxPitch * DescentTuning.climbMaxSpeed * ld.lateralMul;
    r.vh += (vhTarget - r.vh) * math.min(1.0, DescentTuning.climbResponse * heft * dt);
    if (r.isHuman && !r.finished && phase == RacePhase.racing) _structureAssist(r, steer, climb, dt);

    _vents(r);

    r.x += r.vx * dt;
    r.y += r.vy * dt;
    r.h += r.vh * dt;

    // Never let a hull stay wedged: a current lifts it back to open water.
    if (phase == RacePhase.racing && !r.finished && r.vy < 320 && !r.stunned) {
      r.stuckTime += dt;
    } else {
      r.stuckTime = math.max(0, r.stuckTime - dt * 2);
    }
    if (r.stuckTime > 0.6 && r.rescueTimer <= 0) {
      r.rescueTimer = 0.7;
      r.stuckTime = 0;
      events.add(RaceEventType.currentEnter, r.index, r.x, r.y);
    }
    if (r.rescueTimer > 0) {
      r.rescueTimer = math.max(0, r.rescueTimer - dt);
      final aheadY = r.y + 120;
      final tx = track.lineXAt(aheadY), th = track.lineHAt(aheadY);
      final k = math.min(1.0, 5 * dt);
      r.x += (tx - r.x) * k;
      r.h += (th - r.h) * k;
      r.vx *= 0.9;
      r.vh *= 0.9;
      r.vy = math.max(r.vy, DescentTuning.cruiseSpeed * 0.7);
    }

    if (r.rescueTimer <= 0) _collideWorld(r);
    _skillFeatures(r);
    _tumble(r);
    _draft(r);
    if (!r.finished) {
      _grazes(r);
      _caches(r);
    }
    _hazards(r);

    if (!r.finished && r.y >= track.finishY) {
      final over = (r.y - track.finishY) / math.max(r.vy, 1);
      r.finishTime = time - over;
      r.boostTimer = 0;
      events.add(RaceEventType.finish, r.index, r.x, r.y);
    }

    if (r.boostMeter > DescentTuning.boostMax) {
      r.boostMeter = DescentTuning.boostMax;
    }
  }

  /// Kelp reefs (drag, masks locks) and siphonophore currents (slipstream).
  void _zones(Racer r) {
    final ly = track.local(r.y);
    final wasKelp = r.inKelp;
    r.inKelp = false;
    for (final reef in track.reefs) {
      if (reef.y > ly + 60) break;
      if ((reef.y - ly).abs() > reef.halfHeight) continue;
      if (r.h > reef.height) continue;
      final into = reef.side < 0 ? r.x - reef.x : reef.x - r.x;
      if (into < reef.reach) {
        r.inKelp = true;
        break;
      }
    }
    if (r.inKelp && !wasKelp) {
      events.add(RaceEventType.kelpEnter, r.index, r.x, r.y);
    }

    final wasCurrent = r.inCurrent;
    r.inCurrent = false;
    for (final c in track.currents) {
      if (ly < c.y0 || ly > c.y1) continue;
      if ((r.x - c.xAt(ly)).abs() < DescentTuning.currentHalfWidth + 6 &&
          (r.h - c.hAt(ly)).abs() < 40) {
        r.inCurrent = true;
        r.boostMeter += DescentTuning.currentCharge * dt;
      }
    }
    if (r.inCurrent && !wasCurrent) {
      events.add(RaceEventType.currentEnter, r.index, r.x, r.y);
    }
  }

  void _vents(Racer r) {
    final ly = track.local(r.y);
    for (final v in track.vents) {
      if ((v.y - ly).abs() > DescentTuning.ventHalfHeight + 18) continue;
      if (!v.isJetting(time) || r.h > Vent.reachH) continue;
      final inReach = v.side < 0
          ? r.x < track.leftAt(v.y) + DescentTuning.ventReach
          : r.x > track.rightAt(v.y) - DescentTuning.ventReach;
      if (!inReach) continue;
      // Boosting punches through the jet with far less push.
      final k = r.boosting ? 0.3 : 1.0;
      r.vx += -v.side * DescentTuning.ventPush * k * dt;
      r.vy -= r.vy * 1.4 * k * dt;
      if (r.ventCooldown <= 0) {
        r.ventCooldown = 0.8;
        if (!r.boosting) _stun(r, 0.25, HullTuning.vent);
        events.add(RaceEventType.ventBlast, r.index, r.x, r.y);
      }
    }
  }

  void _stun(Racer r, double seconds, [double damage = 0]) {
    if (_immune(r)) return; // Warp / Vortex Charge shrug off stuns
    if (r.breached) return; // already limping through a reboot
    if (damage > 0) {
      _damage(r, damage);
      if (r.breached) return;
    }
    r.stunTimer = math.max(r.stunTimer, seconds * r.loadout.stunMul);
    r.boostTimer = 0;
    r.hitFlash = 0.45;
    r.hitsTaken++;
  }

  /// Physical contact response: reflect the normal velocity (restitution),
  /// slide along the surface, kick the hull into a tumble scaled by how
  /// square the hit was. `n` points out of the surface toward the ship.
  void _impact(
    Racer r,
    double nx,
    double ny,
    double nh,
    double cx,
    double cy,
    double ch, {
    bool wing = false,
    bool soft = false,
  }) {
    final speed = math.sqrt(r.vx * r.vx + r.vy * r.vy + r.vh * r.vh);
    final vn = r.vx * nx + r.vy * ny + r.vh * nh;
    if (soft && (speed < 1 || -vn / speed < StructureTuning.grazeSeverity)) {
      _graze(r, nx, nh, cx, cy, ch, wing);
      return;
    }
    if (vn < 0) {
      const e = DescentTuning.wallRestitution;
      r.vx -= (1 + e) * vn * nx;
      r.vy -= (1 + e) * vn * ny;
      r.vh -= (1 + e) * vn * nh;
      r.vx *= DescentTuning.wallFriction;
      r.vh *= DescentTuning.wallFriction;
    }
    final severity = speed < 1 ? 0.0 : (-vn / speed).clamp(0.0, 1.0);
    // Remember the contact so the renderer can drag sparks along it.
    r.contactX = cx;
    r.contactY = cy;
    r.contactH = ch;
    r.contactTimer = 0.12;
    if (r.scrapeCooldown > 0) {
      r.vy -= r.vy * 0.35 * dt; // grinding along the rock
      return;
    }
    r.scrapeCooldown = 0.35;
    // The hull twists away from the contact: a wobble, not a flip.
    final kick = 1.2 + 4.5 * severity;
    r.tumbleRollV += (nx >= 0 ? 1 : -1) * kick * (wing ? 1.3 : 1.0) - nh * 0.8;
    r.tumbleYawV += nx * (1 + 3 * severity);
    r.tumblePitchV += nh * 1.6 * (0.4 + severity) - ny * 2 * severity;
    r.hitFlash = math.max(r.hitFlash, 0.08 + 0.18 * severity);
    if (severity > 0.75 && speed > 600 && ny < -0.6) {
      r.vy *= 0.5;
      _stun(r, DescentTuning.headOnStun, HullTuning.headOn);
      r.hullGrace = math.max(r.hullGrace, HullTuning.headOnGrace);
      events.add(RaceEventType.headOn, r.index, cx, cy, -1, -1, ch);
    } else {
      final perk = r.pilot.perk == PilotPerk.breakwater ? PerkTuning.breakwaterScrape : 1.0;
      final loss = (1 - r.loadout.scrapeFactor) * (0.12 + 0.6 * severity) * perk;
      // Light brushes are near-free; real grinds cost up to the doc's 6.
      _damage(r, HullTuning.scrape * (0.15 + severity) * perk);
      r.vy *= 1 - loss.clamp(0.0, 0.4);
      events.add(
        wing ? RaceEventType.wingClip : RaceEventType.scrape,
        r.index,
        cx,
        cy,
        -1,
        -1,
        ch,
      );
    }
  }

  /// A glancing touch inside a designer structure: the hull slides along the
  /// rock (sparks + sound) without losing hull or real speed. Structures are
  /// scenery to thread, not a pinball table.
  void _graze(Racer r, double nx, double nh, double cx, double cy, double ch, bool wing) {
    var l = math.sqrt(nx * nx + nh * nh);
    var ux = nx, uh = nh;
    if (l < 1e-6) {
      ux = r.x < track.lineXAt(r.y) ? 1 : -1;
      uh = 0;
      l = 1;
    }
    ux /= l;
    uh /= l;
    final vn = r.vx * ux + r.vh * uh;
    if (vn < 0) {
      r.vx -= 1.15 * vn * ux;
      r.vh -= 1.15 * vn * uh;
    }
    r.x += ux * 2;
    r.h += uh * 2;
    r.contactX = cx;
    r.contactY = cy;
    r.contactH = ch;
    r.contactTimer = 0.12;
    if (r.scrapeCooldown > 0) return;
    r.scrapeCooldown = 0.5;
    r.vy *= 1 - StructureTuning.grazeSpeedLoss;
    r.tumbleRollV += (ux >= 0 ? 1 : -1) * 0.6;
    r.hitFlash = math.max(r.hitFlash, 0.04);
    events.add(wing ? RaceEventType.wingClip : RaceEventType.scrape, r.index, cx, cy, -1, -1, ch);
  }

  /// Pilot assist inside designer structures (human racers): with the stick
  /// idle the hull eases onto the open racing line, and rock dead ahead
  /// nudges it toward open water before it touches.
  void _structureAssist(Racer r, double steer, double climb, double dt) {
    final course = track.course;
    final y = r.y;
    final p = course.pieceAt(y) ?? course.pieceAt(y + 260);
    if (p == null) return;
    final look = y + math.max(r.vy, 300) * StructureTuning.assistLookAhead;
    final lx = track.lineXAt(look), lh = track.lineHAt(look);
    final idleX = 1 - steer.abs(), idleH = 1 - climb.abs();
    const k = StructureTuning.assistPull;
    r.vx += (lx - r.x) * k * idleX * dt;
    r.vh += (lh - r.h) * k * idleH * dt;
    // Feed-forward: carry the line's own sideways / vertical motion and pay
    // the drag on it. A pull alone settles at a lag of (line speed x drag /
    // pull) - ~200 units behind a slalom line at full speed, into a spire.
    final sx = (track.lineXAt(look + 40) - track.lineXAt(look - 40)) / 80;
    final sh = (track.lineHAt(look + 40) - track.lineHAt(look - 40)) / 80;
    r.vx += sx * r.vy * DescentTuning.lateralDamping * idleX * dt;
    r.vh += sh * r.vy * DescentTuning.climbResponse * idleH * dt;
    // Rock ahead on the current heading: steer around it (stronger, and
    // even against the stick - it only ever pushes toward open water).
    final ax = r.x + r.vx * StructureTuning.assistLookAhead, ah = r.h + r.vh * StructureTuning.assistLookAhead;
    if (track.solidAt(ax, look, ah) || ax < track.leftAt(look) + 20 || ax > track.rightAt(look) - 20) {
      const kk = StructureTuning.assistAvoid;
      r.vx += (lx - r.x).clamp(-120.0, 120.0) * kk * dt;
      r.vh += (lh - r.h).clamp(-120.0, 120.0) * kk * dt;
    }
  }

  // Sample points on the airframe (offsets in x, y, h), rebuilt per call.
  final List<double> _probe = List<double>.filled(18, 0);

  int _airframe(Racer r) {
    final a = r.rollAngle;
    final c = math.cos(a), sn = math.sin(a);
    const span = DescentTuning.wingSpan;
    var k = 0;
    void put(double x, double y, double h) {
      _probe[k++] = x;
      _probe[k++] = y;
      _probe[k++] = h;
    }

    put(0, 34, 0); // nose
    put(0, -28, 2); // tail
    put(span * c, -6, -span * sn); // right wing tip
    put(-span * c, -6, span * sn); // left wing tip
    put(-sn * 9, 4, c * 9); // canopy
    put(sn * 6, 4, -c * 6); // belly
    return 6;
  }

  void _collideWorld(Racer r) {
    // Reef banks / lane walls.
    const rad = DescentTuning.podRadius;
    final l = track.leftAt(r.y);
    if (r.x - rad < l) {
      r.x = l + rad;
      _impact(r, 1, 0, 0, r.x - rad, r.y, r.h, soft: true);
    }
    final rr = track.rightAt(r.y);
    if (r.x + rad > rr) {
      r.x = rr - rad;
      _impact(r, -1, 0, 0, r.x + rad, r.y, r.h, soft: true);
    }
    // Sea floor and ceiling.
    final fl = math.max(DescentTuning.minAltitude, track.floorAt(r.y));
    if (r.h < fl) {
      r.h = fl;
      if (r.vh < -160) {
        _impact(r, 0, 0, 1, r.x, r.y, 0);
      } else if (r.vh < 0) {
        r.vh = 0;
      }
    }
    final ce = track.ceilAt(r.y) - 10;
    if (r.h > ce) {
      r.h = ce;
      if (r.vh > 0) r.vh = 0;
    }

    // Designer set pieces: voxel contact on every airframe probe.
    if (track.course.pieceAt(r.y) != null || track.course.pieceAt(r.y + 40) != null) {
      final n = _airframe(r);
      for (var pass = 0; pass < 2; pass++) {
        var hit = false;
        for (var k = 0; k < n; k++) {
          final px = r.x + _probe[k * 3];
          final py = r.y + _probe[k * 3 + 1];
          final ph = r.h + _probe[k * 3 + 2];
          if (!track.solidAt(px, py, ph)) continue;
          // Surface normal from the occupancy gradient around the probe.
          const d = 12.0;
          var gx = (track.solidAt(px + d, py, ph) ? 1.0 : 0.0) -
              (track.solidAt(px - d, py, ph) ? 1.0 : 0.0);
          var gy = (track.solidAt(px, py + d, ph) ? 1.0 : 0.0) -
              (track.solidAt(px, py - d, ph) ? 1.0 : 0.0);
          var gh = (track.solidAt(px, py, ph + d) ? 1.0 : 0.0) -
              (track.solidAt(px, py, ph - d) ? 1.0 : 0.0);
          if (gx == 0 && gy == 0 && gh == 0) {
            gx = px - r.x;
            gy = py - r.y;
            gh = ph - r.h;
          }
          final len = math.sqrt(gx * gx + gy * gy + gh * gh);
          final nx = -gx / len, ny = -gy / len, nh = -gh / len;
          // Push the hull out until the probe is clear.
          for (var it = 0; it < 6; it++) {
            r.x += nx * 4;
            r.y += ny * 4;
            r.h += nh * 4;
            if (!track.solidAt(r.x + _probe[k * 3], r.y + _probe[k * 3 + 1], r.h + _probe[k * 3 + 2])) {
              break;
            }
          }
          _impact(r, nx, ny, nh, px, py, ph, wing: k == 2 || k == 3, soft: true);
          hit = true;
          break;
        }
        if (!hit) break;
      }
    }

    // Rock arches: legs and crown are solid.
    final lya = track.local(r.y);
    for (final g in track.rings) {
      if (g.y > lya + 60) break;
      if ((g.y - lya).abs() > 60) continue;
      final n = _airframe(r);
      for (var k = 0; k < n; k++) {
        final py = lya + _probe[k * 3 + 1];
        if ((py - g.y).abs() > BoostRing.depth) continue;
        final px = r.x + _probe[k * 3];
        final ph = r.h + _probe[k * 3 + 2];
        if (!g.rockAt(px, ph)) continue;
        // Slide back toward the opening (or around the outside).
        final d = px - g.x;
        final outward = d.abs() > g.radius + BoostRing.thick * 0.5;
        final side = (d >= 0 ? 1.0 : -1.0) * (outward ? 1 : -1);
        final crown = ph > g.h;
        r.x += side * 6;
        if (crown && !outward) r.h -= 6;
        _impact(r, side * 0.9, -0.3, crown && !outward ? -0.5 : 0, px, r.y, ph, wing: k == 2 || k == 3);
        break;
      }
    }

    // Knife-edge slit gates.
    final ly = track.local(r.y);
    for (final g in track.gates) {
      if (g.y > ly + 60) break;
      if ((g.y - ly).abs() > 60) continue;
      final n = _airframe(r);
      for (var k = 0; k < n; k++) {
        final py = ly + _probe[k * 3 + 1];
        if ((py - g.y).abs() > KnifeGate.thick) continue;
        final px = r.x + _probe[k * 3];
        final ph = r.h + _probe[k * 3 + 2];
        if (!g.plateAt(px, ph)) continue;
        final wing = k == 2 || k == 3;
        // Nearest way out of the pillar along x: past its outer edge, or
        // into the slot. Slide that way; forward speed is mostly kept.
        final d = px - g.x;
        final inner = g.gapHalf, outer = g.gapHalf + g.plateHalf;
        final ad = d.abs();
        final toOuter = outer - ad, toSlot = ad - inner;
        final dir = d >= 0 ? 1.0 : -1.0;
        final side = toOuter < toSlot ? dir : -dir;
        final push = math.min(toOuter, toSlot) + 2;
        if (ph > g.h0 && ph < g.h1 || toOuter < toSlot) {
          r.x += side * math.min(push, 10);
          r.vx = side * math.max(r.vx.abs(), 160);
          _impact(r, side * 0.95, -0.3, 0, px, r.y, ph, wing: wing);
        } else {
          // Sill or lintel: bounce vertically toward the slot.
          final up = ph <= g.h0 ? 1.0 : -1.0;
          r.h += up * 6;
          _impact(r, 0, -0.3, up * 0.95, px, r.y, ph, wing: wing);
        }
        break;
      }
    }
  }

  /// Boost rings and knife-gate threading.
  void _skillFeatures(Racer r) {
    final bit = 1 << r.index;
    final ly = track.local(r.y);
    final py = track.local(r.prevY);
    if (py > ly) return; // wrapped this tick
    for (final g in track.rings) {
      if (g.y > ly) break;
      if (g.y < py || g.passedMask & bit != 0) continue;
      if (g.inside(r.x, r.h)) {
        g.passedMask |= bit;
        r.boostTimer = math.max(r.boostTimer, 0.5 * _boostPerk(r));
        r.boostMeter += 0.35;
        r.vy += 140;
        events.add(RaceEventType.ringPass, r.index, g.x, g.y, -1, -1, g.h);
      }
    }
    for (final g in track.gateRings) {
      if (g.y > ly) break;
      if (g.y < py || g.passedMask & bit != 0) continue;
      if (g.inside(r.x, r.h)) {
        g.passedMask |= bit;
        r.boostTimer = math.max(r.boostTimer, 0.5 * _boostPerk(r));
        r.boostMeter += 0.35;
        r.vy += 140;
        events.add(RaceEventType.ringPass, r.index, g.x, g.y, -1, -1, g.h);
      }
    }
    for (final g in track.gates) {
      if (g.y > ly) break;
      if (g.y < py || g.threadedMask & bit != 0) continue;
      if ((r.x - g.x).abs() < g.gapHalf + 4 && r.h > g.h0 && r.h < g.h1) {
        g.threadedMask |= bit;
        r.boostMeter += DescentTuning.knifeBoost;
        r.stunts++;
        events.add(RaceEventType.knifeThread, r.index, g.x, g.y, -1, -1, r.h);
      }
    }
  }

  /// Damped springs: impacts twist the hull, then it rights itself.
  void _tumble(Racer r) {
    r.contactTimer = math.max(0, r.contactTimer - dt);
    r.tumbleRollV += (-90 * r.tumbleRoll - 13 * r.tumbleRollV) * dt;
    r.tumbleRoll = (r.tumbleRoll + r.tumbleRollV * dt).clamp(-0.7, 0.7);
    r.tumbleYawV += (-80 * r.tumbleYaw - 14 * r.tumbleYawV) * dt;
    r.tumbleYaw = (r.tumbleYaw + r.tumbleYawV * dt).clamp(-0.35, 0.35);
    r.tumblePitchV += (-80 * r.tumblePitch - 14 * r.tumblePitchV) * dt;
    r.tumblePitch = (r.tumblePitch + r.tumblePitchV * dt).clamp(-0.3, 0.3);
  }

  void _draft(Racer r) {
    if (r.finished) {
      r.draftTime = 0;
      return;
    }
    var inWake = false;
    for (final o in racers) {
      if (identical(o, r) || o.finished || o.eliminated) continue;
      final gap = o.y - r.y;
      if (gap >= DescentTuning.draftMinGap &&
          gap <= DescentTuning.draftMaxGap &&
          (o.x - r.x).abs() < DescentTuning.draftLateral &&
          (o.h - r.h).abs() < 45) {
        inWake = true;
        break;
      }
    }
    if (inWake) {
      final wasDrafting = r.drafting;
      r.draftTime += dt;
      if (r.drafting) {
        final undertow = r.pilot.perk == PilotPerk.undertow ? PerkTuning.undertowDraft : 1.0;
        r.boostMeter += DescentTuning.draftBoostPerSec * undertow * dt;
        if (!wasDrafting) {
          events.add(RaceEventType.draftStart, r.index, r.x, r.y);
        }
      }
    } else {
      r.draftTime = 0;
    }
  }

  void _grazes(Racer r) {
    final bit = 1 << r.index;
    final ly = track.local(r.y);
    const reach = DescentTuning.podRadius + DescentTuning.grazeRadius;
    final start = track.firstCrystalFrom(r.y - 40);
    for (var i = start; i < track.crystals.length; i++) {
      final c = track.crystals[i];
      if (c.y > ly + 40) break;
      if (c.grazedMask & bit != 0) continue;
      final dx = r.x - c.tipX;
      final dy = ly - c.y;
      final dh = (r.h - c.h) * 0.8;
      if (dx * dx + dy * dy + dh * dh < reach * reach) {
        c.grazedMask |= bit;
        r.boostMeter += DescentTuning.grazeBoost;
        r.special = math.min(1.0, r.special + 0.03);
        r.grazes++;
        r.lumen += 3;
        events.add(RaceEventType.graze, r.index, c.tipX, r.y, -1, -1, c.h);
      }
    }
  }

  void _caches(Racer r) {
    if (r.item != null || mode == RaceMode.targetRange) return;
    if (mode == RaceMode.echoTrail && r.index == 1) {
      return; // the Echo leader never fights
    }
    const reach = DescentTuning.podRadius + DescentTuning.cacheRadius;
    final ly = track.local(r.y);
    for (final c in track.caches) {
      if ((c.y - ly).abs() > 45) continue;
      if (c.cooldown > 0) continue;
      final dx = r.x - c.x;
      final dy = ly - c.y;
      final dh = r.h - c.h;
      if (dx * dx + dy * dy + dh * dh < reach * reach * 1.3) {
        c.cooldown = DescentTuning.cacheCooldown;
        r.item = _rollItem(r.place);
        events.add(RaceEventType.pickup, r.index, c.x, c.y, -1, r.item!.index);
        return;
      }
    }
  }

  /// Placement-weighted pickup (Balance doc §3): leaders get shields and
  /// traps, back-markers get punishers and the Slipwarp catch-up tool.
  PowerUp _rollItem(int place) {
    final row = PowerUpTuning.odds[(place - 1).clamp(0, 3)];
    var roll = _itemRng.nextInt(row.fold(0, (a, b) => a + b));
    for (var i = 0; i < row.length; i++) {
      if (roll < row[i]) return PowerUp.values[i];
      roll -= row[i];
    }
    return PowerUp.apexTrident;
  }

  void _hazards(Racer r) {
    const rad = DescentTuning.podRadius;
    // Glass jellies (cleared ones are harmless until they reform).
    if (r.jellyCooldown <= 0) {
      for (var i = 0; i < track.jellies.length; i++) {
        final j = track.jellies[i];
        final ly = track.local(r.y);
        if ((j.y - ly).abs() > 70 || !jellyActive(i)) continue;
        final dx = r.x - j.xAt(time);
        final dy = ly - j.yAt(time);
        final dh = r.h - j.hAt(time);
        const reach = rad + DescentTuning.jellyRadius + 6;
        if (dx * dx + dy * dy + dh * dh < reach * reach) {
          r.jellyCooldown = 1.0;
          r.vy *= DescentTuning.jellySpeedFactor;
          _stun(r, DescentTuning.jellyStun, HullTuning.jelly);
          events.add(
            RaceEventType.jellyShock,
            r.index,
            j.xAt(time),
            j.yAt(time),
          );
          break;
        }
      }
    }
    // Electric eels & stingrays: contact = EMP stun + boost drain, close pass = graze.
    final bit = 1 << r.index;
    final lyp = track.local(r.y);
    for (final p in track.patrols) {
      final py = p.yAt(time);
      final dyAbs = (lyp - py).abs();
      if (dyAbs > 160) {
        p.grazeMask &= ~bit; // re-arm the graze for the next pass
        continue;
      }
      final px = p.xAt(time);
      final cx = r.x.clamp(px - p.halfLength, px + p.halfLength);
      final dx = r.x - cx;
      final dhp = r.h - p.hAt(time);
      final d = math.sqrt(dx * dx + (lyp - py) * (lyp - py) + dhp * dhp);
      if (d < rad + p.radius) {
        if (r.creatureCooldown <= 0) {
          r.creatureCooldown = 1.2;
          r.boostMeter = math.max(
            0,
            r.boostMeter - DescentTuning.creatureDrain,
          );
          r.vy *= 0.5;
          _stun(r, DescentTuning.creatureStun, HullTuning.creature);
          p.grazeMask |= bit;
          events.add(
            RaceEventType.creatureShock,
            r.index,
            r.x,
            r.y,
            -1,
            p.kind.index,
          );
        }
      } else if (d < rad + p.radius + DescentTuning.creatureGrazeGap &&
          p.grazeMask & bit == 0 &&
          !r.finished) {
        p.grazeMask |= bit;
        r.boostMeter += DescentTuning.creatureGrazeBoost;
        r.creatureGrazes++;
        events.add(
          RaceEventType.creatureGraze,
          r.index,
          cx,
          py,
          -1,
          p.kind.index,
        );
      }
    }
    // Spore clouds: blind whoever passes through.
    for (final c in spores) {
      if (!c.active) continue;
      final rr = c.radius;
      final dx = r.x - c.x;
      final dy = r.y - c.y;
      final dh = r.h - c.h;
      if (dx * dx + dy * dy + dh * dh < rr * rr) {
        final blind = r.pilot.perk == PilotPerk.resonance ? PerkTuning.resonanceBlind : 1.0;
        r.sporeTimer = 0.6 * blind;
        if (c.hitMask & bit == 0) {
          c.hitMask |= bit;
          r.viewInk = DescentTuning.sporeViewSeconds * blind;
          events.add(RaceEventType.sporeHit, r.index, r.x, r.y);
        }
      }
    }
  }

  // ------------------------------------------------------------------ weapons

  T? _free<T>(List<T> pool, bool Function(T) isActive) {
    for (final e in pool) {
      if (!isActive(e)) return e;
    }
    return null;
  }

  int _volleys = 0;

  Shot? _spawnShot(
    Racer r,
    WeaponType type,
    double dirX,
    double dirY,
    double speed,
    double life,
  ) {
    final s = _free(shots, (s) => s.active);
    if (s == null) return null;
    final base = math.max(r.vy, 600.0);
    s
      ..type = type
      ..h = r.h
      ..vh = r.vh * 0.3
      ..x = r.x + dirX * 30
      ..y = r.y + dirY * 40
      ..vx = dirX * speed + r.vx * 0.3
      ..vy = dirY * speed + base * (dirY > 0 ? 1 : 0)
      ..age = 0
      ..life = life
      ..owner = r.index
      ..bounces = 0
      ..homing = type == WeaponType.bioluminescentSwarm
      ..hitMask = 0
      ..net = false
      ..target = -1
      ..volley = ++_volleys
      ..active = true;
    return s;
  }

  void _fire(Racer r) {
    final item = r.item!;
    r.item = null;
    if (mode == RaceMode.targetRange) r.weaponCooldown = 0.45;
    final nx = r.noseX;
    final ny = r.noseY;
    final lock = lockTarget(r, item);
    switch (item) {
      case PowerUp.apexTrident:
        // Auto-lock: the volley is aimed at the locked rival and each bolt
        // steers for it; with no rival in range it fires straight.
        final (ax, ay) = lock == null ? (nx, ny) : _aim(r, lock);
        final volley = _volleys + 1;
        for (final a in const [-PowerUpTuning.tridentSpread, 0.0, PowerUpTuning.tridentSpread]) {
          final ca = math.cos(a), sa = math.sin(a);
          final s = _spawnShot(r, WeaponType.tridentBolt, ax * ca + ay * sa, -ax * sa + ay * ca,
              PowerUpTuning.tridentSpeed, PowerUpTuning.tridentLife);
          s?.volley = volley;
          if (s != null && lock != null) {
            s
              ..homing = true
              ..target = lock.index;
          }
        }
      case PowerUp.stingerSwarm:
        // Locked: a tight cluster aimed at the rival (a wide fan wasted the
        // missiles' turn and they overshot); unlocked: the classic fan.
        final (sx, sy) = lock == null ? (nx, ny) : _aim(r, lock);
        final fan = lock == null ? 0.5 : 0.14;
        for (var k = 0; k < PowerUpTuning.swarmCount; k++) {
          final a = -fan + 2 * fan * k / (PowerUpTuning.swarmCount - 1);
          final ca = math.cos(a), sa = math.sin(a);
          _spawnShot(r, WeaponType.bioluminescentSwarm, sx * ca + sy * sa, -sx * sa + sy * ca, DescentTuning.swarmSpeed,
                  PowerUpTuning.swarmLife)
              ?.target = lock?.index ?? -1;
        }
      case PowerUp.helixNova:
        final p = _free(pulses, (p) => p.active);
        if (p != null) {
          p
            ..x = r.x
            ..y = r.y
            ..h = r.h
            ..age = 0
            ..owner = r.index
            ..hitMask = 0
            ..active = true;
        }
      case PowerUp.forceAegis:
        r.aegisTimer = PowerUpTuning.aegisSeconds;
      case PowerUp.anchorVortex:
        final t = _free(anchors, (t) => t.active);
        if (t != null) {
          t
            ..x = r.x
            ..y = r.y - PowerUpTuning.anchorDropBehind
            ..h = r.h
            ..age = 0
            ..owner = r.index
            ..active = true;
        }
      case PowerUp.slipwarpSurge:
        _blink(r, PowerUpTuning.slipBlink);
        r.surgeTimer = PowerUpTuning.slipSeconds * _boostPerk(r);
        r.surgeMul = PowerUpTuning.slipMultiplier;
      case PowerUp.sonarDisruptor:
        final t = lock;
        if (t != null) {
          final resist = t.pilot.perk == PilotPerk.resonance ? PerkTuning.resonanceBlind : 1.0;
          t.disruptTimer = PowerUpTuning.disruptSeconds * resist;
          events.add(RaceEventType.disrupted, t.index, t.x, t.y, r.index, -1, t.h);
        }
      case PowerUp.pulsenetHook:
        final t = lock;
        final (dx, dy) = t == null ? (nx, ny) : _aim(r, t);
        final hook = _spawnShot(r, WeaponType.vortexTowHarpoon, dx, dy, PowerUpTuning.hookSpeed, PowerUpTuning.hookLife);
        if (hook != null) {
          hook
            ..net = true
            ..homing = t != null
            ..target = t?.index ?? -1;
        }
    }
    events.add(RaceEventType.itemUse, r.index, r.x, r.y, -1, item.index, r.h);
  }

  /// Slipwarp: tear forward [dist] along the course; if the far side is rock,
  /// land on the racing line instead.
  void _blink(Racer r, double dist) {
    final ty = r.y + dist;
    var tx = r.x, th = r.h;
    if (track.solidAt(tx, ty, th) || _rockAt(tx, ty, DescentTuning.podRadius, th) != 0) {
      tx = track.lineXAt(ty);
      th = track.lineHAt(ty);
    }
    r
      ..x = tx
      ..y = ty
      ..h = th;
  }

  /// Anchor Vortex snares: slow and drag rivals inside the pull radius.
  void _anchors() {
    for (final t in anchors) {
      if (!t.active) continue;
      t.age += dt;
      if (t.age > PowerUpTuning.anchorSeconds) {
        t.active = false;
        continue;
      }
      for (final r in racers) {
        if (r.index == t.owner || r.finished || r.eliminated || _immune(r)) continue;
        final dx = t.x - r.x, dy = t.y - r.y, dh = t.h - r.h;
        if (dx * dx + dy * dy + dh * dh > PowerUpTuning.anchorRadius * PowerUpTuning.anchorRadius) continue;
        if (r.boosting) continue; // doc counterplay: boost straight through
        if (r.anchoredTimer <= 0) events.add(RaceEventType.anchored, r.index, r.x, r.y, t.owner);
        r.anchoredTimer = 0.1;
        r.vx += dx.sign * PowerUpTuning.anchorPull * dt;
      }
    }
  }

  /// True if (x, y) is inside rock; also reports which surface for bouncing.
  /// Returns 0 = free, 1 = wall/island (reflect x), 2 = pillar.
  int _rockAt(double x, double y, double r, [double h = DescentTuning.cruiseAltitude]) {
    if (x - r < track.leftAt(y) || x + r > track.rightAt(y)) return 1;
    if (h < track.floorAt(y) - 4) return 2;
    if (track.solidAt(x, y, h)) return 2;
    final ly = track.local(y);
    for (final g in track.gates) {
      if (g.y > ly + 20) break;
      if ((g.y - ly).abs() < KnifeGate.thick + 4 && g.plateAt(x, h)) return 2;
    }
    return 0;
  }

  void _hitRacer(Racer target, Racer? owner, double stun, double speedFactor, [double damage = 0]) {
    if (owner != null && !identical(owner, target) && _aegisBlocks(target)) {
      events.add(RaceEventType.aegisBlock, target.index, target.x, target.y, owner.index, -1, target.h);
      return;
    }
    if (!_immune(target)) target.vy *= speedFactor;
    if (owner != null && !identical(owner, target)) {
      target
        ..lastHitBy = owner.index
        ..lastHitAt = time;
    }
    _stun(target, stun, damage);
    if (owner != null && !identical(owner, target)) {
      owner.hitsLanded++;
      owner.special = math.min(1.0, owner.special + 0.06);
    }
  }

  void _blast(double x, double y, double radius, int owner) {
    // Clear jellies and pop urchins caught in a blast.
    for (var i = 0; i < track.jellies.length; i++) {
      final j = track.jellies[i];
      if ((j.y - y).abs() > radius + 30 || !jellyActive(i)) continue;
      final dx = j.xAt(time) - x;
      final dy = j.yAt(time) - track.local(y);
      if (dx * dx + dy * dy < radius * radius) {
        jellyClearUntil[i] = time + DescentTuning.jellyClearSeconds;
        events.add(RaceEventType.jellyCleared, owner, j.xAt(time), y, -1, -1, j.hAt(time));
      }
    }
    for (var i = 0; i < track.urchins.length; i++) {
      final u = track.urchins[i];
      if ((u.y - track.local(y)).abs() > radius + 20) continue;
      final dx = u.x - x;
      final dy = u.y - track.local(y);
      if (dx * dx + dy * dy < (radius + 10) * (radius + 10)) _burstUrchin(i);
    }
  }

  void _burstUrchin(int i) {
    if (!urchinReady(i)) return;
    urchinBurstAt[i] = time;
    final u = track.urchins[i];
    final c = _free(spores, (c) => c.active);
    if (c != null) {
      c
        ..x = u.x - u.side * 40
        ..y = u.y + (human != null ? (human!.y - track.local(human!.y)) : 0)
        ..h = u.h + 20
        ..age = 0
        ..owner = -1
        ..hitMask = 0
        ..active = true;
    }
    events.add(RaceEventType.urchinBurst, -1, u.x, u.y, -1, -1, u.h);
  }

  void _weapons() {
    const rad = DescentTuning.podRadius;

    // Projectiles.
    for (final s in shots) {
      if (!s.active) continue;
      s.age += dt;
      final owner = racers[s.owner];
      if (s.age > s.life) {
        s.active = false;
        events.add(RaceEventType.shotImpact, s.owner, s.x, s.y, -1, s.type.index);
        continue;
      }
      // Swarm bolts curve toward the nearest rival ahead (kelp masks locks).
      if (s.homing) {
        Racer? best;
        var bestD = 500.0;
        final lk = s.target >= 0 ? racers[s.target] : null;
        // A guided shot keeps its lock even after overshooting (it loops
        // back, like a homing shell); only ghosting / finishing breaks it.
        if (lk != null && !lk.finished && !lk.eliminated && lk.cloakTimer <= 0) {
          best = lk;
          bestD = -1;
        }
        for (final o in bestD < 0 ? const <Racer>[] : racers) {
          if (o.index == s.owner ||
              o.finished ||
              o.inKelp ||
              o.cloakTimer > 0 ||
              o.eliminated) {
            continue;
          }
          final gy = o.y - s.y;
          if (gy < 0) continue;
          final d = gy + (o.x - s.x).abs();
          if (d < bestD) {
            bestD = d;
            best = o;
          }
        }
        if (best != null) {
          final guided = identical(best, lk) && s.type != WeaponType.cavitationTorpedo;
          // Guided: aim where the lock will be when the shot arrives.
          var tx = best.x, ty = best.y;
          if (guided) {
            final dist = math.sqrt((best.x - s.x) * (best.x - s.x) + (best.y - s.y) * (best.y - s.y));
            final closing = math.max(300.0, math.sqrt(s.vx * s.vx + s.vy * s.vy) - best.vy);
            final tgo = (dist / closing).clamp(0.0, 0.6);
            tx += best.vx * tgo;
            ty += best.vy * tgo;
          }
          final desired = math.atan2(tx - s.x, ty - s.y);
          final current = math.atan2(s.vx, s.vy);
          final rate = guided ? PowerUpTuning.guidedTurn : switch (s.type) {
            WeaponType.tridentBolt => PowerUpTuning.tridentTurn,
            WeaponType.vortexTowHarpoon => PowerUpTuning.hookTurn,
            WeaponType.bioluminescentSwarm => PowerUpTuning.swarmTurn,
            _ => DescentTuning.swarmTurn,
          };
          var diff = desired - current;
          if (diff > math.pi) diff -= 2 * math.pi;
          if (diff < -math.pi) diff += 2 * math.pi;
          final turn = diff.clamp(-rate * dt, rate * dt);
          final speed = math.sqrt(s.vx * s.vx + s.vy * s.vy);
          final a = current + turn;
          s.vx = math.sin(a) * speed;
          s.vy = math.cos(a) * speed;
          if (guided) {
            // Match the lock's altitude, but never dive into the seabed
            // when it skims low.
            final aimH = math.max(best.h, track.floorAt(s.y) + 14);
            s.vh = ((aimH - s.h) * 9).clamp(-900.0, 900.0);
          } else {
            s.vh += ((best.h - s.h) * 4 - s.vh) * 3 * dt;
          }
        }
      }
      final nx = s.x + s.vx * dt;
      final ny = s.y + s.vy * dt;
      final nh = s.h + s.vh * dt;
      // Auto-locked power-up shots are guided through the course (arcade
      // homing, like kart-racer shells): scenery between you and the lock
      // no longer eats the shot (it did for 54 % of shots,
      // powerup_effect_rate_test). The floor still stops them.
      final guided = s.target >= 0 && s.type != WeaponType.cavitationTorpedo;
      final rock = guided ? (nh < track.floorAt(ny) ? 2 : 0) : _rockAt(nx, ny, DescentTuning.shotRadius, nh);
      if (rock != 0) {
        if (s.type == WeaponType.trenchBouncerFlak &&
            s.bounces < DescentTuning.flakBounces) {
          s.bounces++;
          if (rock == 1) {
            s.vx = -s.vx;
          } else {
            s.vy = -s.vy * 0.6;
            s.vx = -s.vx;
          }
          events.add(RaceEventType.flakBounce, s.owner, s.x, s.y);
          continue;
        }
        s.active = false;
        events.add(RaceEventType.shotImpact, s.owner, s.x, s.y, -1, s.type.index);
        continue;
      }
      s.x = nx;
      s.y = ny;
      s.h = nh;

      // Kinetic shots clear jellies on contact.
      for (var i = 0; i < track.jellies.length; i++) {
        final j = track.jellies[i];
        final sly = track.local(s.y);
        if ((j.y - sly).abs() > 40 || !jellyActive(i)) continue;
        final dx = j.xAt(time) - s.x;
        final dy = j.yAt(time) - sly;
        final dh = j.hAt(time) - s.h;
        if (dx * dx + dy * dy + dh * dh < 30 * 30) {
          jellyClearUntil[i] = time + DescentTuning.jellyClearSeconds;
          events.add(RaceEventType.jellyCleared, s.owner, s.x, s.y);
          if (s.type != WeaponType.trenchBouncerFlak && s.type != WeaponType.tridentBolt) s.active = false;
        }
      }
      if (!s.active) continue;
      // Urchins pop when shot.
      for (var i = 0; i < track.urchins.length; i++) {
        final u = track.urchins[i];
        final sly = track.local(s.y);
        if ((u.y - sly).abs() > 30 || !urchinReady(i) || (u.h - s.h).abs() > 40) continue;
        final dx = u.x - s.x;
        final dy = u.y - sly;
        if (dx * dx + dy * dy <
            (DescentTuning.urchinRadius + 10) *
                (DescentTuning.urchinRadius + 10)) {
          _burstUrchin(i);
          s.active = false;
          break;
        }
      }
      if (!s.active) continue;

      // Target Range drone-mines.
      if (mode == RaceMode.targetRange) {
        for (final d in drones) {
          if (!d.alive || (d.y - s.y).abs() > 30) continue;
          if ((d.xAt(time) - s.x).abs() < 34 && (d.h - s.h).abs() < 44) {
            d.alive = false;
            s.active = false;
            owner.score += 100;
            events.add(RaceEventType.droneHit, s.owner, d.xAt(time), d.y);
            break;
          }
        }
        if (!s.active) continue;
      }

      for (final r in racers) {
        if (r.index == s.owner || r.finished || r.eliminated) continue;
        if (r.rolling) continue; // a barrel roll slips every shot
        if (r.isUsing(ShipSpecial.acousticGhost)) continue; // shots pass through the ghost
        if (s.hitMask & (1 << r.index) != 0) continue; // a piercing bolt hits each hull once
        if ((r.x - s.x).abs() > rad + DescentTuning.shotRadius + 6) continue;
        if ((r.y - s.y).abs() > DescentTuning.podHalfSpan + rad + 8) continue;
        if ((r.h - s.h).abs() > 30) continue;
        s.hitMask |= 1 << r.index;
        if (s.type == WeaponType.tridentBolt) {
          // One volley = one hit per hull: auto-locked bolts converge, so the
          // sibling bolts of the same volley skip this racer.
          for (final o in shots) {
            if (o.active && o.volley == s.volley) {
              o.hitMask |= 1 << r.index;
            }
          }
        }
        // A guided shot that reaches its lock releases it and carries straight
        // on (Trident bolts pierce on through the pack).
        if (s.target == r.index) {
          s
            ..target = -1
            ..homing = false;
        }
        // Apex Trident bolts pierce on through the pack.
        if (s.type != WeaponType.tridentBolt) s.active = false;
        if (_aegisBlocks(r)) {
          events.add(RaceEventType.aegisBlock, r.index, r.x, r.y, s.owner, -1, r.h);
          break;
        }
        switch (s.type) {
          case WeaponType.cavitationTorpedo:
            // Shkval (homing) torpedoes hit harder: the salvo spreads its
            // stuns over several rivals (56 % hit rate, ability_balance_test).
            _hitRacer(r, owner, DescentTuning.torpedoStun * (s.homing ? AbilityTuning.salvoStunMul : 1.0), 0.45,
                s.homing ? HullTuning.salvoTorpedo : HullTuning.torpedo);
            r.vx += s.vx * 0.4;
            events.add(
              RaceEventType.shotHit,
              r.index,
              s.x,
              s.y,
              s.owner,
              s.type.index,
            );
          case WeaponType.tridentBolt:
            _hitRacer(r, owner, PowerUpTuning.tridentStun, 0.6, PowerUpTuning.tridentDamage);
            events.add(RaceEventType.shotHit, r.index, s.x, s.y, s.owner, s.type.index);
          case WeaponType.trenchBouncerFlak:
            _hitRacer(r, owner, DescentTuning.flakStun, 0.7, HullTuning.flak);
            events.add(
              RaceEventType.shotHit,
              r.index,
              s.x,
              s.y,
              s.owner,
              s.type.index,
            );
          case WeaponType.vortexTowHarpoon:
            if (s.net) {
              // Pulse-Net Hook: thruster stall + -30 % speed.
              _hitRacer(r, owner, PowerUpTuning.hookStun, PowerUpTuning.hookSpeedFactor, PowerUpTuning.hookDamage);
            } else {
              _hitRacer(r, owner, 0.5, 1.0, HullTuning.tow);
            }
            r.vy = math.min(r.vy, DescentTuning.towYank);
            owner.vy += DescentTuning.towSlingshot;
            owner.steerLock = DescentTuning.towLock;
            final t = _free(tethers, (t) => t.active);
            if (t != null) {
              t
                ..owner = s.owner
                ..target = r.index
                ..timer = DescentTuning.towLock
                ..net = s.net
                ..active = true;
            }
            events.add(
              RaceEventType.towHit,
              r.index,
              s.x,
              s.y,
              s.owner,
              s.type.index,
            );
          case WeaponType.bioluminescentSwarm:
            // Light stagger that stacks with multiple bolts.
            r.stunTimer = math.min(
              1.0,
              r.stunTimer + DescentTuning.swarmStagger,
            );
            r.vy *= 0.82;
            r.hitFlash = 0.3;
            r
              ..lastHitBy = owner.index
              ..lastHitAt = time;
            _damage(r, PowerUpTuning.swarmDamage);
            owner.hitsLanded++;
            events.add(
              RaceEventType.swarmHit,
              r.index,
              s.x,
              s.y,
              s.owner,
              s.type.index,
            );
          case WeaponType.hydroShockNova:
            break;
        }
        break;
      }
    }

    // Hydro-Shock Nova rings.
    for (final p in pulses) {
      if (!p.active) continue;
      final owner = racers[p.owner];
      p.age += dt;
      p.x = owner.x;
      p.y = owner.y;
      p.h = owner.h;
      if (p.age > DescentTuning.novaGrow + 0.25) {
        p.active = false;
        continue;
      }
      final rr = p.radius;
      for (final r in racers) {
        if (r.index == p.owner || r.finished) continue;
        if (p.hitMask & (1 << r.index) != 0) continue;
        final dx = r.x - p.x;
        final dy = r.y - p.y;
        final dh = r.h - p.h;
        final d = math.sqrt(dx * dx + dy * dy + dh * dh);
        if (d > rr + rad) continue;
        p.hitMask |= 1 << r.index;
        if (_aegisBlocks(r)) {
          events.add(RaceEventType.aegisBlock, r.index, r.x, r.y, p.owner, -1, r.h);
          continue;
        }
        _hitRacer(r, owner, DescentTuning.novaStun, 0.6, PowerUpTuning.novaDamage);
        final inv = d < 1 ? 0.0 : 1 / d;
        r.vx += dx * inv * DescentTuning.novaPush;
        events.add(RaceEventType.novaHit, r.index, r.x, r.y, p.owner);
      }
      if (p.age < dt * 1.5) _blast(p.x, p.y, PowerUpTuning.novaRadius, p.owner);
    }

    _anchors();
  }

  // ---------------------------------------------------------------- ecosystem

  void _ecosystem() {
    for (final c in spores) {
      if (!c.active) continue;
      c.age += dt;
      if (c.age > DescentTuning.sporeLifetime) c.active = false;
    }
    // Active vent jets set off urchins guarding their mouths.
    for (final v in track.vents) {
      if (!v.isJetting(time)) continue;
      for (var i = 0; i < track.urchins.length; i++) {
        final u = track.urchins[i];
        if (u.side == v.side && (u.y - v.y).abs() < 44 && urchinReady(i)) {
          _burstUrchin(i);
        }
      }
    }
  }

  // ------------------------------------------------------------------ bumps

  void _bumps() {
    const span = DescentTuning.podHalfSpan * 2;
    const lat = 30.0; // lateral reach of each hull (wings)
    const hScale = 2.0; // hulls are thin: vertical reach ~15
    for (var i = 0; i < racers.length; i++) {
      for (var j = i + 1; j < racers.length; j++) {
        final a = racers[i];
        final b = racers[j];
        if (a.eliminated || b.eliminated) continue;
        // The warp bubble slips straight through rivals.
        if (a.isUsing(ShipSpecial.zeroDragWarp) || b.isUsing(ShipSpecial.zeroDragWarp)) continue;
        final dx = b.x - a.x;
        final dyRaw = b.y - a.y;
        final segDy = dyRaw.sign * math.max(0.0, dyRaw.abs() - span);
        final dh = (b.h - a.h) * hScale;
        final d2 = dx * dx + segDy * segDy + dh * dh;
        if (d2 >= 4 * lat * lat) continue;
        final d = math.sqrt(d2);
        double nx, ny, nh;
        if (d < 1e-4) {
          nx = a.index < b.index ? 1 : -1;
          ny = 0;
          nh = 0;
        } else {
          nx = dx / d;
          ny = segDy / d;
          nh = dh / d;
        }
        final ma = _ramMass(a);
        final mb = _ramMass(b);
        final total = ma + mb;
        final overlap = 2 * lat - d;
        a.x -= nx * overlap * mb / total;
        a.y -= ny * overlap * mb / total;
        a.h -= nh * overlap / hScale * mb / total;
        b.x += nx * overlap * ma / total;
        b.y += ny * overlap * ma / total;
        b.h += nh * overlap / hScale * ma / total;
        final rv = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny + (b.vh - a.vh) * nh;
        var jImp = 0.0;
        if (rv < 0) {
          jImp = -(1 + DescentTuning.shipRestitution) * rv / (1 / ma + 1 / mb);
          a.vx -= jImp * nx / ma;
          a.vy -= jImp * ny / ma;
          a.vh -= jImp * nh / ma;
          b.vx += jImp * nx / mb;
          b.vy += jImp * ny / mb;
          b.vh += jImp * nh / mb;
        }
        if (a.bumpCooldown <= 0 || b.bumpCooldown <= 0) {
          // Metal on metal: both hulls twist away from the contact.
          final k = (2.5 + jImp * 0.012).clamp(2.5, 11.0);
          a.tumbleRollV -= nx * k + nh * 3;
          b.tumbleRollV += nx * k + nh * 3;
          a.tumbleYawV -= ny * k * 0.5 + nx * 2;
          b.tumbleYawV += ny * k * 0.5 + nx * 2;
          a.hitFlash = math.max(a.hitFlash, 0.12);
          b.hitFlash = math.max(b.hitFlash, 0.12);
          // Vortex Charge ram: the charging hull knocks the other aside.
          if (a.isUsing(ShipSpecial.vortexCharge)) {
            _hitRacer(b, a, AbilityTuning.ramStun, 0.6, HullTuning.ram);
            b.vx += nx * AbilityTuning.ramPush;
          }
          if (b.isUsing(ShipSpecial.vortexCharge)) {
            _hitRacer(a, b, AbilityTuning.ramStun, 0.6, HullTuning.ram);
            a.vx -= nx * AbilityTuning.ramPush;
          }
          a.bumpCooldown = 0.3;
          b.bumpCooldown = 0.3;
          a.bumps++;
          b.bumps++;
          events.add(
            RaceEventType.bump,
            i,
            a.x + nx * lat,
            a.y + ny * lat,
            j,
            -1,
            a.h + nh * lat / hScale,
          );
        }
      }
    }
  }

  // ------------------------------------------------------------------- rank

  void _rank() {
    for (var i = 1; i < order.length; i++) {
      final v = order[i];
      var k = i - 1;
      while (k >= 0 && _ahead(racers[v], racers[order[k]])) {
        order[k + 1] = order[k];
        k--;
      }
      order[k + 1] = v;
    }
    for (var i = 0; i < order.length; i++) {
      racers[order[i]].place = i + 1;
    }
  }

  static bool _ahead(Racer a, Racer b) {
    if (a.eliminated != b.eliminated) return b.eliminated;
    if (a.eliminated && b.eliminated) return a.y > b.y;
    if (a.finished && b.finished) return a.finishTime! < b.finishTime!;
    if (a.finished != b.finished) return a.finished;
    return a.y > b.y;
  }

  /// Final standings once the human has finished (bots' times projected).
  List<Racer> finalStandings() {
    final list = List<Racer>.of(racers);
    list.sort((a, b) {
      if (a.eliminated != b.eliminated) return a.eliminated ? 1 : -1;
      if (a.eliminated) return b.y.compareTo(a.y);
      return projectedFinish(a).compareTo(projectedFinish(b));
    });
    return list;
  }

  // ------------------------------------------------------------- specials

  void _activateSpecial(Racer r) {
    final sp = r.shipSpecial;
    r.special = 0;
    r.specialsUsed++;
    r.specialTimer = sp.duration;
    events.add(RaceEventType.specialFire, r.index, r.x, r.y, -1, sp.index, r.h);
    switch (sp) {
      case ShipSpecial.magWinch:
        // Harpoon the nearest visible rival ahead (the tow-hit reels us in);
        // the surge runs for the special's duration either way.
        final t = _nearestAhead(r, AbilityTuning.winchRange);
        final (dx, dy) = t == null ? (r.noseX, r.noseY) : _aim(r, t);
        _spawnShot(r, WeaponType.vortexTowHarpoon, dx, dy, DescentTuning.towSpeed, DescentTuning.towLife);
      case ShipSpecial.acousticGhost:
        r.cloakTimer = math.max(r.cloakTimer, sp.duration);
        // Lock-break: homing bolts / auto-locked shots already in flight lose us.
        for (final sh in shots) {
          if (sh.active && sh.owner != r.index && (sh.type == WeaponType.bioluminescentSwarm || sh.target == r.index)) {
            final dx = sh.x - r.x, dy = sh.y - r.y;
            if (dx * dx + dy * dy < 600 * 600) sh.active = false;
          }
        }
      case ShipSpecial.flakCurtain:
        r.flakTimer = 0;
      case ShipSpecial.sonarConcussion:
        const range = AbilityTuning.concussionRange;
        for (final o in racers) {
          if (identical(o, r) || o.finished || o.eliminated) continue;
          final dy = o.y - r.y;
          if (dy <= 0 || dy > range) continue;
          if ((o.x - r.x).abs() > AbilityTuning.concussionHalfWidth + dy * 0.25) continue;
          _hitRacer(o, r, AbilityTuning.concussionStun, 0.55, HullTuning.concussion);
          events.add(RaceEventType.shotHit, o.index, o.x, o.y, r.index, -1, o.h);
        }
        for (final sh in shots) {
          if (!sh.active || sh.owner == r.index) continue;
          final dy = sh.y - r.y;
          if (dy > 0 && dy < range && (sh.x - r.x).abs() < AbilityTuning.concussionHalfWidth + dy * 0.25) {
            sh.active = false;
          }
        }
        _blast(r.x, r.y + range * 0.5, range * 0.5, r.index);
      case ShipSpecial.shkvalSalvo:
        r.salvoLeft = AbilityTuning.salvoCount;
        r.salvoTimer = 0;
      case ShipSpecial.zeroDragWarp:
        r.stunTimer = 0;
        r.boostTimer = math.max(r.boostTimer, 0.3);
      case ShipSpecial.empMaelstrom:
        const rad = AbilityTuning.empRadius;
        for (final o in racers) {
          if (identical(o, r) || o.finished || o.eliminated) continue;
          final dx = o.x - r.x, dy = o.y - r.y, dh = o.h - r.h;
          if (dx * dx + dy * dy + dh * dh > rad * rad) continue;
          o.aegisTimer = 0; // plasma strips Force Aegis (doc counterplay)
          o.aegisShatter = 0;
          _hitRacer(o, r, AbilityTuning.empStun, 0.7, HullTuning.emp);
          o.boostMeter = 0; // plasma strips stored boost
          o.boostTimer = 0;
          events.add(RaceEventType.shotHit, o.index, o.x, o.y, r.index, -1, o.h);
        }
        for (final sh in shots) {
          if (!sh.active || sh.owner == r.index) continue;
          final dx = sh.x - r.x, dy = sh.y - r.y;
          if (dx * dx + dy * dy < rad * rad) sh.active = false;
        }
        _blast(r.x, r.y, rad, r.index);
      case ShipSpecial.vortexCharge:
        r.stunTimer = 0;
    }
  }

  /// Per-tick work for specials that act over time.
  void _runSpecial(Racer r) {
    if (r.finished || r.eliminated) {
      r.salvoLeft = 0;
      return;
    }
    // Shkval Salvo: staggered torpedoes, each at the next visible rival ahead.
    if (r.salvoLeft > 0) {
      r.salvoTimer -= dt;
      if (r.salvoTimer <= 0) {
        final targets = _visibleAhead(r, AbilityTuning.salvoRange);
        final n = AbilityTuning.salvoCount - r.salvoLeft;
        final (dx, dy) = targets.isEmpty ? (r.noseX, r.noseY) : _aim(r, targets[n % targets.length]);
        final shot = _spawnShot(r, WeaponType.cavitationTorpedo, dx, dy, DescentTuning.torpedoSpeed, DescentTuning.torpedoLife);
        shot?.homing = true;
        events.add(RaceEventType.weaponFire, r.index, r.x, r.y, -1, WeaponType.cavitationTorpedo.index, r.h);
        r.salvoLeft--;
        r.salvoTimer = AbilityTuning.salvoInterval;
      }
    }
    // Flak Curtain: rear bursts + shreds shots closing from behind.
    if (r.isUsing(ShipSpecial.flakCurtain)) {
      r.flakTimer -= dt;
      if (r.flakTimer <= 0) {
        r.flakTimer = AbilityTuning.flakInterval;
        for (final a in const [-0.22, 0.22]) {
          _spawnShot(r, WeaponType.trenchBouncerFlak, math.sin(a), -math.cos(a), DescentTuning.flakSpeed, DescentTuning.flakLife * 0.6);
        }
      }
      const shred = AbilityTuning.flakShredRadius;
      for (final sh in shots) {
        if (!sh.active || sh.owner == r.index || sh.y > r.y + 20) continue;
        final dx = sh.x - r.x, dy = sh.y - r.y;
        if (dx * dx + dy * dy < shred * shred) sh.active = false;
      }
    }
  }

  /// Chips hull; at 0 the hull breaches (emergency reboot, never a knockout).
  void _damage(Racer r, double amount) {
    if (amount <= 0 || r.breached || r.hullGrace > 0 || r.finished || _immune(r)) return;
    final wasCritical = r.hullCritical;
    r.hull -= amount;
    r.lastDamageAt = time;
    if (r.hull <= 0) {
      r.hull = 0;
      r.breachTimer = HullTuning.breachSeconds;
      r.stunTimer = HullTuning.breachSeconds;
      r.boostTimer = 0;
      r.hitFlash = 0.6;
      r.breaches++;
      // Credit the attacker when an attack caused it (not a wall).
      final by = time - r.lastHitAt < 0.25 ? r.lastHitBy : -1;
      events.add(RaceEventType.hullBreach, r.index, r.x, r.y, by, -1, r.h);
    } else if (!wasCritical && r.hullCritical) {
      events.add(RaceEventType.hullCritical, r.index, r.x, r.y);
    }
  }

  void _hullTick(Racer r) {
    r.hullGrace = math.max(0, r.hullGrace - dt);
    if (r.breachTimer > 0) {
      r.breachTimer -= dt;
      if (r.breachTimer <= 0) {
        r.breachTimer = 0;
        r.hull = r.maxHull * HullTuning.rebootHull;
        r.hullGrace = HullTuning.rebootGrace;
        events.add(RaceEventType.hullRebooted, r.index, r.x, r.y);
      }
    } else if (r.hull < r.maxHull && time - r.lastDamageAt >= HullTuning.repairDelay) {
      r.hull = math.min(r.maxHull, r.hull + r.maxHull * HullTuning.repairRate * dt);
    }
  }

  /// Force Aegis: swallows one incoming hit, then kicks a short deflect surge.
  bool _aegisBlocks(Racer r) {
    if (r.aegisShatter > 0) return true;
    if (!r.shielded) return false;
    r.aegisTimer = 0;
    r.aegisShatter = PowerUpTuning.aegisShatterSeconds;
    r.surgeTimer = math.max(r.surgeTimer, PowerUpTuning.aegisDeflectSeconds);
    r.surgeMul = math.max(r.surgeMul, PowerUpTuning.aegisDeflectBoost);
    return true;
  }

  bool _immune(Racer r) =>
      r.isUsing(ShipSpecial.vortexCharge) || r.isUsing(ShipSpecial.zeroDragWarp);

  double _ramMass(Racer r) =>
      r.loadout.mass *
      (r.pilot.perk == PilotPerk.breakwater ? PerkTuning.breakwaterMass : 1.0) *
      (r.isUsing(ShipSpecial.vortexCharge) ? 2.0 : 1.0);

  double _boostPerk(Racer r) =>
      r.pilot.perk == PilotPerk.afterglow ? PerkTuning.afterglowBoost : 1.0;

  /// Rivals ahead within [range] that can be targeted (cloaked ones can't),
  /// nearest first.
  List<Racer> _visibleAhead(Racer r, double range) {
    final out = <Racer>[
      for (final o in racers)
        if (!identical(o, r) &&
            !o.finished &&
            !o.eliminated &&
            o.cloakTimer <= 0 &&
            o.y > r.y &&
            o.y - r.y < range)
          o,
    ]..sort((a, b) => (a.y - r.y).compareTo(b.y - r.y));
    return out;
  }

  /// The rival an attack power-up auto-locks: nearest visible rival ahead
  /// within that item's range (null for non-targeted items / none in range).
  /// The HUD shows the same lock as a reticle before firing.
  Racer? lockTarget(Racer r, PowerUp item) {
    final range = switch (item) {
      PowerUp.apexTrident => PowerUpTuning.tridentLockRange,
      PowerUp.stingerSwarm => PowerUpTuning.swarmLockRange,
      PowerUp.pulsenetHook => PowerUpTuning.hookLockRange,
      PowerUp.sonarDisruptor => PowerUpTuning.disruptRange,
      _ => 0.0,
    };
    return range <= 0 ? null : _nearestAhead(r, range);
  }

  Racer? _nearestAhead(Racer r, double range) {
    final l = _visibleAhead(r, range);
    return l.isEmpty ? null : l.first;
  }

  /// Unit direction from [r] to where [t] will be ~0.2 s from now.
  (double, double) _aim(Racer r, Racer t) {
    final dx = t.x + t.vx * 0.2 - r.x;
    final dy = t.y + (t.vy - r.vy) * 0.2 - r.y;
    final l = math.max(1e-6, math.sqrt(dx * dx + dy * dy));
    return (dx / l, dy / l);
  }

  // ---------------------------------------------------------------- modes

  void _spawnDrones() {
    final rng = DescentRng(seed ^ 0xD0E5);
    for (var y = DescentTuning.startY + 900; y < track.finishY - 900; y += rng.range(380, 560)) {
      if (track.course.pieceAt(y) != null) continue;
      final l = track.leftAt(y) + 50;
      final r = track.rightAt(y) - 50;
      final n = rng.chance(0.35) ? 2 : 1;
      for (var k = 0; k < n; k++) {
        final bx =
            l + (r - l) * (n == 1 ? rng.range(0.3, 0.7) : (k == 0 ? 0.3 : 0.7));
        final amp = math.min(bx - l, r - bx) * rng.range(0.3, 0.8);
        drones.add(
          Drone(
            bx,
            y + k * 30,
            amp,
            rng.range(0.7, 1.5),
            rng.range(0, 6.28),
            rng.range(45, 190),
          ),
        );
      }
    }
  }

  void _modes() {
    if (phase != RacePhase.racing) return;
    if (timeLimit > 0 && time >= timeLimit) modeOver = true;

    switch (mode) {
      case RaceMode.elimination:
        if (!_warned && time >= _nextElimination - 3) {
          _warned = true;
          events.add(
            RaceEventType.eliminationWarn,
            racers[_lastActive()].index,
            0,
            0,
          );
        }
        if (time >= _nextElimination) {
          _nextElimination += eliminationInterval;
          _warned = false;
          final activeCount = racers
              .where((r) => !r.eliminated && !r.finished)
              .length;
          if (activeCount > 1) {
            final victim = racers[_lastActive()];
            victim.eliminated = true;
            victim.vy = 0;
            victim.item = null;
            eliminations++;
            events.add(
              RaceEventType.eliminated,
              victim.index,
              victim.x,
              victim.y,
            );
          }
          if (racers.where((r) => !r.eliminated).length <= 1) modeOver = true;
        }
      case RaceMode.echoTrail:
        if (racers.length > 1) {
          final leader = racers[1];
          if (leader.finished) modeOver = true;
          _orbClock += dt;
          if (_orbClock >= 1.1 && !leader.finished) {
            _orbClock = 0;
            for (final o in orbs) {
              if (o.active) continue;
              o
                ..x = leader.x
                ..y = leader.y - 30
                ..h = leader.h
                ..age = 0
                ..active = true;
              break;
            }
          }
        }
        final h = human;
        for (final o in orbs) {
          if (!o.active) continue;
          o.age += dt;
          if (h != null && !h.finished) {
            final dx = h.x - o.x;
            final dy = h.y - o.y;
            final dh = h.h - o.h;
            if (dx * dx + dy * dy + dh * dh < 40 * 40) {
              o.active = false;
              h.orbs++;
              events.add(RaceEventType.orbCollect, h.index, o.x, o.y);
              continue;
            }
          }
          if (h != null && o.y < h.y - 900) o.active = false; // missed
        }
      case RaceMode.targetRange:
        final h = human;
        if (h == null) break;
        for (final d in drones) {
          if (!d.alive || (d.y - h.y).abs() > 40) continue;
          if ((d.xAt(time) - h.x).abs() < DescentTuning.podRadius + 16 &&
              (d.h - h.h).abs() < 32) {
            d.alive = false;
            h.score = math.max(0, h.score - 50);
            _stun(h, 0.5, HullTuning.drone);
            h.vy *= 0.6;
            events.add(RaceEventType.droneCrash, h.index, d.xAt(time), d.y);
          }
        }
      case RaceMode.race:
      case RaceMode.duel:
      case RaceMode.timeTrial:
        break;
    }
  }

  int _lastActive() {
    var worst = -1;
    for (final r in racers) {
      if (r.eliminated || r.finished) continue;
      if (worst < 0 || r.y < racers[worst].y) worst = r.index;
    }
    return worst < 0 ? 0 : worst;
  }
}
