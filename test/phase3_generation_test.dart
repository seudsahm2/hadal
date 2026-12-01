import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/game/flame/generators/seeded_trench_generator.dart';
import 'package:hadal/features/game/flame/pooling/trench_component_pool.dart';

void main() {
  group('Phase 3 — Seeded Trench Generation & Object Pooling', () {
    test('Identical seeds produce identical obstacle layouts across 20 chunks', () {
      final genA = SeededTrenchGenerator(
        seed: 208901,
        leftWallX: 26.0,
        rightWallX: 364.0,
      );
      final genB = SeededTrenchGenerator(
        seed: 208901,
        leftWallX: 26.0,
        rightWallX: 364.0,
      );

      for (var c = 0; c < 20; c++) {
        final chunkA = genA.generateNextChunk();
        final chunkB = genB.generateNextChunk();
        expect(chunkA.length, chunkB.length);
        for (var i = 0; i < chunkA.length; i++) {
          expect(chunkA[i].x, chunkB[i].x);
          expect(chunkA[i].y, chunkB[i].y);
          expect(chunkA[i].width, chunkB[i].width);
          expect(chunkA[i].height, chunkB[i].height);
          expect(chunkA[i].isLeftAttached, chunkB[i].isLeftAttached);
        }
      }
    });

    test('Different seeds produce different obstacle layouts', () {
      final genA = SeededTrenchGenerator(
        seed: 208901,
        leftWallX: 26.0,
        rightWallX: 364.0,
      );
      final genB = SeededTrenchGenerator(
        seed: 999999,
        leftWallX: 26.0,
        rightWallX: 364.0,
      );

      final firstA = genA.generateNextChunk().first;
      final firstB = genB.generateNextChunk().first;
      expect(
        firstA.width != firstB.width || firstA.x != firstB.x,
        isTrue,
      );
    });

    test('Every generated chunk guarantees >= 2.2x podWidth navigable channel', () {
      final gen = SeededTrenchGenerator(
        seed: 424242,
        leftWallX: 26.0,
        rightWallX: 364.0,
      );
      const minRequiredGap =
          GameConstants.podVisualWidthPx *
          GameConstants.minNavigableChannelMultiplier;

      for (var c = 0; c < 100; c++) {
        final chunk = gen.generateNextChunk();
        for (final spec in chunk) {
          final gapLeft = spec.x - gen.leftWallX;
          final gapRight = gen.rightWallX - (spec.x + spec.width);
          final maxClearGap = gapLeft > gapRight ? gapLeft : gapRight;
          expect(maxClearGap, greaterThanOrEqualTo(minRequiredGap - 0.01));
        }
      }
    });

    test('TrenchComponentPool acquires and recycles without leaking capacity', () {
      final pool = TrenchComponentPool(initialCapacity: 6);
      expect(pool.totalCapacity, 6);
      expect(pool.availableCount, 6);

      final s1 = pool.acquire()
        ..configure(
          x: 26,
          y: 100,
          width: 80,
          height: 100,
          tipBias: 0.5,
          isLeftAttached: true,
        );
      final s2 = pool.acquire()
        ..configure(
          x: 26,
          y: 700,
          width: 80,
          height: 100,
          tipBias: 0.5,
          isLeftAttached: true,
        );

      expect(pool.activeCount, 2);
      expect(s1.inUse, isTrue);
      expect(s2.inUse, isTrue);

      // Recycle everything above Y = 300 (s1 bottom is 200 < 300, s2 bottom is 800 >= 300)
      pool.recycleAbove(300.0);
      expect(pool.activeCount, 1);
      expect(s1.inUse, isFalse);
      expect(s2.inUse, isTrue);
      expect(pool.totalCapacity, 6);
    });
  });
}
