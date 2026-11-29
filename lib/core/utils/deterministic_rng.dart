import 'dart:math' as math;

/// Authoritative seeded PRNG wrapper (`HADAL Engineering Rules` §2.2).
///
/// Guarantees deterministic trench generation, hazard timing, and AI
/// behavior across local replays and 1v1 online duels.
class DeterministicRng {
  DeterministicRng(this.seed) : _random = math.Random(seed);

  final int seed;
  final math.Random _random;

  int nextInt(int max) => _random.nextInt(max);

  double nextDouble() => _random.nextDouble();

  bool nextBool() => _random.nextBool();

  double rangeDouble(double min, double max) {
    return min + (_random.nextDouble() * (max - min));
  }
}
