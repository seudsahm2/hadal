import 'dart:math' as math;

import 'package:hadal/features/descent/sim/bot_pilot.dart';
import 'package:hadal/features/descent/sim/descent_rng.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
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
  }) : track = TrenchTrack.generate(seed),
      _itemRng = DescentRng(seed ^ 0x5A17),
      racers = [
        for (var i = 0; i < setups.length; i++)
          Racer(
            index: i,
            pilot: setups[i].pilot,
            isHuman: setups[i].isHuman,
            callsign: setups[i].callsign,
            botTier: setups[i].botTier,
            loadout: setups[i].loadout ?? ShipLoadout.of(ShipSpec.of(setups[i].pilot.homeShip)),
          ),
      ] {
    order = List<int>.generate(racers.length, (i) => i);
    bots = [
      for (final r in racers)
        BotPilot(r, r.isHuman ? 3 : r.botTier, seed * 31 + r.index * 7919),
    ];
    final lanes = racers.length;
    for (var i = 0; i < lanes; i++) {
      final r = racers[i];
      r.x = TrenchTrack.center + (i - (lanes - 1) / 2) * 62;
      r.y = DescentTuning.startY;
      r.prevX = r.x;
      r.prevY = r.y;
      r.place = i + 1;
    }
    if (mode == RaceMode.echoTrail && racers.length > 1) {
      // The Echo leader starts ahead, alone in the centre lane.
      racers[1]
        ..x = TrenchTrack.center
        ..y = DescentTuning.startY + 170
        ..prevX = TrenchTrack.center
        ..prevY = DescentTuning.startY + 170;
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
  final List<Beam> beams = List<Beam>.generate(8, (_) => Beam());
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
  bool urchinReady(int i) => time - urchinBurstAt[i] >= DescentTuning.urchinRespawn;

  /// Projected finish time (real if finished, estimated otherwise).
  double projectedFinish(Racer r) {
    if (r.finished) return r.finishTime!;
    final speed = math.max(r.vy, 260.0);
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
      final done = modeOver || (h != null ? (h.finished || h.eliminated) : racers.every((r) => r.finished || r.eliminated));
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
    r.weaponCooldown = math.max(0, r.weaponCooldown - dt);
    if (phase == RacePhase.racing && !r.finished && r.special < 1) {
      final before = r.special;
      r.special = math.min(1.0, r.special + dt / 22);
      if (before < 1 && r.special >= 1) events.add(RaceEventType.specialReady, r.index, r.x, r.y);
    }
    if (r.specialPressed) {
      r.specialPressed = false;
      if (r.special >= 1 && !r.finished && !r.stunned) _activateSpecial(r);
    }
    if (mode == RaceMode.targetRange && r.isHuman && r.weapon == null && r.weaponCooldown <= 0) {
      r.weapon = WeaponType.cavitationTorpedo;
    }

    if (r.boostPressed) {
      r.boostPressed = false;
      if (!r.finished && !r.stunned && r.boostMeter >= 1.0) {
        r.boostMeter -= 1.0;
        r.boostTimer += DescentTuning.boostSeconds;
        events.add(RaceEventType.boost, r.index, r.x, r.y);
      }
    }
    if (r.itemPressed) {
      r.itemPressed = false;
      if (r.weapon != null && !r.stunned && !r.finished) _fire(r);
    }

    _zones(r);

    // Descent speed.
    var target = DescentTuning.cruiseSpeed * ld.cruiseMul;
    if (r.boosting) target *= DescentTuning.boostMultiplier;
    final riptide = r.specialActive && r.pilot.special == SpecialType.riptide;
    if (riptide) target *= 1.75;
    if (r.drafting) target *= DescentTuning.draftMultiplier;
    if (r.inCurrent) target *= DescentTuning.currentBoost;
    if (r.inKelp && !r.boosting) target *= DescentTuning.kelpDrag;
    final h = human;
    if (!r.isHuman && h != null && !r.finished && !h.finished) {
      final gap = r.y - h.y;
      if (gap > 600) target *= DescentTuning.rubberAhead;
      if (gap < -500) target *= DescentTuning.rubberBehind;
    }
    // Echo Trail: the leader paces itself ~170 px ahead of the player.
    if (mode == RaceMode.echoTrail && r.index == 1 && h != null && !h.finished) {
      final gap = r.y - h.y;
      target = (h.vy + (170 - gap) * 1.6).clamp(220.0, 980.0);
    }
    if (r.stunned) target = DescentTuning.cruiseSpeed * DescentTuning.stunnedMultiplier;
    if (r.finished) target = DescentTuning.cruiseSpeed * 0.55;

    if (r.vy < target) {
      final acc = (r.boosting || riptide ? DescentTuning.boostAccel : DescentTuning.descentAccel) * ld.accelMul;
      r.vy = math.min(target, r.vy + acc * dt);
    } else {
      r.vy = math.max(target, r.vy - DescentTuning.descentDecel * dt);
    }

    // Lateral thrust with water drag.
    final steer = (r.stunned || r.steerLock > 0) ? 0.0 : r.steer.clamp(-1.0, 1.0);
    r.vx += steer * DescentTuning.lateralAccel * ld.lateralMul * dt;
    r.vx -= r.vx * DescentTuning.lateralDamping * dt;
    final cap = DescentTuning.lateralMaxSpeed * ld.lateralMul * 1.6;
    r.vx = r.vx.clamp(-cap, cap);

    _vents(r);

    r.x += r.vx * dt;
    r.y += r.vy * dt;

    _collideWorld(r);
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

    final targetBank = (r.vx / DescentTuning.lateralMaxSpeed) * 0.38;
    r.bank += (targetBank - r.bank) * math.min(1.0, 10 * dt);
    if (r.boostMeter > DescentTuning.boostMax) r.boostMeter = DescentTuning.boostMax;
  }

  /// Kelp reefs (drag, masks locks) and siphonophore currents (slipstream).
  void _zones(Racer r) {
    final wasKelp = r.inKelp;
    r.inKelp = false;
    for (final reef in track.reefs) {
      if (reef.y > r.y + 60) break;
      if ((reef.y - r.y).abs() > reef.halfHeight) continue;
      final into = reef.side < 0 ? r.x - reef.x : reef.x - r.x;
      if (into < reef.reach) {
        r.inKelp = true;
        break;
      }
    }
    if (r.inKelp && !wasKelp) events.add(RaceEventType.kelpEnter, r.index, r.x, r.y);

    final wasCurrent = r.inCurrent;
    r.inCurrent = false;
    for (final c in track.currents) {
      if (r.y < c.y0 || r.y > c.y1) continue;
      if ((r.x - c.xAt(r.y)).abs() < DescentTuning.currentHalfWidth) {
        r.inCurrent = true;
        r.boostMeter += DescentTuning.currentCharge * dt;
      }
    }
    if (r.inCurrent && !wasCurrent) events.add(RaceEventType.currentEnter, r.index, r.x, r.y);
  }

  void _vents(Racer r) {
    for (final v in track.vents) {
      if ((v.y - r.y).abs() > DescentTuning.ventHalfHeight + 18) continue;
      if (!v.isJetting(time)) continue;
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
        if (!r.boosting) _stun(r, 0.25);
        events.add(RaceEventType.ventBlast, r.index, r.x, r.y);
      }
    }
  }

  void _stun(Racer r, double seconds) {
    if (r.specialActive &&
        (r.pilot.special == SpecialType.riptide || r.pilot.special == SpecialType.breakwater)) {
      return; // specials grant stun immunity
    }
    r.stunTimer = math.max(r.stunTimer, seconds * r.loadout.stunMul);
    r.boostTimer = 0;
    r.hitFlash = 0.45;
    r.hitsTaken++;
  }

  void _scrape(Racer r, double nx) {
    if (r.scrapeCooldown <= 0) {
      r.vy *= r.loadout.scrapeFactor;
      r.vx = nx * (r.vx.abs() * DescentTuning.scrapeBounce + 70);
      r.scrapeCooldown = DescentTuning.scrapeCooldown;
      r.hitFlash = 0.15;
      events.add(RaceEventType.scrape, r.index, r.x - nx * 15, r.y);
    } else {
      if (r.vx * nx < 0) r.vx = nx * r.vx.abs() * DescentTuning.scrapeBounce;
      r.vy -= r.vy * 0.8 * dt;
    }
  }

  void _headOn(Racer r, double cx, double cy) {
    if (r.scrapeCooldown > 0) return;
    r.vy *= DescentTuning.headOnSpeedFactor;
    r.scrapeCooldown = 0.5;
    _stun(r, DescentTuning.headOnStun);
    events.add(RaceEventType.headOn, r.index, cx, cy);
  }

  void _collideWorld(Racer r) {
    const rad = DescentTuning.podRadius;
    for (var k = -1; k <= 1; k += 2) {
      final cy = r.y + k * DescentTuning.podHalfSpan;
      final l = track.leftAt(cy);
      if (r.x - rad < l) {
        r.x = l + rad;
        _scrape(r, 1);
      }
      final rr = track.rightAt(cy);
      if (r.x + rad > rr) {
        r.x = rr - rad;
        _scrape(r, -1);
      }
      final half = track.islandHalfAt(cy);
      if (half > 0.5) {
        final cx = track.islandCxAt(cy);
        final d = r.x - cx;
        if (d.abs() < half + rad) {
          final s = d >= 0 ? 1.0 : -1.0;
          r.x = cx + s * (half + rad);
          _scrape(r, s);
        }
      }
    }

    final start = track.firstPillarFrom(r.y - 80);
    for (var i = start; i < track.pillars.length; i++) {
      final p = track.pillars[i];
      if (p.y > r.y + 80) break;
      _circleHit(r, p.x, p.y, p.r);
    }
  }

  void _circleHit(Racer r, double px, double py, double pr) {
    const rad = DescentTuning.podRadius;
    for (var k = -1; k <= 1; k += 2) {
      final by = r.y + k * DescentTuning.podHalfSpan;
      final dx = r.x - px;
      final dy = by - py;
      final d2 = dx * dx + dy * dy;
      final min = rad + pr;
      if (d2 >= min * min) continue;
      final d = math.sqrt(d2) + 1e-6;
      final nx = dx / d;
      final ny = dy / d;
      final push = min - d;
      r.x += nx * push;
      r.y += ny * push;
      if (k == 1 && ny < -0.6) {
        _headOn(r, px, py - pr);
        r.vx += nx * 160;
      } else {
        _scrape(r, nx >= 0 ? 1 : -1);
      }
      return;
    }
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
          (o.x - r.x).abs() < DescentTuning.draftLateral) {
        inWake = true;
        break;
      }
    }
    if (inWake) {
      final wasDrafting = r.drafting;
      r.draftTime += dt;
      if (r.drafting) {
        r.boostMeter += DescentTuning.draftBoostPerSec * dt;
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
    const reach = DescentTuning.podRadius + DescentTuning.grazeRadius;
    final start = track.firstCrystalFrom(r.y - 40);
    for (var i = start; i < track.crystals.length; i++) {
      final c = track.crystals[i];
      if (c.y > r.y + 40) break;
      if (c.grazedMask & bit != 0) continue;
      final dx = r.x - c.tipX;
      final dy = r.y - c.y;
      if (dx * dx + dy * dy < reach * reach) {
        c.grazedMask |= bit;
        r.boostMeter += DescentTuning.grazeBoost;
        r.special = math.min(1.0, r.special + 0.03);
        r.grazes++;
        r.lumen += 3;
        events.add(RaceEventType.graze, r.index, c.tipX, c.y);
      }
    }
    final ps = track.firstPillarFrom(r.y - 30);
    for (var i = ps; i < track.pillars.length; i++) {
      final p = track.pillars[i];
      if (p.y > r.y + 30) break;
      if (p.nearMissMask & bit != 0) continue;
      final gap = (r.x - p.x).abs() - p.r - DescentTuning.podRadius;
      if ((p.y - r.y).abs() < 14 && gap > 0 && gap < DescentTuning.nearMissDistance) {
        p.nearMissMask |= bit;
        r.boostMeter += DescentTuning.nearMissBoost;
        events.add(RaceEventType.nearMiss, r.index, p.x, p.y);
      }
    }
  }

  void _caches(Racer r) {
    if (r.weapon != null || mode == RaceMode.targetRange) return;
    if (mode == RaceMode.echoTrail && r.index == 1) return; // the Echo leader never fights
    const reach = DescentTuning.podRadius + DescentTuning.cacheRadius;
    for (final c in track.caches) {
      if ((c.y - r.y).abs() > 45) continue;
      if (c.cooldown > 0) continue;
      final dx = r.x - c.x;
      final dy = r.y - c.y;
      if (dx * dx + dy * dy < reach * reach) {
        c.cooldown = DescentTuning.cacheCooldown;
        r.weapon = _rollWeapon(r.place, r.isHuman ? allowedWeapons : null);
        events.add(RaceEventType.pickup, r.index, c.x, c.y, -1, r.weapon!.index);
        return;
      }
    }
  }

  /// Odds by place: leaders get defensive tools, the back gets punishers.
  /// Order: torpedo, nova, lance, fusion, flak, tow, swarm, cutter.
  static const List<List<int>> _odds = [
    [15, 25, 0, 0, 20, 0, 15, 25],
    [20, 10, 0, 10, 15, 15, 20, 10],
    [15, 0, 20, 15, 15, 20, 15, 0],
    [15, 0, 30, 15, 0, 25, 15, 0],
  ];

  /// Weapons the human has unlocked in the Arsenal (null = all).
  Set<WeaponType>? allowedWeapons;

  WeaponType _rollWeapon(int place, [Set<WeaponType>? allowed]) {
    final row = _odds[(place - 1).clamp(0, 3)];
    var total = 0;
    for (var i = 0; i < row.length; i++) {
      if (allowed == null || allowed.contains(WeaponType.values[i])) total += row[i];
    }
    if (total == 0) {
      // Place odds exclude everything unlocked: fall back to any unlocked weapon.
      final list = allowed!.toList()..sort((a, b) => a.index.compareTo(b.index));
      return list[_itemRng.nextInt(list.length)];
    }
    var roll = _itemRng.nextInt(total);
    for (var i = 0; i < row.length; i++) {
      final w = WeaponType.values[i];
      if (allowed != null && !allowed.contains(w)) continue;
      if (roll < row[i]) return w;
      roll -= row[i];
    }
    return WeaponType.cavitationTorpedo;
  }

  void _hazards(Racer r) {
    const rad = DescentTuning.podRadius;
    // Glass jellies (cleared ones are harmless until they reform).
    if (r.jellyCooldown <= 0) {
      for (var i = 0; i < track.jellies.length; i++) {
        final j = track.jellies[i];
        if ((j.y - r.y).abs() > 70 || !jellyActive(i)) continue;
        final dx = r.x - j.xAt(time);
        final dy = r.y - j.yAt(time);
        const reach = rad + DescentTuning.jellyRadius;
        if (dx * dx + dy * dy < reach * reach) {
          r.jellyCooldown = 1.0;
          r.vy *= DescentTuning.jellySpeedFactor;
          _stun(r, DescentTuning.jellyStun);
          events.add(RaceEventType.jellyShock, r.index, j.xAt(time), j.yAt(time));
          break;
        }
      }
    }
    // Electric eels & stingrays: contact = EMP stun + boost drain, close pass = graze.
    final bit = 1 << r.index;
    for (final p in track.patrols) {
      final py = p.yAt(time);
      final dyAbs = (r.y - py).abs();
      if (dyAbs > 160) {
        p.grazeMask &= ~bit; // re-arm the graze for the next pass
        continue;
      }
      final px = p.xAt(time);
      final cx = r.x.clamp(px - p.halfLength, px + p.halfLength);
      final dx = r.x - cx;
      final d = math.sqrt(dx * dx + (r.y - py) * (r.y - py));
      if (d < rad + p.radius) {
        if (r.creatureCooldown <= 0) {
          r.creatureCooldown = 1.2;
          r.boostMeter = math.max(0, r.boostMeter - DescentTuning.creatureDrain);
          r.vy *= 0.5;
          _stun(r, DescentTuning.creatureStun);
          p.grazeMask |= bit;
          events.add(RaceEventType.creatureShock, r.index, r.x, r.y, -1, p.kind.index);
        }
      } else if (d < rad + p.radius + DescentTuning.creatureGrazeGap && p.grazeMask & bit == 0 && !r.finished) {
        p.grazeMask |= bit;
        r.boostMeter += DescentTuning.creatureGrazeBoost;
        r.creatureGrazes++;
        events.add(RaceEventType.creatureGraze, r.index, cx, py, -1, p.kind.index);
      }
    }
    // Spore clouds: blind whoever passes through.
    for (final c in spores) {
      if (!c.active) continue;
      final rr = c.radius;
      final dx = r.x - c.x;
      final dy = r.y - c.y;
      if (dx * dx + dy * dy < rr * rr) {
        r.sporeTimer = 0.6;
        if (c.hitMask & bit == 0) {
          c.hitMask |= bit;
          r.viewInk = DescentTuning.sporeViewSeconds;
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

  void _spawnShot(Racer r, WeaponType type, double dirX, double dirY, double speed, double life) {
    final s = _free(shots, (s) => s.active);
    if (s == null) return;
    final base = math.max(r.vy, 260.0);
    s
      ..type = type
      ..x = r.x + dirX * 30
      ..y = r.y + dirY * 40
      ..vx = dirX * speed + r.vx * 0.3
      ..vy = dirY * speed + base * (dirY > 0 ? 1 : 0)
      ..age = 0
      ..life = life
      ..owner = r.index
      ..bounces = 0
      ..active = true;
  }

  void _fire(Racer r) {
    final w = r.weapon!;
    r.weapon = null;
    if (mode == RaceMode.targetRange) r.weaponCooldown = 0.45;
    final nx = r.noseX;
    final ny = r.noseY;
    switch (w) {
      case WeaponType.cavitationTorpedo:
        _spawnShot(r, w, nx, ny, DescentTuning.torpedoSpeed, DescentTuning.torpedoLife);
      case WeaponType.depthChargeFusion:
        _spawnShot(r, w, nx, ny, DescentTuning.fusionSpeed, DescentTuning.fusionLife);
      case WeaponType.vortexTowHarpoon:
        _spawnShot(r, w, nx, ny, DescentTuning.towSpeed, DescentTuning.towLife);
      case WeaponType.trenchBouncerFlak:
        for (final a in const [-DescentTuning.flakAngle, DescentTuning.flakAngle]) {
          final ca = math.cos(a);
          final sa = math.sin(a);
          _spawnShot(r, w, nx * ca + ny * sa, -nx * sa + ny * ca, DescentTuning.flakSpeed, DescentTuning.flakLife);
        }
      case WeaponType.bioluminescentSwarm:
        for (final a in const [-0.42, -0.21, 0.0, 0.21, 0.42]) {
          final ca = math.cos(a);
          final sa = math.sin(a);
          _spawnShot(r, w, nx * ca + ny * sa, -nx * sa + ny * ca, DescentTuning.swarmSpeed, DescentTuning.swarmLife);
        }
      case WeaponType.hydroShockNova:
        final p = _free(pulses, (p) => p.active);
        if (p != null) {
          p
            ..x = r.x
            ..y = r.y
            ..age = 0
            ..owner = r.index
            ..hitMask = 0
            ..active = true;
        }
      case WeaponType.abyssalRailLance:
      case WeaponType.cryoWakeCutter:
        final b = _free(beams, (b) => b.active);
        if (b != null) {
          b
            ..type = w
            ..owner = r.index
            ..x = r.x
            ..y0 = r.y
            ..y1 = r.y
            ..age = 0
            ..fired = w == WeaponType.cryoWakeCutter
            ..hitMask = 0
            ..active = true;
          if (w == WeaponType.abyssalRailLance) {
            events.add(RaceEventType.lanceCharge, r.index, r.x, r.y);
          }
        }
    }
    events.add(RaceEventType.weaponFire, r.index, r.x, r.y, -1, w.index);
  }

  /// True if (x, y) is inside rock; also reports which surface for bouncing.
  /// Returns 0 = free, 1 = wall/island (reflect x), 2 = pillar.
  int _rockAt(double x, double y, double r) {
    if (x - r < track.leftAt(y) || x + r > track.rightAt(y)) return 1;
    final half = track.islandHalfAt(y);
    if (half > 0.5 && (x - track.islandCxAt(y)).abs() < half + r) return 1;
    final ps = track.firstPillarFrom(y - 40);
    for (var i = ps; i < track.pillars.length; i++) {
      final p = track.pillars[i];
      if (p.y > y + 40) break;
      final dx = x - p.x;
      final dy = y - p.y;
      if (dx * dx + dy * dy < (p.r + r) * (p.r + r)) return 2;
    }
    return 0;
  }

  void _hitRacer(Racer target, Racer? owner, double stun, double speedFactor) {
    final immune = target.specialActive &&
        (target.pilot.special == SpecialType.riptide || target.pilot.special == SpecialType.breakwater);
    if (!immune) target.vy *= speedFactor;
    _stun(target, stun);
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
      final dy = j.yAt(time) - y;
      if (dx * dx + dy * dy < radius * radius) {
        jellyClearUntil[i] = time + DescentTuning.jellyClearSeconds;
        events.add(RaceEventType.jellyCleared, owner, j.xAt(time), j.yAt(time));
      }
    }
    for (var i = 0; i < track.urchins.length; i++) {
      final u = track.urchins[i];
      if ((u.y - y).abs() > radius + 20) continue;
      final dx = u.x - x;
      final dy = u.y - y;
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
        ..y = u.y
        ..age = 0
        ..owner = -1
        ..hitMask = 0
        ..active = true;
    }
    events.add(RaceEventType.urchinBurst, -1, u.x, u.y);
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
        if (s.type == WeaponType.depthChargeFusion) {
          _fusionBlast(s.x, s.y, s.owner);
        } else {
          events.add(RaceEventType.shotImpact, s.owner, s.x, s.y, -1, s.type.index);
        }
        continue;
      }
      // Swarm bolts curve toward the nearest rival ahead (kelp masks locks).
      if (s.type == WeaponType.bioluminescentSwarm) {
        Racer? best;
        var bestD = 500.0;
        for (final o in racers) {
          if (o.index == s.owner || o.finished || o.inKelp || o.cloakTimer > 0 || o.eliminated) continue;
          final gy = o.y - s.y;
          if (gy < 0) continue;
          final d = gy + (o.x - s.x).abs();
          if (d < bestD) {
            bestD = d;
            best = o;
          }
        }
        if (best != null) {
          final desired = math.atan2(best.x - s.x, best.y - s.y);
          final current = math.atan2(s.vx, s.vy);
          final turn = (desired - current).clamp(-DescentTuning.swarmTurn * dt, DescentTuning.swarmTurn * dt);
          final speed = math.sqrt(s.vx * s.vx + s.vy * s.vy);
          final a = current + turn;
          s.vx = math.sin(a) * speed;
          s.vy = math.cos(a) * speed;
        }
      }
      final nx = s.x + s.vx * dt;
      final ny = s.y + s.vy * dt;
      final rock = _rockAt(nx, ny, DescentTuning.shotRadius);
      if (rock != 0) {
        if (s.type == WeaponType.trenchBouncerFlak && s.bounces < DescentTuning.flakBounces) {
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
        if (s.type == WeaponType.depthChargeFusion) {
          _fusionBlast(s.x, s.y, s.owner);
        } else {
          events.add(RaceEventType.shotImpact, s.owner, s.x, s.y, -1, s.type.index);
        }
        continue;
      }
      s.x = nx;
      s.y = ny;

      // Kinetic shots clear jellies on contact.
      for (var i = 0; i < track.jellies.length; i++) {
        final j = track.jellies[i];
        if ((j.y - s.y).abs() > 40 || !jellyActive(i)) continue;
        final dx = j.xAt(time) - s.x;
        final dy = j.yAt(time) - s.y;
        if (dx * dx + dy * dy < 26 * 26) {
          jellyClearUntil[i] = time + DescentTuning.jellyClearSeconds;
          events.add(RaceEventType.jellyCleared, s.owner, s.x, s.y);
          if (s.type != WeaponType.trenchBouncerFlak) s.active = false;
          if (s.type == WeaponType.depthChargeFusion) _fusionBlast(s.x, s.y, s.owner);
        }
      }
      if (!s.active) continue;
      // Urchins pop when shot.
      for (var i = 0; i < track.urchins.length; i++) {
        final u = track.urchins[i];
        if ((u.y - s.y).abs() > 30 || !urchinReady(i)) continue;
        final dx = u.x - s.x;
        final dy = u.y - s.y;
        if (dx * dx + dy * dy < (DescentTuning.urchinRadius + 10) * (DescentTuning.urchinRadius + 10)) {
          _burstUrchin(i);
          s.active = false;
          break;
        }
      }
      if (!s.active) continue;

      // Target Range drone-mines.
      if (mode == RaceMode.targetRange) {
        for (final d in drones) {
          if (!d.alive || (d.y - s.y).abs() > 26) continue;
          if ((d.xAt(time) - s.x).abs() < 22) {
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
        if ((r.x - s.x).abs() > rad + DescentTuning.shotRadius) continue;
        if ((r.y - s.y).abs() > DescentTuning.podHalfSpan + rad) continue;
        s.active = false;
        switch (s.type) {
          case WeaponType.cavitationTorpedo:
            _hitRacer(r, owner, DescentTuning.torpedoStun, 0.45);
            r.vx += s.vx * 0.4;
            events.add(RaceEventType.shotHit, r.index, s.x, s.y, s.owner, s.type.index);
          case WeaponType.depthChargeFusion:
            _fusionBlast(s.x, s.y, s.owner);
          case WeaponType.trenchBouncerFlak:
            _hitRacer(r, owner, DescentTuning.flakStun, 0.7);
            events.add(RaceEventType.shotHit, r.index, s.x, s.y, s.owner, s.type.index);
          case WeaponType.vortexTowHarpoon:
            _hitRacer(r, owner, 0.5, 1.0);
            r.vy = math.min(r.vy, DescentTuning.towYank);
            owner.vy += DescentTuning.towSlingshot;
            owner.steerLock = DescentTuning.towLock;
            final t = _free(tethers, (t) => t.active);
            if (t != null) {
              t
                ..owner = s.owner
                ..target = r.index
                ..timer = DescentTuning.towLock
                ..active = true;
            }
            events.add(RaceEventType.towHit, r.index, s.x, s.y, s.owner, s.type.index);
          case WeaponType.bioluminescentSwarm:
            // Light stagger that stacks with multiple bolts.
            r.stunTimer = math.min(1.0, r.stunTimer + DescentTuning.swarmStagger);
            r.vy *= 0.82;
            r.hitFlash = 0.3;
            owner.hitsLanded++;
            events.add(RaceEventType.swarmHit, r.index, s.x, s.y, s.owner, s.type.index);
          case WeaponType.hydroShockNova:
          case WeaponType.abyssalRailLance:
          case WeaponType.cryoWakeCutter:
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
        final d = math.sqrt(dx * dx + dy * dy);
        if (d > rr + rad) continue;
        p.hitMask |= 1 << r.index;
        _hitRacer(r, owner, DescentTuning.novaStun, 0.6);
        final inv = d < 1 ? 0.0 : 1 / d;
        r.vx += dx * inv * DescentTuning.novaPush;
        events.add(RaceEventType.novaHit, r.index, r.x, r.y, p.owner);
      }
      if (p.age < dt * 1.5) _blast(p.x, p.y, DescentTuning.novaRadius, p.owner);
    }

    // Rail-Lance and Cryo cutter beams.
    for (final b in beams) {
      if (!b.active) continue;
      final owner = racers[b.owner];
      b.age += dt;
      if (b.type == WeaponType.abyssalRailLance) {
        if (!b.fired) {
          b.x = owner.x;
          b.y0 = owner.y + 30;
          if (b.age >= DescentTuning.lanceCharge) {
            b.fired = true;
            b.age = 0;
            var y = b.y0;
            while (y < b.y0 + DescentTuning.lanceLength) {
              if (_rockAt(b.x, y, 2) != 0) break;
              y += 10;
            }
            b.y1 = y;
            events.add(RaceEventType.lanceFire, b.owner, b.x, b.y0);
            for (final r in racers) {
              if (r.index == b.owner || r.finished) continue;
              if ((r.x - b.x).abs() > DescentTuning.lanceHalfWidth + rad) continue;
              if (r.y < b.y0 - 30 || r.y > b.y1 + 20) continue;
              _hitRacer(r, owner, DescentTuning.lanceStun, 0.45);
              events.add(RaceEventType.lanceHit, r.index, r.x, r.y, b.owner);
            }
            // The beam pops urchins it crosses (but passes through jellies).
            for (var i = 0; i < track.urchins.length; i++) {
              final u = track.urchins[i];
              if (u.y > b.y0 && u.y < b.y1 && (u.x - b.x).abs() < DescentTuning.urchinRadius + 12) {
                _burstUrchin(i);
              }
            }
          }
        } else if (b.age > DescentTuning.lanceShow) {
          b.active = false;
        }
      } else {
        // Cryo cutter: horizontal side beams locked to the owner's depth.
        b.y0 = owner.y;
        b.x = owner.x;
        var xl = track.leftAt(owner.y);
        var xr = track.rightAt(owner.y);
        final half = track.islandHalfAt(owner.y);
        if (half > 0.5) {
          final cx = track.islandCxAt(owner.y);
          if (owner.x < cx) {
            xr = cx - half;
          } else {
            xl = cx + half;
          }
        }
        b.xl = xl;
        b.xr = xr;
        if (b.age > DescentTuning.cutterShow) {
          b.active = false;
          continue;
        }
        for (final r in racers) {
          if (r.index == b.owner || r.finished) continue;
          if (b.hitMask & (1 << r.index) != 0) continue;
          if ((r.y - owner.y).abs() > DescentTuning.cutterHalfHeight) continue;
          if (r.x < xl || r.x > xr) continue;
          b.hitMask |= 1 << r.index;
          _hitRacer(r, owner, DescentTuning.cutterStun, 0.5);
          r.vx += (r.x >= owner.x ? 1 : -1) * 200;
          events.add(RaceEventType.cutterHit, r.index, r.x, r.y, b.owner);
        }
      }
    }

    for (final t in tethers) {
      if (!t.active) continue;
      t.timer -= dt;
      if (t.timer <= 0) t.active = false;
    }
  }

  void _fusionBlast(double x, double y, int ownerIndex) {
    final owner = racers[ownerIndex];
    events.add(RaceEventType.fusionBlast, ownerIndex, x, y);
    for (final r in racers) {
      if (r.finished) continue;
      final dx = r.x - x;
      final dy = r.y - y;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d > DescentTuning.fusionRadius) continue;
      final self = r.index == ownerIndex;
      // Point-blank shots catch the shooter too.
      _hitRacer(r, self ? null : owner, DescentTuning.fusionStun * (self ? 0.8 : 1), 0.4);
      final inv = d < 1 ? 0.0 : 1 / d;
      r.vx += dx * inv * 260;
      events.add(RaceEventType.shotHit, r.index, r.x, r.y, ownerIndex, WeaponType.depthChargeFusion.index);
    }
    _blast(x, y, DescentTuning.fusionRadius, ownerIndex);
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
        if (u.side == v.side && (u.y - v.y).abs() < 44 && urchinReady(i)) _burstUrchin(i);
      }
    }
  }

  // ------------------------------------------------------------------ bumps

  void _bumps() {
    const rad = DescentTuning.podRadius;
    const span = DescentTuning.podHalfSpan * 2;
    for (var i = 0; i < racers.length; i++) {
      for (var j = i + 1; j < racers.length; j++) {
        final a = racers[i];
        final b = racers[j];
        if (a.eliminated || b.eliminated) continue;
        final aRip = a.specialActive && a.pilot.special == SpecialType.riptide;
        final bRip = b.specialActive && b.pilot.special == SpecialType.riptide;
        if (aRip || bRip) continue; // Riptide slips through rivals
        final dx = b.x - a.x;
        final dyRaw = b.y - a.y;
        final segDy = dyRaw.sign * math.max(0.0, dyRaw.abs() - span);
        final d2 = dx * dx + segDy * segDy;
        if (d2 >= 4 * rad * rad) continue;
        final d = math.sqrt(d2);
        double nx;
        double ny;
        if (d < 1e-4) {
          nx = a.index < b.index ? 1 : -1;
          ny = 0;
        } else {
          nx = dx / d;
          ny = segDy / d;
        }
        final ma = a.loadout.mass;
        final mb = b.loadout.mass;
        final overlap = 2 * rad - d;
        final total = ma + mb;
        a.x -= nx * overlap * mb / total;
        a.y -= ny * overlap * mb / total;
        b.x += nx * overlap * ma / total;
        b.y += ny * overlap * ma / total;
        final rv = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny;
        if (rv < 0) {
          final jImp = -(1 + DescentTuning.bumpRestitution) * rv / (1 / ma + 1 / mb);
          a.vx -= jImp * nx / ma;
          a.vy -= jImp * ny / ma;
          b.vx += jImp * nx / mb;
          b.vy += jImp * ny / mb;
        }
        a.vx -= nx * 90 * mb / total;
        b.vx += nx * 90 * ma / total;
        if (a.bumpCooldown <= 0 || b.bumpCooldown <= 0) {
          // Breakwater ram: whoever carries the shield stuns the other.
          if (a.specialActive && a.pilot.special == SpecialType.breakwater) {
            _hitRacer(b, a, 0.6, 0.6);
            b.vx += nx * 260;
          }
          if (b.specialActive && b.pilot.special == SpecialType.breakwater) {
            _hitRacer(a, b, 0.6, 0.6);
            a.vx -= nx * 260;
          }
          a.bumpCooldown = 0.3;
          b.bumpCooldown = 0.3;
          a.bumps++;
          b.bumps++;
          events.add(RaceEventType.bump, i, (a.x + b.x) / 2, (a.y + b.y) / 2, j);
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
    r.special = 0;
    r.specialsUsed++;
    events.add(RaceEventType.specialFire, r.index, r.x, r.y, -1, r.pilot.special.index);
    switch (r.pilot.special) {
      case SpecialType.riptide:
        r.specialTimer = 1.6;
        r.stunTimer = 0;
        r.boostTimer = math.max(r.boostTimer, 0.4);
      case SpecialType.breakwater:
        r.specialTimer = 4.0;
        r.stunTimer = 0;
      case SpecialType.resonance:
        r.specialTimer = 0.6;
        r.cloakTimer = 3.0;
        const reach = 260.0;
        for (final sh in shots) {
          if (!sh.active || sh.owner == r.index) continue;
          final dx = sh.x - r.x;
          final dy = sh.y - r.y;
          if (dx * dx + dy * dy < reach * reach * 1.6) sh.active = false;
        }
        for (final c in spores) {
          if (c.active && (c.y - r.y).abs() < 320) c.active = false;
        }
        _blast(r.x, r.y, 300, r.index);
        for (final o in racers) {
          if (identical(o, r) || o.finished || o.eliminated) continue;
          final dx = o.x - r.x;
          final dy = o.y - r.y;
          if (dx * dx + dy * dy < reach * reach) {
            final steal = math.min(0.5, o.boostMeter);
            o.boostMeter -= steal;
            r.boostMeter += steal;
          }
        }
      case SpecialType.afterglow:
        r.specialTimer = 0.8;
        r.boostMeter = math.min(DescentTuning.boostMax, r.boostMeter + 1);
        for (final o in racers) {
          if (identical(o, r) || o.finished || o.eliminated) continue;
          if ((o.y - r.y).abs() > 480) continue;
          o.sporeTimer = 2.2;
          if (o.isHuman) o.viewInk = 1.8;
        }
    }
  }

  // ---------------------------------------------------------------- modes

  void _spawnDrones() {
    final rng = DescentRng(seed ^ 0xD0E5);
    for (var y = 1100.0; y < track.finishY - 700; y += rng.range(190, 280)) {
      if (track.islandHalfAt(y) > 0.5) continue;
      final l = track.leftAt(y) + 40;
      final r = track.rightAt(y) - 40;
      final n = rng.chance(0.35) ? 2 : 1;
      for (var k = 0; k < n; k++) {
        final bx = l + (r - l) * (n == 1 ? rng.range(0.3, 0.7) : (k == 0 ? 0.3 : 0.7));
        final amp = math.min(bx - l, r - bx) * rng.range(0.3, 0.9);
        drones.add(Drone(bx, y + k * 30, amp, rng.range(0.7, 1.5), rng.range(0, 6.28)));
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
          events.add(RaceEventType.eliminationWarn, racers[_lastActive()].index, 0, 0);
        }
        if (time >= _nextElimination) {
          _nextElimination += eliminationInterval;
          _warned = false;
          final activeCount = racers.where((r) => !r.eliminated && !r.finished).length;
          if (activeCount > 1) {
            final victim = racers[_lastActive()];
            victim.eliminated = true;
            victim.vy = 0;
            victim.weapon = null;
            eliminations++;
            events.add(RaceEventType.eliminated, victim.index, victim.x, victim.y);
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
            if (dx * dx + dy * dy < 30 * 30) {
              o.active = false;
              h.orbs++;
              events.add(RaceEventType.orbCollect, h.index, o.x, o.y);
              continue;
            }
          }
          if (h != null && o.y < h.y - 600) o.active = false; // missed
        }
      case RaceMode.targetRange:
        final h = human;
        if (h == null) break;
        for (final d in drones) {
          if (!d.alive || (d.y - h.y).abs() > 40) continue;
          if ((d.xAt(time) - h.x).abs() < DescentTuning.podRadius + 16) {
            d.alive = false;
            h.score = math.max(0, h.score - 50);
            _stun(h, 0.5);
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
