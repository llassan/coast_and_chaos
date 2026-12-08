import 'dart:async';
import 'dart:math';

import 'package:sensors_plus/sensors_plus.dart';

/// Degrees of tilt ignored around level, so a resting hand doesn't drift.
const double kTiltDeadZoneDeg = 2.5;

/// Tilt that gives full steering lock.
const double kTiltFullLockDeg = 28;

/// Wheel-style steering: the phone is held in landscape and turned like a
/// steering wheel (rotation about the axis coming out of the screen).
///
/// Accelerometer axes follow the Android convention on both platforms
/// (sensors_plus normalises iOS): at rest the axis pointing up reads +g.
/// In landscape the long side (device x) carries most of gravity; turning
/// clockwise moves gravity into device y, with the sign flipped depending on
/// which landscape side is down. Returns -1 (full left) .. 1 (full right).
double tiltToSteer(double ax, double ay) {
  if (ax.abs() < 1.0 && ay.abs() < 1.0) return 0; // lying flat: no reading
  final side = ax >= 0 ? 1.0 : -1.0;
  final deg = atan2(ay * side, ax.abs()) * 180 / pi;
  final mag = deg.abs();
  if (mag <= kTiltDeadZoneDeg) return 0;
  final t = ((mag - kTiltDeadZoneDeg) / (kTiltFullLockDeg - kTiltDeadZoneDeg))
      .clamp(0.0, 1.0);
  // Gentle near the centre, firm at the ends.
  final shaped = 0.35 * t + 0.65 * t * t;
  return deg.sign * shaped;
}

/// Listens to the accelerometer and keeps a smoothed steering value.
class TiltSteering {
  StreamSubscription<AccelerometerEvent>? _sub;
  double _target = 0;

  /// Smoothed steering, -1..1.
  double value = 0;

  /// True once the device has delivered a reading.
  bool hasData = false;

  void start() {
    if (_sub != null) return;
    try {
      _sub =
          accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
              .listen(
                (e) {
                  hasData = true;
                  _target = tiltToSteer(e.x, e.y);
                },
                onError: (_) => stop(),
                cancelOnError: true,
              );
    } catch (_) {
      _sub = null; // no sensor (desktop, some simulators)
    }
  }

  /// Call every frame; eases toward the latest reading to remove jitter.
  void update(double dt) {
    value += (_target - value) * min(1, dt * 14);
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
    _target = 0;
    value = 0;
  }
}
