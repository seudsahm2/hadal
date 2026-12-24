/// Angles for the race simulation, identical on every device.
///
/// `dart:math` hands sin, cos and atan2 to the C library of the device, and
/// Android, Windows and Linux round their last digit differently. The host and
/// every phone run the same race side by side, so one digit is enough to let
/// them drift apart. These use only + - * /, which IEEE 754 fixes to the bit.
/// `dart:math` stays fine for sqrt (also fixed by IEEE 754), min, max and pi.
///
/// The polynomials come from FreeBSD's msun (fdlibm), Copyright (C) 1993 by
/// Sun Microsystems, Inc. All rights reserved. Permission to use, copy, modify,
/// and distribute this software is freely granted, provided that this notice
/// is preserved.
library;

const _halfPi = 1.57079632679489655800e+00;
const _halfPiLow = 6.12323399573676603587e-17;

double sin(double x) => _turned(x, 0);

double cos(double x) => _turned(x, 1);

/// sin of [x] plus [quarters] quarter turns.
double _turned(double x, int quarters) {
  // The first two parts of pi/2 have 33 bits each, so whole multiples of them
  // stay exact far beyond any angle a race reaches.
  assert(x.abs() < 1e6, 'Angle $x is out of range');
  final n = (x * 6.36619772367581382433e-01).roundToDouble();
  final a = x - n * 1.57079632673412561417e+00;
  final b = n * 6.07710050630396597660e-11;
  final c = a - b;
  final w = n * 2.02226624879595063154e-21 - ((a - c) - b);
  final y = c - w;
  final rest = (c - y) - w;
  return switch ((n.toInt() + quarters) & 3) {
    0 => _sin(y, rest),
    1 => _cos(y, rest),
    2 => -_sin(y, rest),
    _ => -_cos(y, rest),
  };
}

/// sin of x + y within an eighth of a turn, y being the tail of x.
double _sin(double x, double y) {
  final z = x * x;
  final v = z * x;
  final r =
      8.33333333332248946124e-03 +
      z *
          (-1.98412698298579493134e-04 +
              z *
                  (2.75573137070700676789e-06 +
                      z *
                          (-2.50507602534068634195e-08 +
                              z * 1.58969099521155010221e-10)));
  return x - ((z * (0.5 * y - v * r) - y) - v * -1.66666666666666324348e-01);
}

/// cos of x + y within an eighth of a turn, y being the tail of x.
double _cos(double x, double y) {
  final z = x * x;
  final r =
      z *
      (4.16666666666666019037e-02 +
          z *
              (-1.38888888888741095749e-03 +
                  z *
                      (2.48015872894767294178e-05 +
                          z *
                              (-2.75573143513906633035e-07 +
                                  z *
                                      (2.08757232129817482790e-09 +
                                          z * -1.13596475577881948265e-11)))));
  final half = 0.5 * z;
  final w = 1.0 - half;
  return w + (((1.0 - w) - half) + (z * r - x * y));
}

/// The angle of the point ([x], [y]), from -pi to pi. Zero for the origin.
double atan2(double y, double x) {
  if (x == 0 && y == 0) return 0;
  final up = y.abs(), side = x.abs();
  // Divide by the longer side, so the quotient never overflows.
  final steep = up > side;
  final a = _atan(steep ? side / up : up / side);
  final first = steep ? _halfPi - (a - _halfPiLow) : a;
  final angle = x < 0 ? 2 * _halfPi - (first - 2 * _halfPiLow) : first;
  return y < 0 ? -angle : angle;
}

/// atan of [x] from 0 to 1.
double _atan(double x) {
  if (x < 0.4375) return x - x * _atanTail(x);
  final (double t, double high, double low) = x < 0.6875
      ? (
          (2 * x - 1) / (2 + x),
          4.63647609000806093515e-01,
          2.26987774529616870924e-17,
        )
      : (
          (x - 1) / (x + 1),
          7.85398163397448278999e-01,
          3.06161699786838301793e-17,
        );
  return high - ((t * _atanTail(t) - low) - t);
}

double _atanTail(double x) {
  final z = x * x;
  final w = z * z;
  final odd =
      z *
      (3.33333333333329318027e-01 +
          w *
              (1.42857142725034663711e-01 +
                  w *
                      (9.09088713343650656196e-02 +
                          w *
                              (6.66107313738753120669e-02 +
                                  w *
                                      (4.97687799461593236017e-02 +
                                          w * 1.62858201153657823623e-02)))));
  final even =
      w *
      (-1.99999999998764832476e-01 +
          w *
              (-1.11111104054623557880e-01 +
                  w *
                      (-7.69187620504482999495e-02 +
                          w *
                              (-5.83357013379057348645e-02 +
                                  w * -3.65315727442169155270e-02))));
  return odd + even;
}
