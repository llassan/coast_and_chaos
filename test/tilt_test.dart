import 'dart:math';

import 'package:coast_chaos/game/cars.dart';
import 'package:coast_chaos/game/tilt.dart';
import 'package:flutter_test/flutter_test.dart';

/// Accelerometer reading for a landscape phone turned [deg] clockwise.
/// [side] is +1 when device +x points up (landscape left), -1 otherwise.
(double, double) reading(double deg, double side) {
  final a = deg * pi / 180;
  return (side * 9.8 * cos(a), side * 9.8 * sin(a));
}

void main() {
  test('level phone does not steer', () {
    expect(tiltToSteer(9.8, 0), 0);
    expect(tiltToSteer(-9.8, 0.2), 0);
  });

  test('clockwise steers right in both landscape orientations', () {
    for (final side in [1.0, -1.0]) {
      final (ax, ay) = reading(15, side);
      expect(tiltToSteer(ax, ay), greaterThan(0.2));
      final (bx, by) = reading(-15, side);
      expect(tiltToSteer(bx, by), lessThan(-0.2));
    }
  });

  test('full lock is capped and monotonic', () {
    var last = 0.0;
    for (var d = 0; d <= 60; d += 5) {
      final (ax, ay) = reading(d.toDouble(), 1);
      final v = tiltToSteer(ax, ay);
      expect(v, greaterThanOrEqualTo(last));
      expect(v, lessThanOrEqualTo(1));
      last = v;
    }
    expect(last, 1);
  });

  test('phone lying flat gives no steering', () {
    expect(tiltToSteer(0.3, 0.4), 0);
  });

  test('held buttons override tilt', () {
    final input = DriveInput()
      ..tiltEnabled = true
      ..tilt = 0.6;
    expect(input.steer, 0.6);
    input.left = true;
    expect(input.steer, -1);
    input
      ..left = false
      ..tiltEnabled = false;
    expect(input.steer, 0);
  });
}
