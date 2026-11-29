import 'dart:math' as math;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';
import 'package:hadal/features/game/flame/components/basalt_spire.dart';

typedef BasaltImpactCallback =
    void Function({
      required bool isHeadOn,
      required double impactX,
      required double impactY,
    });

/// Tether-Class Micro-Bathysphere player/rival pod (`42x76` visual, `26x56` hitbox).
///
/// Strictly follows `HADAL Engineering Rules` §1.1 (zero hot-loop allocations)
/// and `HADAL Creative, Numerical Balance & Data Contracts.md` §1.
class BathyspherePod extends PositionComponent with CollisionCallbacks {
  BathyspherePod({
    required this.hullStats,
    required this.leftWallX,
    required this.rightWallX,
    this.startDepthMeters = 1000.0,
    this.gravityDirection = 1.0,
    this.hullSprite,
    this.onBasaltImpact,
  }) : super(
         size: Vector2(
           GameConstants.podVisualWidthPx,
           GameConstants.podVisualHeightPx,
         ),
         anchor: Anchor.center,
         priority: 20,
       );

  final PodHullStats hullStats;
  double leftWallX;
  double rightWallX;
  final double startDepthMeters;
  Sprite? hullSprite;
  final BasaltImpactCallback? onBasaltImpact;

  /// `+1.0` downward descent; `-1.0` reserved for v3.0 Gravity Inversion Zones.
  double gravityDirection;

  // Physics & status timers
  double vx = 0.0;
  double vy = GameConstants.baseDescentSpeedPxPerSec;
  double horizontalInput = 0.0; // -1.0 .. +1.0
  bool isBraking = false;
  bool isBoosting = false;
  double depthMeters = 1000.0;
  double invulnerableTimer = 0.0;
  double knockbackTimer = 0.0;
  double jellySlowTimer = 0.0;
  double gyroScrambleTimer = 0.0;
  double empDisableTimer = 0.0;
  double _gyroDriftPhase = 0.0;
  bool isHalted = false;
  double _thrusterFlickerPhase = 0.0;

  bool get isSlowedByJelly => jellySlowTimer > 0.0;
  bool get isInvulnerable => invulnerableTimer > 0.0;
  bool get isGyroScrambled => gyroScrambleTimer > 0.0;
  bool get isEmpDisabled => empDisableTimer > 0.0;

  void haltOnBreach() {
    isHalted = true;
    vx = 0.0;
    vy = 0.0;
    horizontalInput = 0.0;
    isBraking = false;
    isBoosting = false;
  }

  // Pre-allocated Paints, Paths & RRects (Zero GC in update/render)
  final Paint _hullPaint = Paint()..color = HadalColors.foregroundBasalt;
  final Paint _hullHighlightPaint = Paint()..color = const Color(0xFF13202E);
  final Paint _rimPaint = Paint()
    ..color = HadalColors.basaltRimLight
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  final Paint _rivetPaint = Paint()..color = HadalColors.cockpitBezel;
  final Paint _lensPaint = Paint()..color = HadalColors.sonarSpecular;
  final Paint _bubblePaint = Paint();
  final Paint _spriteScreenPaint = Paint()..blendMode = BlendMode.screen;
  final Vector2 _spriteSize = Vector2(
    GameConstants.podVisualWidthPx,
    GameConstants.podVisualHeightPx,
  );

  final RRect _capsuleBody = RRect.fromRectAndRadius(
    const Rect.fromLTWH(5, 8, 32, 60),
    const Radius.circular(14),
  );
  final RRect _innerPlate = RRect.fromRectAndRadius(
    const Rect.fromLTWH(10, 16, 22, 38),
    const Radius.circular(8),
  );

  static const int _bubbleCount = 14;
  final List<_CavitationBubble> _bubbles = List<_CavitationBubble>.generate(
    _bubbleCount,
    (i) => _CavitationBubble(
      t: i / _bubbleCount,
      sideX: (i.isEven ? -4.5 : 4.5) + ((i % 3) - 1) * 2.2,
      radius: 1.3 + (i % 3) * 0.7,
    ),
    growable: false,
  );

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    depthMeters = startDepthMeters;

    // Forgiving Core Hitbox: 26x56 centered inside 42x76 visual hull.
    add(
      RectangleHitbox(
        size: Vector2(
          GameConstants.podHitboxWidthPx,
          GameConstants.podHitboxHeightPx,
        ),
        position: Vector2(
          (GameConstants.podVisualWidthPx - GameConstants.podHitboxWidthPx) / 2,
          (GameConstants.podVisualHeightPx - GameConstants.podHitboxHeightPx) /
              2,
        ),
      ),
    );
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (isHalted) {
      vx = 0.0;
      vy = 0.0;
      return;
    }
    final clampedDt = dt.clamp(0.0, GameConstants.maxPhysicsDtSeconds);
    _thrusterFlickerPhase += clampedDt * 24.0;
    final bubbleSpeed = isBoosting ? 2.4 : (isBraking ? 0.6 : 1.4);
    for (var i = 0; i < _bubbleCount; i++) {
      _bubbles[i].t = (_bubbles[i].t + clampedDt * bubbleSpeed) % 1.0;
    }
    if (invulnerableTimer > 0.0) {
      invulnerableTimer = (invulnerableTimer - clampedDt).clamp(0.0, 10.0);
    }
    if (knockbackTimer > 0.0) {
      knockbackTimer = (knockbackTimer - clampedDt).clamp(0.0, 10.0);
    }
    if (jellySlowTimer > 0.0) {
      jellySlowTimer = (jellySlowTimer - clampedDt).clamp(0.0, 10.0);
    }
    if (gyroScrambleTimer > 0.0) {
      gyroScrambleTimer = (gyroScrambleTimer - clampedDt).clamp(0.0, 10.0);
      _gyroDriftPhase += clampedDt * 5.0;
    }
    if (empDisableTimer > 0.0) {
      empDisableTimer = (empDisableTimer - clampedDt).clamp(0.0, 10.0);
      isBoosting = false;
    }

    // 1. Vertical descent speed scales with depth (260 -> 440 px/s at 11,000m)
    final depthRatio = ((depthMeters - 1000.0) / 10000.0).clamp(0.0, 1.0);
    final baseSpeed =
        GameConstants.baseDescentSpeedPxPerSec +
        (GameConstants.maxDescentSpeedPxPerSec -
                GameConstants.baseDescentSpeedPxPerSec) *
            depthRatio;

    double speedMultiplier = 1.0;
    if (isBraking) {
      speedMultiplier = GameConstants.diveBrakeMultiplier;
    } else if (isBoosting) {
      speedMultiplier = GameConstants.diveBoostMultiplier;
    }

    vy = baseSpeed * speedMultiplier * gravityDirection;
    position.y += vy * clampedDt;

    // 12 px == 1 meter of trench depth
    depthMeters += (vy.abs() * clampedDt) / 12.0;

    // 2. Horizontal thrust & frame-rate independent water drag
    final slowMultiplier = isSlowedByJelly
        ? (1.0 - GameConstants.jellySwarmSlowFactor)
        : 1.0;
    final maxSpeed =
        GameConstants.horizontalMaxThrustSpeedPxPerSec *
        hullStats.lateralThrustMultiplier *
        slowMultiplier;
    final accel =
        GameConstants.horizontalAccelerationPxPerSecSq *
        hullStats.lateralThrustMultiplier *
        slowMultiplier;

    final effectiveInput = isEmpDisabled
        ? 0.0
        : (isGyroScrambled ? -horizontalInput : horizontalInput);

    if (effectiveInput.abs() > 0.01 && knockbackTimer <= 0.0) {
      vx += effectiveInput.clamp(-1.0, 1.0) * accel * clampedDt;
    } else {
      final damping = math
          .pow(GameConstants.horizontalWaterDamping, clampedDt * 60.0)
          .toDouble();
      vx *= damping;
      if (vx.abs() < 2.0) vx = 0.0;
    }

    // Gyro Scramble adds ±45 px/s sinusoidal drift (50% reduced when input == 0)
    final driftPxPerSec = isGyroScrambled
        ? math.sin(_gyroDriftPhase) *
              45.0 *
              (horizontalInput.abs() < 0.05 ? 0.5 : 1.0)
        : 0.0;

    vx = vx.clamp(-maxSpeed, maxSpeed);
    position.x += (vx + driftPxPerSec) * clampedDt;

    // 3. Clamp inside trench shaft walls with subtle bounce
    const halfCoreWidth = GameConstants.podHitboxWidthPx * 0.5;
    final minX = leftWallX + halfCoreWidth;
    final maxX = rightWallX - halfCoreWidth;
    if (position.x < minX) {
      position.x = minX;
      if (vx < 0) vx = -vx * 0.25;
    } else if (position.x > maxX) {
      position.x = maxX;
      if (vx > 0) vx = -vx * 0.25;
    }

    // 4. Bank angle ±24° proportional to horizontal velocity
    final targetAngle =
        -(vx / (maxSpeed > 0 ? maxSpeed : 1.0)) *
        GameConstants.maxBankAngleRadians;
    angle = targetAngle;
  }

  void applyJellySlow() {
    jellySlowTimer = GameConstants.jellySwarmSlowDurationSec;
  }

  void clearJellySlow() {
    jellySlowTimer = 0.0;
  }

  void applyGyroScramble({double durationSec = 3.5}) {
    gyroScrambleTimer = durationSec;
  }

  void applyEmpDisable() {
    empDisableTimer = GameConstants.empThrusterDisableSec;
    isBoosting = false;
  }

  @override
  void onCollisionStart(
    Set<Vector2> intersectionPoints,
    PositionComponent other,
  ) {
    super.onCollisionStart(intersectionPoints, other);
    if (other is BasaltSpire && invulnerableTimer <= 0.0) {
      // Distinguish head-on nose impact vs glancing side scrape
      final spireTopY = other.position.y;
      final podBottomY = position.y + GameConstants.podHitboxHeightPx * 0.5;
      final isHeadOn =
          (podBottomY - spireTopY) < 20.0 &&
          position.x >= other.position.x - 4.0 &&
          position.x <= other.position.x + other.size.x + 4.0;

      invulnerableTimer = GameConstants.basaltScrapeIFramesSec;
      knockbackTimer = GameConstants.basaltScrapeKnockbackSec;

      final spireCenterX = other.position.x + other.size.x * 0.5;
      final pushDir = position.x >= spireCenterX ? 1.0 : -1.0;
      vx = pushDir * 240.0;

      onBasaltImpact?.call(
        isHeadOn: isHeadOn,
        impactX: position.x,
        impactY: position.y,
      );
    }
  }

  @override
  void render(Canvas canvas) {
    // Brief i-frame blink after rock impact
    if (invulnerableTimer > 0.0 && ((invulnerableTimer * 20).floor().isEven)) {
      return;
    }
    super.render(canvas);

    // 1. Pooled rising cavitation micro-bubbles from rear thruster
    final maxRise = isBoosting ? 34.0 : (isBraking ? 10.0 : 22.0);
    final baseColor = isBoosting
        ? HadalColors.sonarSpecular
        : HadalColors.textPrimary;
    for (var i = 0; i < _bubbleCount; i++) {
      final b = _bubbles[i];
      final progress = b.t;
      final bx =
          (GameConstants.podVisualWidthPx * 0.5) +
          b.sideX +
          math.sin(_thrusterFlickerPhase * 0.4 + i) * 2.0;
      final by = 8.0 - progress * maxRise;
      final alpha = (1.0 - progress).clamp(0.0, 1.0) * 0.65;
      _bubblePaint.color = baseColor.withValues(alpha: alpha);
      canvas.drawCircle(
        Offset(bx, by),
        b.radius * (1.0 - progress * 0.35),
        _bubblePaint,
      );
    }

    // 2. Riveted dark-titanium bathysphere sprite (BlendMode.screen) or vector fallback
    final sprite = hullSprite;
    if (sprite != null) {
      sprite.render(
        canvas,
        size: _spriteSize,
        overridePaint: _spriteScreenPaint,
      );
    } else {
      canvas.drawRRect(_capsuleBody, _hullPaint);
      canvas.drawRRect(_innerPlate, _hullHighlightPaint);
      canvas.drawRRect(_capsuleBody, _rimPaint);

      // Side rivets
      canvas.drawCircle(const Offset(11, 22), 1.3, _rivetPaint);
      canvas.drawCircle(const Offset(31, 22), 1.3, _rivetPaint);
      canvas.drawCircle(const Offset(11, 48), 1.3, _rivetPaint);
      canvas.drawCircle(const Offset(31, 48), 1.3, _rivetPaint);

      // Forward floodlight lens
      canvas.drawCircle(const Offset(21, 65), 4.0, _lensPaint);
    }
  }
}

class _CavitationBubble {
  _CavitationBubble({
    required this.t,
    required this.sideX,
    required this.radius,
  });

  double t;
  final double sideX;
  final double radius;
}
