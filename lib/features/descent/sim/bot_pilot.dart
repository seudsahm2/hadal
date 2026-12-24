import 'dart:math' as math;

import 'package:hadal/features/descent/sim/descent_rng.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/exact_math.dart' as exact;
import 'package:hadal/features/descent/sim/ocean_course.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/trench_track.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

/// Echo AI (HADAL v2 §2.7). Tier 1 = rookie echo, 3 = ace echo.
/// Fully deterministic: uses its own seeded [DescentRng].
class BotPilot {
  BotPilot(this.racer, this.tier, int seed) : _rng = DescentRng(seed);

  final Racer racer;
  final int tier;
  final DescentRng _rng;

  double _thinkTimer = 0;
  double _targetX = TrenchTrack.center;
  double _targetH = DescentTuning.cruiseAltitude;
  bool _knife = false;
  double _itemHold = 0;
  double _specialHold = 0;
  double _noise = 0;
  // Racing line velocity at the aim point (feed-forward), 0 off pieces.
  double _lineVx = 0, _lineVh = 0;
  final Map<int, int> _islandChoice = {};

  double get _lookahead => const [420.0, 560.0, 700.0][tier - 1];
  double get _thinkInterval => const [0.15, 0.09, 0.05][tier - 1];
  double get _noiseAmp => const [26.0, 14.0, 5.0][tier - 1];
  double get _grazeSeek => const [0.15, 0.5, 0.85][tier - 1];
  double get _itemDelay => const [2.4, 1.4, 0.7][tier - 1];
  double get _steerGain => const [0.75, 0.9, 1.0][tier - 1];

  bool _launchDecided = false;

  void countdownThink(RaceSim sim) {
    if (_launchDecided) return;
    if (sim.countdown <= DescentTuning.launchWindowSeconds * 0.6) {
      _launchDecided = true;
      if (_rng.chance(const [0.25, 0.55, 0.85][tier - 1])) {
        racer.boostPressed = true;
      }
    }
  }

  void think(RaceSim sim) {
    final r = racer;
    _thinkTimer -= RaceSim.dt;
    if (_thinkTimer <= 0) {
      _thinkTimer = _thinkInterval;
      _plan(sim);
      _decideActions(sim);
    }
    // PD steering toward the planned line (lateral and vertical).
    var err = _targetX - r.x;
    // Sonar Disruptor: a scrambled bot loses its line and weaves.
    if (r.disrupted) err += exact.sin(sim.time * 6.5 + r.index * 2.1) * 90;
    // Damp against the line's own motion (feed-forward), not against zero:
    // on a slalom line plain damping trailed it into the spires.
    r.steer = ((err * 0.022 - (r.vx - _lineVx) * 0.0032) * _steerGain).clamp(-1.0, 1.0);
    final eh = _targetH - r.h;
    r.climb = ((eh * 0.024 - (r.vh - _lineVh) * 0.0036) * _steerGain).clamp(-1.0, 1.0);
    r.knifeHeld = _knife;
  }

  /// The Shelf's pods sit beside the racing line, so an unarmed rival has to
  /// steer for one. Rookies let two in three go by.
  bool _seekPod(RaceSim sim, double ly) {
    final r = racer, track = sim.track;
    CacheSpot? best;
    var nearest = double.infinity;
    for (var i = 0; i < track.caches.length; i++) {
      final c = track.caches[i];
      final gap = c.y - ly;
      if (gap < 30) continue;
      if (gap > math.max(_lookahead, r.vy * .85)) break;
      if (c.cooldown > gap / math.max(r.vy, 300)) continue;
      if (tier == 1 && (i ~/ 2 + r.index) % 3 != 0) continue;
      final dx = (c.x - r.x).abs();
      // Skip a pod that would need a harder turn than the hull can make.
      if (dx > 40 + gap * .38) continue;
      final cost = dx + gap * .25;
      if (cost < nearest) {
        nearest = cost;
        best = c;
      }
    }
    if (best == null) return false;
    _targetX = best.x;
    _targetH = best.h;
    _lineVx = _lineVh = 0;
    return true;
  }

  void _plan(RaceSim sim) {
    final r = racer;
    final track = sim.track;
    const rad = DescentTuning.podRadius;
    final ys = r.y + _lookahead;
    final ly = track.local(r.y);
    _knife = false;

    // React only after the shared warning. Higher tiers commit sooner.
    for (final jaw in sim.predators) {
      final gap = jaw.y - r.y;
      if (!jaw.active || gap < 0 || sim.time < jaw.stunnedUntil ||
          gap > jaw.warningRange(r.vy) * (.22 + .15 * tier)) {
        continue;
      }
      _targetX = jaw.escapeX + (r.index % 3 - 1)*8;
      _lineVx = _lineVh = 0;
      _targetH = track.lineHAt(jaw.y);
      return;
    }
    // Inside a designer set piece: fly the precomputed 3D racing line.
    final course = track.course;
    // Rivals split across both routes. An Echo leader must stay on the
    // player's side, or its orb trail runs down the lane nobody is in.
    final mirrored = r.index.isOdd && sim.mode != RaceMode.echoTrail;
    // Pods near a passage were placed inside its opening, so a pod line is
    // also a safe line through.
    if (course.id == OceanId.sunlitShelf &&
        sim.mode != RaceMode.echoTrail &&
        r.item == null &&
        _seekPod(sim, ly)) {
      return;
    }
    // Commit to the gap early, then hold the line until the tail clears it.
    for(final p in track.passages) {
      if(p.y < ly-p.depth-20) continue;
      if(p.y > ly+math.max(840.0,r.vy*.86)) break;
      final side=mirrored ? 1.0 : -1.0;
      _targetX=p.x+side*(p.split ? p.half+72 : 26)+_noise*.3;
      _targetH=math.min(track.lineHAt(p.y),p.top>0?p.top-70:200);
      _lineVx=0;
      _lineVh=0;
      return;
    }
    final aim = r.y + _lookahead * 0.28;
    if (course.pieceAt(r.y) != null || course.pieceAt(aim) != null) {
      final wobble = _noiseAmp * 0.6;
      if (_rng.chance(0.2)) _noise = _rng.range(-1, 1) * wobble;
      _targetX = track.lineXAt(aim) + _noise;
      _targetH = track.lineHAt(aim) + _noise * 0.5;
      // (A human hull already gets this from the pilot assist.)
      final ff = r.isHuman ? 0.0 : r.vy / 80;
      _lineVx = (track.lineXAt(aim + 40) - track.lineXAt(aim - 40)) * ff;
      _lineVh = (track.lineHAt(aim + 40) - track.lineHAt(aim - 40)) * ff;
      // Commit to a flank before the split. The two lines have the same
      // clearance and converge again before the dragon ambush.
      if (course.id == OceanId.sunlitShelf && (ly-TrenchTrack.forkY).abs()<1520 && mirrored) {
        _targetX=2*TrenchTrack.center-_targetX;
        _lineVx= -_lineVx;
      }
      for (final g in track.rings) {
        if (g.y < ly + 40) continue;
        if (g.y > ly + _lookahead) break;
        if (_rng.chance(course.id==OceanId.sunlitShelf && tier==1 ? .42 : _grazeSeek)) {
          _targetX = g.x;
          _targetH = g.h;
        }
        break;
      }
      return;
    }
    _targetH = track.lineHAt(aim);
    _lineVx = 0;
    _lineVh = 0;

    var lo = track.leftAt(ys);
    var hi = track.rightAt(ys);
    // Narrowest point of the walls between here and the lookahead.
    for (var k = 1; k <= 3; k++) {
      final y = r.y + _lookahead * k / 3;
      lo = math.max(lo, track.leftAt(y));
      hi = math.min(hi, track.rightAt(y));
    }

    // Choose a channel around an island.
    for (var i = 0; i < track.islands.length; i++) {
      final isl = track.islands[i];
      if (isl.y1 < r.y - 40 || isl.y0 > r.y + _lookahead + 120) continue;
      final side = _islandChoice.putIfAbsent(i, () {
        final narrow = isl.cx > TrenchTrack.center ? 1 : -1;
        return _rng.chance(_grazeSeek) ? narrow : -narrow;
      });
      final half = isl.maxHalf + 6;
      if (side < 0) {
        hi = math.min(hi, isl.cx - half);
      } else {
        lo = math.max(lo, isl.cx + half);
      }
    }

    var target = (lo + hi) / 2;

    // Seek a draft on a rival just ahead.
    if (tier >= 2) {
      for (final o in sim.racers) {
        if (identical(o, r) || o.finished) continue;
        final gap = o.y - r.y;
        if (gap > 60 && gap < 420 && o.x > lo + 20 && o.x < hi - 20) {
          target = o.x;
          _targetH = o.h;
          break;
        }
      }
    }

    // Target Range: line up on the next live drone-mine.
    if (sim.mode == RaceMode.targetRange) {
      for (final d in sim.drones) {
        if (!d.alive || d.y < r.y + 80 || d.y > r.y + _lookahead * 1.6) {
          continue;
        }
        final eta =
            (d.y - r.y) / math.max(r.vy + DescentTuning.torpedoSpeed, 300);
        target = d.xAt(sim.time + eta);
        _targetH = d.h;
        break;
      }
    }
    // Echo Trail: chase the orb line.
    if (sim.mode == RaceMode.echoTrail) {
      for (final o in sim.orbs) {
        if (!o.active || o.y < r.y + 20 || o.y > r.y + _lookahead) continue;
        target = o.x;
        _targetH = o.h;
        break;
      }
    }

    // Lean toward crystals when hunting grazes.
    if (_rng.chance(_grazeSeek * 0.5)) {
      final start = track.firstCrystalFrom(r.y + 60);
      for (var i = start; i < track.crystals.length; i++) {
        final c = track.crystals[i];
        if (c.y > ly + _lookahead) break;
        if (c.tipX > lo && c.tipX < hi) {
          target = c.tipX + c.dir * (rad + 14);
          _targetH = c.h + 24;
          break;
        }
      }
    }

    // Fly under rock arches (centre of the opening) for their boost;
    // otherwise keep well clear of the legs.
    for (final g in track.rings) {
      if (g.y < ly + 30) continue;
      if (g.y > ly + _lookahead) break;
      if (_rng.chance(0.35 + _grazeSeek * 0.6)) {
        target = g.x;
        _targetH = math.min(_targetH, g.h + g.radius * 0.2);
      } else if ((target - g.x).abs() < g.radius + BoostRing.thick + rad + 20) {
        target = g.x + (target >= g.x ? 1 : -1) * (g.radius + BoostRing.thick + rad + 30);
      }
      break;
    }
    if (r.item == null) {
      for (final c in track.caches) {
        if (c.y < ly + 40 || c.y > ly + _lookahead || c.cooldown > 0) continue;
        if ((c.x - target).abs() < 120) _targetH = c.h;
        break;
      }
    }
    // Knife-edge slits: aces thread them, others go around the plates.
    for (final g in track.gates) {
      if (g.y < ly - 20) continue;
      if (g.y > ly + _lookahead) break;
      final thread = tier == 3 || (tier == 2 && _rng.chance(0.35));
      if (thread && (g.x - r.x).abs() < 110) {
        target = g.x;
        _targetH = (g.h0 + g.h1) / 2;
        if (g.y - ly < 260) _knife = true;
      } else {
        final edge = g.gapHalf + g.plateHalf + rad + 70;
        final roomL = (g.x - edge) - (track.leftAt(g.y) + rad);
        final roomR = (track.rightAt(g.y) - rad) - (g.x + edge);
        final goLeft = roomL > 20 && (roomR <= 20 || (r.x < g.x ? roomL > -40 : roomL > roomR + 60));
        target = goLeft ? math.min(target, g.x - edge) : math.max(target, g.x + edge);
      }
      break;
    }
    // Vents blast along the floor: climb over them.
    for (final v in track.vents) {
      if (v.y < ly || v.y > ly + _lookahead) continue;
      _targetH = math.max(_targetH, 150);
    }
    // Eels hug the floor, stingrays cruise mid-water: pass on the other level.
    for (final p in track.patrols) {
      if (p.y < ly - 30 || p.y > ly + _lookahead) continue;
      _targetH = p.h < 100 ? math.max(_targetH, p.h + 90) : math.min(_targetH, math.max(40, p.h - 90));
    }

    // Obstacle avoidance (a few relaxation passes).
    for (var pass = 0; pass < 3; pass++) {
      var moved = false;
      double clearOf(double ox, double oy, double or) {
        if (oy < ly - 10 || oy > ly + _lookahead) return target;
        final need = or + rad + 14;
        if ((ox - target).abs() >= need) return target;
        final a = ox - need;
        final b = ox + need;
        final aOk = a > lo + rad;
        final bOk = b < hi - rad;
        if (aOk && (!bOk || (a - r.x).abs() < (b - r.x).abs())) return a;
        if (bOk) return b;
        return target;
      }

      void apply(double ox, double oy, double or) {
        final t = clearOf(ox, oy, or);
        if (t != target) {
          target = t;
          moved = true;
        }
      }

      final ps = track.firstPillarFrom(r.y - 10);
      for (var i = ps; i < track.pillars.length; i++) {
        final p = track.pillars[i];
        if (p.y > r.y + _lookahead) break;
        apply(p.x, p.y, p.r);
      }
      for (final j in track.jellies) {
        if (j.y < ly - 20 || j.y > ly + _lookahead) continue;
        if ((j.hAt(sim.time) - _targetH).abs() > 70) continue;
        apply(j.xAt(sim.time), j.y, DescentTuning.jellyRadius + j.amp * 0.4);
      }
      for (final p in track.patrols) {
        if (p.y < ly - 30 || p.y > ly + _lookahead) continue;
        if ((p.h - _targetH).abs() > 70) continue;
        // Predict where the creature will be when we reach its depth.
        final eta = ((p.y - ly) / math.max(r.vy, 400)).clamp(0.0, 1.5);
        apply(p.xAt(sim.time + eta), p.y, p.halfLength + p.radius * 0.6);
      }
      if (tier >= 2) {
        for (final c in sim.spores) {
          if (c.active) apply(c.x, c.y, c.radius * 0.7);
        }
      }
      for (final v in track.vents) {
        if (v.y < ly || v.y > ly + _lookahead) continue;
        if (_targetH > 120) continue;
        if (tier >= 2 || v.isJetting(sim.time) || v.isWarning(sim.time)) {
          final wall = v.side < 0 ? track.leftAt(v.y) : track.rightAt(v.y);
          final ox = wall - v.side * DescentTuning.ventReach * 0.5;
          apply(ox, v.y, DescentTuning.ventReach * 0.5);
        }
      }
      if (!moved) break;
    }

    // Ride a siphonophore current when one runs through our line.
    if (tier >= 2) {
      for (final c in track.currents) {
        final y = ly + 200;
        if (y < c.y0 || y > c.y1) continue;
        final cx = c.xAt(y);
        if (cx > lo + 20 && cx < hi - 20 && (cx - target).abs() < 90) {
          target = cx;
          _targetH = c.hAt(y);
        }
      }
    }

    // Blinded by spores: steering gets sloppy.
    final noiseAmp = r.sporeTimer > 0 ? _noiseAmp + 30 : _noiseAmp;
    if (_rng.chance(0.25)) _noise = _rng.range(-1, 1) * noiseAmp;
    if (hi - lo < 2 * rad + 12) {
      _targetX = (lo + hi) / 2;
    } else {
      _targetX = (target + _noise).clamp(lo + rad + 6, hi - rad - 6);
    }
  }

  void _decideActions(RaceSim sim) {
    final r = racer;
    if (r.finished) return;

    if (tier >= 2 && r.rollCooldown <= 0) {
      for (final s in sim.shots) {
        if (!s.active || s.owner == r.index) continue;
        final dy = r.y - s.y;
        if (dy > 0 && dy < 260 && (s.x - r.x).abs() < 50 && (s.h - r.h).abs() < 40) {
          if (_rng.chance(tier == 3 ? 0.7 : 0.35)) r.rollPressed = true;
          break;
        }
      }
    }

    // Boost when the line ahead is clear.
    final threshold = const [3.0, 2.0, 1.0][tier - 1];
    if (r.boostMeter >= threshold && !r.boosting && !r.stunned) {
      var clear = true;
      final ps = sim.track.firstPillarFrom(r.y);
      for (var i = ps; i < sim.track.pillars.length; i++) {
        final p = sim.track.pillars[i];
        if (p.y > r.y + 640) break;
        if ((p.x - r.x).abs() < p.r + 40) clear = false;
      }
      if (clear && _rng.chance(const [0.3, 0.5, 0.8][tier - 1])) {
        r.boostPressed = true;
      }
    }

    if (r.specialReady && !r.stunned) {
      _specialHold += _thinkInterval;
      if (_specialMoment(sim, r) || _specialHold > 6) {
        r.specialPressed = true;
        _specialHold = 0;
      }
    }

    final w = r.item;
    if (w == null) {
      _itemHold = 0;
      return;
    }
    _itemHold += _thinkInterval;
    if (_itemHold < _itemDelay) return;
    // A shield is worth holding for a threat; everything else gets used.
    final giveUp = w == PowerUp.forceAegis ? 14 : 7;
    if (_wantsToFire(sim, w) || _itemHold > giveUp) r.itemPressed = true;
  }

  /// Use a power-up only when its geometry or situation pays off.
  bool _wantsToFire(RaceSim sim, PowerUp w) {
    final r = racer;
    if (sim.mode == RaceMode.targetRange) {
      for (final d in sim.drones) {
        if (!d.alive || d.y < r.y + 80 || d.y > r.y + 900) continue;
        final eta = (d.y - r.y) / math.max(r.vy + PowerUpTuning.tridentSpeed, 300);
        if ((d.xAt(sim.time + eta) - (r.x + r.noseX * (d.y - r.y))).abs() < 24) {
          return true;
        }
      }
      return false;
    }
    switch (w) {
      case PowerUp.slipwarpSurge:
        return !r.inKelp; // a catch-up tool: use it on open water
      case PowerUp.forceAegis:
        for (final sh in sim.shots) {
          if (!sh.active || sh.owner == r.index) continue;
          final dx = sh.x - r.x, dy = sh.y - r.y;
          if (dx * dx + dy * dy < 520 * 520) return true;
        }
      default:
        break;
    }
    for (final o in sim.racers) {
      if (identical(o, r) || o.finished || o.eliminated) continue;
      final ahead = o.y - r.y; // > 0: rival is deeper (ahead)
      final dx = (o.x - r.x).abs();
      final dh = (o.h - r.h).abs();
      final dist = math.sqrt(ahead * ahead + dx * dx);
      switch (w) {
        case PowerUp.apexTrident:
          if (ahead > 80 && ahead < 1150 && dx < 26 + ahead * 0.09 && dh < 30) return true;
        case PowerUp.stingerSwarm:
          if (ahead > 80 && ahead < 1200 && dx < 180 && !o.inKelp && o.cloakTimer <= 0) return true;
        case PowerUp.helixNova:
          if (dist < PowerUpTuning.novaRadius - 30) return true;
        case PowerUp.forceAegis:
          if (ahead < 0 && ahead > -380 && dx < 160) return true; // someone on our tail
        case PowerUp.anchorVortex:
          if (ahead < -60 && ahead > -520 && dx < 140) return true;
        case PowerUp.sonarDisruptor:
          if (ahead > 60 && ahead < PowerUpTuning.disruptRange && o.cloakTimer <= 0) return true;
        case PowerUp.pulsenetHook:
          if (ahead > 60 && ahead < 800 && dx < 90 && dh < 40 && o.cloakTimer <= 0) return true;
        case PowerUp.slipwarpSurge:
          break;
      }
    }
    return false;
  }

  /// When this hull's special pays off: forward weapons need a rival ahead,
  /// the flak curtain a tailgater, area pulses someone close, the ghost
  /// incoming fire, the warp open water.
  bool _specialMoment(RaceSim sim, Racer r) {
    var ahead = double.infinity, behind = double.infinity, close = double.infinity;
    var aheadLat = 0.0;
    for (final o in sim.racers) {
      if (identical(o, r) || o.finished || o.eliminated) continue;
      final dy = o.y - r.y;
      final dx = o.x - r.x;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d < close) close = d;
      if (dy > 0 && dy < ahead && o.cloakTimer <= 0) {
        ahead = dy;
        aheadLat = dx.abs();
      }
      if (dy < 0 && -dy < behind) behind = -dy;
    }
    switch (r.shipSpecial) {
      case ShipSpecial.magWinch:
        return ahead < AbilityTuning.winchRange * 0.8 && aheadLat < 160;
      case ShipSpecial.sonarConcussion:
        return ahead < AbilityTuning.concussionRange * 0.85 &&
            aheadLat < AbilityTuning.concussionHalfWidth + ahead * 0.25;
      case ShipSpecial.shkvalSalvo:
        return ahead < AbilityTuning.salvoRange * 0.7;
      case ShipSpecial.flakCurtain:
        return behind < 520;
      case ShipSpecial.empMaelstrom:
        return close < AbilityTuning.empRadius * 0.85;
      case ShipSpecial.vortexCharge:
        return close < 260 || ahead < 420;
      case ShipSpecial.acousticGhost:
        for (final sh in sim.shots) {
          if (!sh.active || sh.owner == r.index) continue;
          final dx = sh.x - r.x, dy = sh.y - r.y;
          if (dx * dx + dy * dy < 500 * 500) return true;
        }
        return behind < 300;
      case ShipSpecial.zeroDragWarp:
        return !r.inKelp && _specialHold > 1.5;
    }
  }
}
