import 'dart:math' as math;

import 'package:hadal/features/descent/sim/descent_rng.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/trench_track.dart';

/// Echo AI (HADAL v2 §2.7). Tier 1 = rookie echo, 3 = ace echo.
/// Fully deterministic: uses its own seeded [DescentRng].
class BotPilot {
  BotPilot(this.racer, this.tier, int seed) : _rng = DescentRng(seed);

  final Racer racer;
  final int tier;
  final DescentRng _rng;

  double _thinkTimer = 0;
  double _targetX = TrenchTrack.center;
  double _itemHold = 0;
  double _specialHold = 0;
  double _noise = 0;
  final Map<int, int> _islandChoice = {};

  double get _lookahead => const [200.0, 280.0, 360.0][tier - 1];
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
    // PD steering toward the planned line.
    final err = _targetX - r.x;
    r.steer = ((err * 0.022 - r.vx * 0.0032) * _steerGain).clamp(-1.0, 1.0);
  }

  void _plan(RaceSim sim) {
    final r = racer;
    final track = sim.track;
    const rad = DescentTuning.podRadius;
    final ys = r.y + _lookahead;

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
        if (gap > 30 && gap < 280 && o.x > lo + 20 && o.x < hi - 20) {
          target = o.x;
          break;
        }
      }
    }

    // Target Range: line up on the next live drone-mine.
    if (sim.mode == RaceMode.targetRange) {
      for (final d in sim.drones) {
        if (!d.alive || d.y < r.y + 80 || d.y > r.y + _lookahead * 1.6) continue;
        final eta = (d.y - r.y) / math.max(r.vy + DescentTuning.torpedoSpeed, 300);
        target = d.xAt(sim.time + eta);
        break;
      }
    }
    // Echo Trail: chase the orb line.
    if (sim.mode == RaceMode.echoTrail) {
      for (final o in sim.orbs) {
        if (!o.active || o.y < r.y + 20 || o.y > r.y + _lookahead) continue;
        target = o.x;
        break;
      }
    }

    // Lean toward crystals when hunting grazes.
    if (_rng.chance(_grazeSeek * 0.5)) {
      final start = track.firstCrystalFrom(r.y + 60);
      for (var i = start; i < track.crystals.length; i++) {
        final c = track.crystals[i];
        if (c.y > r.y + _lookahead) break;
        if (c.tipX > lo && c.tipX < hi) {
          target = c.tipX + c.dir * (rad + 14);
          break;
        }
      }
    }

    // Obstacle avoidance (a few relaxation passes).
    for (var pass = 0; pass < 3; pass++) {
      var moved = false;
      double clearOf(double ox, double oy, double or) {
        if (oy < r.y - 10 || oy > r.y + _lookahead) return target;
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
        if (j.y < r.y - 20 || j.y > r.y + _lookahead) continue;
        apply(j.xAt(sim.time), j.y, DescentTuning.jellyRadius + j.amp * 0.4);
      }
      for (final p in track.patrols) {
        if (p.y < r.y - 30 || p.y > r.y + _lookahead) continue;
        // Predict where the creature will be when we reach its depth.
        final eta = ((p.y - r.y) / math.max(r.vy, 200)).clamp(0.0, 1.5);
        apply(p.xAt(sim.time + eta), p.y, p.halfLength + p.radius * 0.6);
      }
      if (tier >= 2) {
        for (final c in sim.spores) {
          if (c.active) apply(c.x, c.y, c.radius * 0.7);
        }
      }
      for (final v in track.vents) {
        if (v.y < r.y || v.y > r.y + _lookahead) continue;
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
        final y = r.y + 120;
        if (y < c.y0 || y > c.y1) continue;
        final cx = c.xAt(y);
        if (cx > lo + 20 && cx < hi - 20 && (cx - target).abs() < 90) target = cx;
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

    // Boost when the line ahead is clear.
    final threshold = const [3.0, 2.0, 1.0][tier - 1];
    if (r.boostMeter >= threshold && !r.boosting && !r.stunned) {
      var clear = true;
      final ps = sim.track.firstPillarFrom(r.y);
      for (var i = ps; i < sim.track.pillars.length; i++) {
        final p = sim.track.pillars[i];
        if (p.y > r.y + 320) break;
        if ((p.x - r.x).abs() < p.r + 40) clear = false;
      }
      if (clear && _rng.chance(const [0.3, 0.5, 0.8][tier - 1])) {
        r.boostPressed = true;
      }
    }

    if (r.specialReady && !r.stunned) {
      _specialHold += _thinkInterval;
      var near = false;
      for (final o in sim.racers) {
        if (identical(o, r) || o.finished || o.eliminated) continue;
        final dx = o.x - r.x;
        final dy = o.y - r.y;
        if (dx * dx + dy * dy < 240 * 240) near = true;
      }
      if (near || _specialHold > 4) {
        r.specialPressed = true;
        _specialHold = 0;
      }
    }

    final w = r.weapon;
    if (w == null) {
      _itemHold = 0;
      return;
    }
    _itemHold += _thinkInterval;
    if (_itemHold < _itemDelay) return;
    if (_wantsToFire(sim, w) || _itemHold > 7) r.itemPressed = true;
  }

  /// Fire only when this weapon's geometry can actually connect.
  bool _wantsToFire(RaceSim sim, WeaponType w) {
    final r = racer;
    if (sim.mode == RaceMode.targetRange) {
      for (final d in sim.drones) {
        if (!d.alive || d.y < r.y + 60 || d.y > r.y + 480) continue;
        final eta = (d.y - r.y) / math.max(r.vy + DescentTuning.torpedoSpeed, 300);
        if ((d.xAt(sim.time + eta) - (r.x + r.noseX * (d.y - r.y))).abs() < 16) return true;
      }
      return false;
    }
    for (final o in sim.racers) {
      if (identical(o, r) || o.finished) continue;
      final ahead = o.y - r.y; // > 0: rival is deeper (ahead)
      final dx = (o.x - r.x).abs();
      final dist = math.sqrt(ahead * ahead + dx * dx);
      switch (w) {
        case WeaponType.cavitationTorpedo:
          if (ahead > 60 && ahead < 600 && dx < 18 + ahead * 0.04) return true;
        case WeaponType.abyssalRailLance:
          if (ahead > 40 && ahead < 900 && dx < 20) return true;
        case WeaponType.vortexTowHarpoon:
          if (ahead > 50 && ahead < 400 && dx < 22) return true;
        case WeaponType.depthChargeFusion:
          // Never point-blank: the splash would catch us too.
          if (ahead > 160 && ahead < 520 && dx < 40) return true;
        case WeaponType.bioluminescentSwarm:
          if (ahead > 60 && ahead < 450 && dx < 140 && !o.inKelp) return true;
        case WeaponType.trenchBouncerFlak:
          if (ahead > 60 && ahead < 500) return true;
        case WeaponType.hydroShockNova:
          if (dist < DescentTuning.novaRadius - 10) return true;
        case WeaponType.cryoWakeCutter:
          if (ahead.abs() < DescentTuning.cutterHalfHeight - 6 && dx < 220) return true;
      }
    }
    return false;
  }
}
