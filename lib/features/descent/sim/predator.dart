import 'dart:math' as math;

import 'package:hadal/features/descent/sim/exact_math.dart' as exact;
import 'package:hadal/features/descent/sim/race_entities.dart';

/// What a bite does to the pilot it catches.
typedef PredatorBite = ({
  double stun,
  double hull,
  // Share of the forward speed that is left, and the sideways shove.
  double slow,
  double shove,
});

/// An animal that ambushes the whole pack. Each ocean brings its own.
///
/// The race asks every predator the same questions, in this order: is a pilot
/// within its warning range, does it snap at a pilot who passes, does that
/// snap catch, and does a shot hit its weak point. A new predator answers them
/// and moves in [advance]. It must use only the race clock and the racers it
/// is given, with angles from exact_math.dart, so that all phones agree.
abstract class Predator {
  Predator(this.y) : prevY = y;

  double y, prevY;

  /// Race time when the first pilot woke it, and the seconds since then.
  double wokeAt = double.infinity, age = 0;

  /// One bit per pilot: who was warned, and who has gone past.
  int warned = 0, passed = 0;

  /// Shots taken since it was last stunned.
  int hits = 0;
  double stunnedUntil = 0, strikeAt = -10;

  /// As pilots know it, for warnings on screen.
  String get name;

  /// In the water, seen by pilots and able to warn them.
  bool get active;

  /// Fully there. It neither bites nor takes hits before.
  bool get armed;

  /// Where its head is now, and the line that avoids it.
  double get eyeX;
  double get height;
  double get escapeX;

  /// The side it lunges from, -1 or 1. A bite shoves to the other one.
  double get side;

  PredatorBite get bite;
  int get hitsToStun => 3;
  double get stunSeconds => 4;
  int get stunReward => 50;

  /// Lumens for a pilot it struck at who flew clear.
  int get escapeReward => 25;

  /// How far ahead a pilot at this speed is warned.
  double warningRange(double speed);
  void advance(double now, double dt, Iterable<Racer> racers);

  /// Whether it strikes at a pilot who passes here, hit or miss.
  bool snapsAt(double x, double h);

  /// Whether the strike lands. [f] is how far into the tick they met.
  bool catches(double x, double h, double f);

  /// Whether this pilot has a clear shot at its weak point.
  bool canAim(Racer r, double time);

  /// Seconds until a shot fired now meets the weak point, and where.
  ({double flight, double x, double h}) meet(Shot shot);
  bool isHitBy(Shot shot, double time);

  void strike(double time);

  /// Counts a hit. True when it is the one that stuns.
  bool takeHit(double time) {
    if (++hits < hitsToStun) return false;
    hits = 0;
    stunnedUntil = time + stunSeconds;
    return true;
  }
}

/// The Crush-Jaw of Sunlit Shelf: one shared inbound swim per lap. The race
/// clock drives every movement. [station] is the furthest upstream reveal
/// point, [y] the moving bite plane.
class ReefDragon extends Predator {
  ReefDragon(
    this.station,
    this.side,
    this.midX,
    this.baseH, {
    required this.swimSpeed,
    required this.lane,
    required this.phase,
    required this.runLength,
  }) : super(station);

  @override
  final double side;
  final double station, midX, baseH, swimSpeed, lane, phase, runLength;
  double previousAge = 0;
  bool departed = false;
  static const strikeTime = .14;
  static const reach = 69.0;

  @override
  String get name => 'CRUSH-JAW';
  @override
  PredatorBite get bite => const (stun: .48, hull: 22, slow: .62, shove: 205);
  @override
  double warningRange(double speed) =>
      math.max(1150, (speed + swimSpeed) * 1.04);

  double xAt(double elapsed) =>
      midX + side * (lane + 24 * exact.sin(phase + elapsed * 3.1));
  double hAt(double elapsed) => baseH + 13 * exact.cos(phase + elapsed * 3.8);
  @override
  double get eyeX => xAt(age);
  @override
  double get height => hAt(age);
  @override
  double get escapeX => midX - side * 109;
  double get travel => station - y;
  double get fade =>
      math.min((runLength - travel) / 105, age / .18).clamp(0.0, 1.0);
  @override
  bool get active => wokeAt.isFinite && !departed;
  @override
  bool get armed => active && fade >= .5;

  @override
  void advance(double now, double dt, Iterable<Racer> racers) {
    prevY = y;
    previousAge = age;
    if (departed) return;
    if (!wokeAt.isFinite) {
      for (final r in racers) {
        if (!r.finished &&
            !r.eliminated &&
            r.y <= y &&
            y - r.y <= warningRange(r.vy)) {
          wokeAt = now;
          break;
        }
      }
      if (!wokeAt.isFinite) return;
    }
    age += dt;
    y -= swimSpeed * dt;
    if (travel >= runLength) departed = true;
  }

  /// How far the jaw is out, 0 to 1.
  double extension(double time) {
    if (!active) return 0;
    final u = ((time - wokeAt) / .46).clamp(0.0, 1.0);
    final clear = stunnedUntil - time;
    final retreat = math.min((4 - clear) * 4, clear * 2).clamp(0.0, 1.0);
    return (1 - (1 - u) * (1 - u) * (1 - u)) * (1 - retreat);
  }

  @override
  bool canAim(Racer r, double time) {
    final gap = y - r.y;
    return active &&
        gap > 115 &&
        gap < 780 &&
        time >= stunnedUntil &&
        extension(time) > .78 &&
        (r.x - eyeX).abs() < math.min(140, gap * .64) &&
        (r.h - height).abs() < 86;
  }

  @override
  ({double flight, double x, double h}) meet(Shot shot) {
    final flight = (y - shot.y) / (shot.vy + swimSpeed);
    return (flight: flight, x: xAt(age + flight), h: hAt(age + flight));
  }

  @override
  bool isHitBy(Shot shot, double time) =>
      (y - shot.y).abs() <= 35 &&
      extension(time) >= .5 &&
      (eyeX - shot.x).abs() <= 48 &&
      (shot.h - height).abs() <= 55;

  @override
  bool snapsAt(double x, double h) =>
      (x - eyeX).abs() <= 155 && (h - height).abs() <= 110;

  @override
  bool catches(double x, double h, double f) {
    final t = previousAge + (age - previousAge) * f;
    final dx = (x - xAt(t)) / reach, dz = (h - hAt(t)) / 68;
    return dx * dx + dz * dz <= 1;
  }

  @override
  void strike(double time) {
    if (time - strikeAt > strikeTime) strikeAt = time;
  }
}
