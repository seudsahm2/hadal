import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/exact_math.dart' as exact;

import 'support/imports.dart';

void main() {
  test('angles are as accurate as the device maths', () {
    const tiny = 4e-16;
    for (var i = -40000; i <= 40000; i++) {
      final x = i * 0.7371 + i * i * 0.0000131;
      expect(exact.sin(x), closeTo(math.sin(x), tiny), reason: 'sin $x');
      expect(exact.cos(x), closeTo(math.cos(x), tiny), reason: 'cos $x');
    }
    for (var i = -300; i <= 300; i++) {
      for (var j = -300; j <= 300; j++) {
        final y = i * 0.37, x = j * 0.41;
        expect(
          exact.atan2(y, x),
          closeTo(math.atan2(y, x), 9e-16),
          reason: 'atan2 $y $x',
        );
      }
    }
  });

  test('the special directions come out right', () {
    expect(exact.sin(0), 0);
    expect(exact.cos(0), 1);
    expect(exact.sin(math.pi / 2), 1);
    expect(exact.cos(math.pi), -1);
    expect(exact.atan2(0, 0), 0);
    expect(exact.atan2(0, 5), 0);
    expect(exact.atan2(0, -5), math.pi);
    expect(exact.atan2(5, 0), math.pi / 2);
    expect(exact.atan2(-5, 0), -math.pi / 2);
    expect(exact.atan2(1e-300, 1e300), 0);
  });

  test('every bit is the same on every device', () {
    // Folds 30,000 results into one number. It may only change together with
    // raceRules, because saved races would play differently.
    var bits = 17.0;
    for (var i = 1; i <= 10000; i++) {
      final x = i * 0.7371 - i * i * 0.00131;
      for (final v in [
        exact.sin(x),
        exact.cos(x),
        exact.atan2(exact.sin(x), 0.3 - i * .0001),
      ]) {
        bits = (bits * 0.61803398875 + v * 1048576) % 1048576;
      }
    }
    expect(bits, 298250.0378543618);
  });

  test('nothing in the race asks the device for an angle or a power', () {
    final device = RegExp(
      r'\bmath\.(sin|cos|tan|asin|acos|atan2?|exp|log|pow)\b',
    );
    final files = projectImports('server/battle_room.dart');
    expect(files, contains('lib/features/descent/sim/race_sim.dart'));
    for (final file in files) {
      final text = File(file).readAsStringSync();
      expect(device.firstMatch(text)?.group(0), isNull, reason: file);
      if (text.contains("import 'dart:math'")) {
        expect(text, contains("import 'dart:math' as math;"), reason: file);
      }
    }
  });
}
