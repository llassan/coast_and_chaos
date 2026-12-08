import 'dart:math';

import '../cars.dart';

/// Gentle rolling road height (world units, up is positive).
double terrainHeight(double x) =>
    34 * sin(x / 900) + 18 * sin(x / 380 + 1.3) + 6 * sin(x / 140 + 0.4);

double terrainSlope(double x) =>
    34 / 900 * cos(x / 900) +
    18 / 380 * cos(x / 380 + 1.3) +
    6 / 140 * cos(x / 140 + 0.4);

/// Vehicles are drawn (and collide) larger than true scale so they read
/// well on a phone screen.
const double kSideCarScale = 1.55;

enum CoastTrafficKind { car, cyclist, scooter, bus }

class CoastTraffic {
  CoastTraffic({
    required this.kind,
    required this.x,
    required this.v,
    required this.lane,
    required this.shape,
    required this.colorValue,
  });
  final CoastTrafficKind kind;
  double x;
  double v; // signed: negative = oncoming
  final int lane; // 0 near, 1 far
  final CarShape shape;
  final int colorValue;
  double wheel = 0;
  double honkTimer = 0;

  double get length => switch (kind) {
    CoastTrafficKind.car => 44,
    CoastTrafficKind.bus => 95,
    CoastTrafficKind.cyclist => 18,
    CoastTrafficKind.scooter => 20,
  };
}

class Landmark {
  const Landmark(this.name, this.type);
  final String name;
  final int type;
}

const kLandmarks = [
  Landmark('Lighthouse Point', 0),
  Landmark('Fishing Village', 1),
  Landmark('Coconut Grove', 2),
  Landmark('Sunset Cove', 3),
  Landmark('Old Sea Fort', 4),
  Landmark('Beach Shacks', 5),
];

/// Landmarks sit on the 0.7 parallax layer, one every [kLandmarkSpacing].
const double kLandmarkParallax = 0.7;
const double kLandmarkSpacing = 3200;

class CoastWorld {
  CoastWorld(this.spec, {int? seed}) : rng = Random(seed);

  CarSpec spec;
  final Random rng;

  double x = 0;
  double speed = 0;
  double wheelAngle = 0;
  double laneT = 0; // 0 = near lane, 1 = far lane
  int lane = 0;
  double bob = 0, bobV = 0;
  double time = 0;
  double distance = 0;
  int bumps = 0;
  double cameraY = terrainHeight(0);
  int _lastLandmark = -1;
  String? landmarkToast;
  double landmarkToastTime = 0;
  final List<CoastTraffic> traffic = [];
  final List<String> events = [];
  double _hornCooldown = 0;

  /// Seconds spent stuck behind slower traffic (drives the overtake hint).
  double blockedTime = 0;
  final List<double> hornRings = [];
  bool _laneHeld = false;

  double get speedKmh => speed.abs() * 0.36;
  double get slope => terrainSlope(x);
  double get tilt => atan(slope);

  void update(double dt, DriveInput input) {
    time += dt;
    final maxF = spec.maxSpeed;
    if (input.gas) {
      final headroom = 1 - (speed / maxF).clamp(0.0, 1.0);
      speed += spec.accel * (0.3 + 0.7 * headroom) * dt;
    }
    if (input.brake) {
      speed = speed > 3 ? speed - 220 * dt : max(speed - 50 * dt, -30);
    }
    if (!input.gas && !input.brake) {
      speed -= speed.sign * min(speed.abs(), 14 * dt);
    }
    // Hills: a little help downhill, a little drag uphill.
    speed -= slope * 70 * dt;
    speed = speed.clamp(-30.0, maxF);

    x += speed * dt;
    distance += speed.abs() * dt;
    wheelAngle += speed * dt / 8;

    // Lane change on tap of up/down (left/right buttons).
    final wantUp = input.left || input.leftTapped,
        wantDown = input.right || input.rightTapped;
    final tapped = input.leftTapped || input.rightTapped;
    input.leftTapped = input.rightTapped = false;
    if ((wantUp || wantDown) && (!_laneHeld || tapped)) {
      final target = wantUp ? 1 : 0;
      if (target != lane) {
        lane = target;
        events.add('lane');
      }
    }
    _laneHeld = wantUp || wantDown;
    laneT += (lane - laneT) * min(1, dt * 4);

    // Suspension: spring toward zero, kicked by slope changes.
    final kick = (terrainSlope(x + speed * dt) - slope) * speed * 3;
    bobV += (-bob * 60 - bobV * 8) * dt + kick;
    bob += bobV * dt;

    cameraY += (terrainHeight(x) - cameraY) * min(1, dt * 3);

    _hornCooldown -= dt;
    final honk = input.horn || input.hornTapped;
    input.hornTapped = false;
    if (honk && _hornCooldown <= 0) {
      _hornCooldown = 0.45;
      hornRings.add(0);
      events.add('horn');
    }
    for (var i = 0; i < hornRings.length; i++) {
      hornRings[i] += dt;
    }
    hornRings.removeWhere((r) => r > 0.7);

    _updateTraffic(dt);
    _checkLandmarks(dt);
  }

  void _updateTraffic(double dt) {
    var blocked = false;
    traffic.removeWhere((t) => (t.x - x).abs() > 2600);
    final oncoming = traffic.where((t) => t.v < 0).length;
    final sameDir = traffic.where((t) => t.v >= 0).length;
    if (oncoming < 2 && rng.nextDouble() < dt * 0.25) {
      final kind = rng.nextDouble() < 0.15
          ? CoastTrafficKind.bus
          : CoastTrafficKind.car;
      traffic.add(
        CoastTraffic(
          kind: kind,
          x: x + 1500 + rng.nextDouble() * 600,
          v: -(130 + rng.nextDouble() * 80),
          lane: 1,
          shape: CarShape.values[rng.nextInt(3)],
          colorValue: _palette[rng.nextInt(_palette.length)],
        ),
      );
    }
    if (sameDir < 1 && rng.nextDouble() < dt * 0.12) {
      final kind = rng.nextBool()
          ? CoastTrafficKind.cyclist
          : CoastTrafficKind.scooter;
      traffic.add(
        CoastTraffic(
          kind: kind,
          x: x + 1300 + rng.nextDouble() * 500,
          v: kind == CoastTrafficKind.cyclist ? 45 : 85,
          lane: 0,
          shape: CarShape.hatch,
          colorValue: _palette[rng.nextInt(_palette.length)],
        ),
      );
    }

    for (final t in traffic) {
      t.honkTimer -= dt;
      // Oncoming drivers slow down if you're sitting in their lane.
      var vt = t.v;
      if (t.v < 0 && laneT > 0.5) {
        final gap = t.x - x;
        if (gap > 0 && gap < 420) {
          vt = t.v * ((gap - 70) / 350).clamp(0.0, 1.0);
          if (t.honkTimer <= 0) {
            t.honkTimer = 2;
            events.add('honk');
          }
        }
      }
      t.x += vt * dt;
      t.wheel += vt * dt / 8;

      // Collision with the player (same lane only).
      final sameLane = (t.lane - laneT).abs() < 0.45;
      final gap =
          (t.x - x).abs() - (t.length + spec.length) * kSideCarScale / 2;
      if (sameLane && gap < 0) {
        final ahead = t.x > x;
        if (ahead && speed > vt) {
          if (speed - vt > 40) {
            bumps++;
            events.add('bump');
          }
          speed = min(speed, vt) - 10;
          blocked = true;
          x = t.x - (t.length + spec.length) * kSideCarScale / 2 - 1;
        } else if (!ahead && speed < vt) {
          speed = vt;
        }
      }
    }
    blockedTime = blocked ? blockedTime + dt : max(0, blockedTime - dt * 2);
  }

  void _checkLandmarks(double dt) {
    landmarkToastTime -= dt;
    // Landmark index whose centre the car is passing.
    final layerX = x * kLandmarkParallax;
    final idx = ((layerX + 200) / kLandmarkSpacing).floor();
    if (idx > _lastLandmark && idx >= 1) {
      _lastLandmark = idx;
      landmarkToast = kLandmarks[idx % kLandmarks.length].name;
      landmarkToastTime = 3.2;
      events.add('landmark');
    }
  }

  static const _palette = [
    0xFFF5F5F0,
    0xFF90A4AE,
    0xFFD32F2F,
    0xFF1976D2,
    0xFF388E3C,
    0xFFFFA000,
    0xFF5D4037,
  ];
}
