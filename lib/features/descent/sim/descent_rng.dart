/// Portable xorshift32 PRNG.
///
/// Uses only 32-bit shifts/xors so the exact same sequence can be reproduced on
/// any Dart platform and in the TypeScript server verifier (HADAL v2 §7).
class DescentRng {
  DescentRng(int seed) : _s = (seed ^ 0x9E3779B9) & 0xFFFFFFFF {
    if (_s == 0) _s = 0x6D2B79F5;
    for (var i = 0; i < 8; i++) {
      nextU32();
    }
  }

  int _s;

  int nextU32() {
    var x = _s;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    _s = x & 0xFFFFFFFF;
    return _s;
  }

  /// Uniform in `[0, 1)`.
  double next() => nextU32() / 4294967296.0;

  double range(double min, double max) => min + (max - min) * next();

  int nextInt(int max) => nextU32() % max;

  bool chance(double p) => next() < p;

  /// `+1` or `-1`.
  int sign() => (nextU32() & 1) == 0 ? -1 : 1;
}
