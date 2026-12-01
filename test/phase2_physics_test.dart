import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/core/utils/deterministic_rng.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';
import 'package:hadal/features/game/flame/components/bathysphere_pod.dart';

void main() {
  group('Phase 2 — BathyspherePod Physics & Determinism', () {
    test('DeterministicRng produces identical sequences for identical seeds', () {
      final rngA = DeterministicRng(208901);
      final rngB = DeterministicRng(208901);

      for (var i = 0; i < 20; i++) {
        expect(rngA.nextDouble(), rngB.nextDouble());
        expect(rngA.nextInt(1000), rngB.nextInt(1000));
      }
    });

    test('Dive Brake slows descent (0.62x) and Dive Boost accelerates (1.45x)',
        () async {
      final pod = BathyspherePod(
        hullStats: PodHullStats.vesperaDart,
        leftWallX: 26.0,
        rightWallX: 364.0,
      );
      await pod.onLoad();

      pod.update(0.016);
      final normalVy = pod.vy;
      expect(
        normalVy,
        closeTo(GameConstants.baseDescentSpeedPxPerSec, 2.0),
      );

      pod.isBraking = true;
      pod.update(0.016);
      expect(
        pod.vy,
        closeTo(normalVy * GameConstants.diveBrakeMultiplier, 3.0),
      );

      pod.isBraking = false;
      pod.isBoosting = true;
      pod.update(0.016);
      expect(
        pod.vy,
        closeTo(normalVy * GameConstants.diveBoostMultiplier, 3.0),
      );
    });

    test('Horizontal thrust banks pod and clamps within shaft walls', () async {
      final pod = BathyspherePod(
        hullStats: PodHullStats.vesperaDart,
        leftWallX: 26.0,
        rightWallX: 364.0,
      )..position.x = 195.0;
      await pod.onLoad();

      pod.horizontalInput = 1.0;
      for (var i = 0; i < 120; i++) {
        pod.update(0.016);
      }

      // Clamped at rightWallX - halfCoreWidth (364 - 13 = 351)
      expect(pod.position.x, lessThanOrEqualTo(351.0));
      expect(pod.angle.abs(), lessThanOrEqualTo(GameConstants.maxBankAngleRadians + 0.01));
    });
  });
}
