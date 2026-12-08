import 'dart:math';
import 'dart:ui';

import '../cars.dart';

/// Which real-world road the driver's-seat view simulates.
enum CockpitRoad { ghat, jam }

/// Road is built from short straight segments (metres).
const double kSegLen = 6;

/// Lane width on an Indian national highway (metres).
const double kLaneW = 3.5;

/// Our carriageway: two lanes centred on x = 0. Left lane is the slow lane
/// (India drives on the left). Paved shoulder beyond the left edge, median
/// crash barrier beyond the right edge, oncoming carriageway past that.
const double kRoadHalf = kLaneW; // edge of the asphalt lanes
const double kShoulder = 2.2; // paved shoulder width on the left
const double kMedianX = kRoadHalf + 0.6; // barrier line
const double kOncomingNear = kRoadHalf + 2.2;
const double kOncomingFar = kOncomingNear + 2 * kLaneW;

/// Driver's eye height above the road.
const double kEyeHeight = 1.25;

/// Distance from the driver's eye to the front bumper.
/// Eye to front bumper: a driver sits ~1.2 m behind the windscreen base.
const double kBonnetLen = 2.7;

enum TrafficKind {
  scooter,
  motorbike,
  auto,
  car,
  suv,
  tempo,
  truck,
  bus,
  person,
}

class TrafficVehicle {
  TrafficVehicle({
    required this.kind,
    required this.z,
    required this.x,
    required this.cruise,
    required this.color,
    required this.accent,
    required this.seed,
    this.oncoming = false,
  }) : targetX = x,
       speed = cruise * 0.8;

  final TrafficKind kind;

  /// Rear bumper position along the road (metres). For oncoming traffic it
  /// is the front bumper (the end facing us).
  double z;
  double x;
  double targetX;
  double speed;
  double cruise;
  final Color color;
  final Color accent;
  final int seed;
  final bool oncoming;

  double stuck = 0;
  double laneCooldown = 0;
  double life = 0;
  bool braking = false;
  double bubbleCooldown = 0;

  double get width => switch (kind) {
    TrafficKind.scooter => 0.75,
    TrafficKind.motorbike => 0.8,
    TrafficKind.auto => 1.4,
    TrafficKind.car => 1.75,
    TrafficKind.suv => 1.88,
    TrafficKind.tempo => 2.0,
    TrafficKind.truck => 2.5,
    TrafficKind.bus => 2.6,
    TrafficKind.person => 0.5,
  };

  double get height => switch (kind) {
    TrafficKind.scooter => 1.65,
    TrafficKind.motorbike => 1.6,
    TrafficKind.auto => 1.75,
    TrafficKind.car => 1.45,
    TrafficKind.suv => 1.8,
    TrafficKind.tempo => 2.6,
    TrafficKind.truck => 3.4,
    TrafficKind.bus => 3.2,
    TrafficKind.person => 1.65,
  };

  double get length => switch (kind) {
    TrafficKind.scooter => 1.8,
    TrafficKind.motorbike => 2.0,
    TrafficKind.auto => 2.7,
    TrafficKind.car => 4.0,
    TrafficKind.suv => 4.4,
    TrafficKind.tempo => 6.0,
    TrafficKind.truck => 8.5,
    TrafficKind.bus => 11.0,
    TrafficKind.person => 0.4,
  };

  bool get twoWheeler =>
      kind == TrafficKind.scooter || kind == TrafficKind.motorbike;
}

class CockpitBubble {
  CockpitBubble(this.text, this.vehicle);
  final String text;
  final TrafficVehicle vehicle;
  double ttl = 1.8;
}

/// Simulation for the first-person (driver's-seat) view.
class CockpitWorld {
  CockpitWorld(this.spec, this.road, {int? seed}) : rng = Random(seed) {
    _ensureSegments(0);
  }

  final CarSpec spec;
  final CockpitRoad road;
  final Random rng;

  // Player state.
  double z = 0; // eye position along the road
  double x = -kLaneW / 2; // start in the left lane
  double speed = 0; // m/s
  double steerVisual = 0; // smoothed steering input for camera roll
  double shake = 0;
  int gear = 1;
  double rpm = 900;
  double time = 0;
  double distance = 0;
  int bumps = 0;
  double bgOffset = 0; // horizon parallax driven by curves
  bool onShoulder = false;
  double scrapeTimer = 0;

  final List<TrafficVehicle> traffic = [];
  final List<CockpitBubble> bubbles = [];
  final List<String> events = [];
  final List<double> hornRings = [];
  double _hornCooldown = 0;
  bool _seeded = false;

  double get speedKmh => speed * 3.6;
  double get maxSpeed => spec.maxKmh * 1.5 / 3.6;
  double get playerWidth => spec.width / 10;
  double get playerLength => spec.length / 10;

  // ---------------------------------------------------------------- road

  final List<double> _curves = [];
  int _secRemaining = 0, _secLen = 0;
  double _secCurve = 0;

  /// Curvature in 1/km (positive bends right). Radius = 1000 / curve metres.
  double curveAt(int index) {
    if (index < 0) return 0;
    _ensureSegments(index);
    return _curves[index];
  }

  void _ensureSegments(int index) {
    while (_curves.length <= index + 4) {
      if (_secRemaining <= 0) {
        final ghat = road == CockpitRoad.ghat;
        _secLen = ghat ? 40 + rng.nextInt(90) : 50 + rng.nextInt(120);
        _secRemaining = _secLen;
        final straight = rng.nextDouble() < (ghat ? 0.3 : 0.55);
        final mag = ghat
            ? 1.2 + rng.nextDouble() * 3.6
            : 0.3 + rng.nextDouble() * 1.2;
        _secCurve = straight ? 0 : mag * (rng.nextBool() ? 1 : -1);
        // Keep the very start straight so players can get going.
        if (_curves.length < 60) _secCurve = 0;
      }
      final t = 1 - _secRemaining / _secLen;
      final ease = t < 0.25
          ? sin(t / 0.25 * pi / 2)
          : t > 0.75
          ? sin((1 - t) / 0.25 * pi / 2)
          : 1.0;
      _curves.add(_secCurve * ease);
      _secRemaining--;
    }
  }

  /// Road elevation (metres) at distance [zz].
  double elevationAt(double zz) => road == CockpitRoad.ghat
      ? 24 * sin(zz / 950) + 7 * sin(zz / 330 + 1.0) + 2 * sin(zz / 120 + 0.3)
      : 1.6 * sin(zz / 420) + 0.6 * sin(zz / 150);

  int get segmentIndex => (z / kSegLen).floor();

  // ---------------------------------------------------------------- update

  void update(double dt, DriveInput input) {
    time += dt;
    _updatePlayer(dt, input);
    _maintainTraffic();
    for (final v in traffic) {
      if (v.oncoming) {
        v.z -= v.speed * dt;
        v.life += dt;
      } else if (v.kind == TrafficKind.person) {
        v.life += dt;
      } else {
        _updateAi(v, dt);
      }
    }
    _collide();
    for (final b in bubbles) {
      b.ttl -= dt;
    }
    bubbles.removeWhere((b) => b.ttl <= 0);
    for (var i = 0; i < hornRings.length; i++) {
      hornRings[i] += dt;
    }
    hornRings.removeWhere((r) => r > 0.7);
    shake = max(0, shake - dt * 2.5);
  }

  void _updatePlayer(double dt, DriveInput input) {
    // Automatic gearbox: each gear has a top speed; torque falls off near it.
    const gearTops = [0.0, 22.0, 40.0, 62.0, 88.0, 120.0, 999.0];
    final kmh = speedKmh;
    while (gear < 6 && kmh > gearTops[gear] * 0.95) {
      gear++;
    }
    while (gear > 1 && kmh < gearTops[gear - 1] * 0.7) {
      gear--;
    }
    final lo = gearTops[gear - 1], hi = min(gearTops[gear], spec.maxKmh * 1.5);
    final inGear = ((kmh - lo * 0.7) / max(1, hi - lo * 0.7)).clamp(0.0, 1.0);
    rpm = 1100 + inGear * 4300;

    final engine =
        3.4 * (spec.accel / 95) * (1.25 - 0.16 * gear).clamp(0.35, 1.2);
    var a = 0.0;
    if (input.gas) {
      a += engine * (1 - pow((speed / maxSpeed).clamp(0.0, 1.0), 3)).toDouble();
    }
    if (input.brake) {
      a -= speed > 0.5 ? 8.0 : 0;
      if (speed <= 0.5) speed = 0;
    }
    // Rolling resistance, aero drag, engine braking.
    a -= 0.25 + 0.00045 * speed * speed + (input.gas ? 0 : 0.5);
    // Gravity on slopes.
    final slope = (elevationAt(z + 2) - elevationAt(z - 2)) / 4;
    a -= 9.8 * slope * 0.8;

    // Surface: shoulder is rough, beyond it is dirt.
    onShoulder = x < -kRoadHalf - 0.2;
    if (onShoulder) {
      a -= 1.2 + speed * 0.05;
      shake = max(shake, min(0.6, speed / 40));
    }
    speed = max(0, speed + a * dt);
    if (input.brake && speed < 0.3) speed = 0;

    // Steering: lateral rate grows with speed, curves push you outward.
    final steer = input.steer;
    final grip = (speed / 6).clamp(0.0, 1.0);
    final lateral = steer * (2.2 + speed * 0.06) * spec.handling * grip;
    final curve = curveAt(segmentIndex);
    final centrifugal = -curve / 1000 * speed * speed * 0.42;
    x += (lateral + centrifugal) * dt;
    steerVisual += (steer - steerVisual) * min(1, dt * 4);

    // Hard limits: rock face / ditch on the left, crash barrier on the right.
    final leftLimit = -kRoadHalf - kShoulder - 0.3 + playerWidth / 2;
    final rightLimit = kMedianX - 0.15 - playerWidth / 2;
    if (x < leftLimit) {
      x = leftLimit;
      _wallHit('Rocks!');
    } else if (x > rightLimit) {
      x = rightLimit;
      _wallHit('Scraped the barrier');
    }
    scrapeTimer = max(0, scrapeTimer - dt);

    z += speed * dt;
    distance += speed * dt;
    bgOffset += curve * speed * dt * 0.0009;
    _ensureSegments(segmentIndex + 220);

    _hornCooldown -= dt;
    final honk = input.horn || input.hornTapped;
    input.hornTapped = false;
    input.leftTapped = input.rightTapped = false;
    if (honk && _hornCooldown <= 0) {
      _hornCooldown = 0.45;
      hornRings.add(0);
      events.add('horn');
      _reactToHorn();
    }
  }

  void _wallHit(String text) {
    if (speed > 6 && scrapeTimer <= 0) {
      bumps++;
      events.add('bump');
      shake = 1;
      scrapeTimer = 1.2;
    }
    speed *= 0.985;
  }

  void _reactToHorn() {
    for (final v in traffic) {
      if (v.oncoming || v.kind == TrafficKind.person) continue;
      final dz = v.z - z;
      if (dz < 0 || dz > 60) continue;
      if ((v.x - x).abs() > 2.6) continue;
      // Two-wheelers and autos edge left to let you pass.
      if (v.twoWheeler || v.kind == TrafficKind.auto) {
        v.targetX = -kRoadHalf - 0.6;
      } else if (v.kind != TrafficKind.truck &&
          v.kind != TrafficKind.bus &&
          v.x > 0) {
        v.targetX = -kLaneW / 2;
      }
      if (v.bubbleCooldown <= 0 && rng.nextDouble() < 0.3) {
        _say(v, _pick(['Haan bhai', 'Jaa na!', 'Side le raha hoon']));
      }
    }
  }

  // -------------------------------------------------------------- traffic

  int get _targetCount => road == CockpitRoad.ghat ? 16 : 46;

  void _maintainTraffic() {
    traffic.removeWhere((v) => v.z < z - 70 || v.z > z + 900);
    if (!_seeded) {
      _seeded = true;
      final n = _targetCount;
      for (
        var i = 0;
        i < n * 3 && traffic.where((v) => !v.oncoming).length < n;
        i++
      ) {
        _spawn(
          z + 12 + rng.nextDouble() * (road == CockpitRoad.jam ? 260 : 600),
        );
      }
      for (var i = 0; i < (road == CockpitRoad.jam ? 10 : 4); i++) {
        _spawnPerson(z + rng.nextDouble() * 300);
      }
    }
    final ahead = traffic
        .where((v) => !v.oncoming && v.kind != TrafficKind.person)
        .length;
    if (ahead < _targetCount) {
      _spawn(
        z + (road == CockpitRoad.jam ? 240 : 420) + rng.nextDouble() * 200,
      );
    }
    final oncoming = traffic.where((v) => v.oncoming).length;
    if (oncoming < (road == CockpitRoad.jam ? 10 : 5) &&
        rng.nextDouble() < 0.05) {
      _spawnOncoming();
    }
    final people = traffic.where((v) => v.kind == TrafficKind.person).length;
    if (people < (road == CockpitRoad.jam ? 10 : 3) &&
        rng.nextDouble() < 0.03) {
      _spawnPerson(z + 200 + rng.nextDouble() * 200);
    }
    // Faster cars occasionally come up from behind on the highway.
    if (road == CockpitRoad.ghat && speed < 18 && rng.nextDouble() < 0.004) {
      _spawn(z - 55, forceKind: TrafficKind.car, fast: true);
    }
  }

  TrafficKind _randomKind() {
    final r = rng.nextDouble();
    if (road == CockpitRoad.jam) {
      if (r < 0.34) return TrafficKind.scooter;
      if (r < 0.48) return TrafficKind.motorbike;
      if (r < 0.58) return TrafficKind.auto;
      if (r < 0.74) return TrafficKind.car;
      if (r < 0.83) return TrafficKind.suv;
      if (r < 0.89) return TrafficKind.tempo;
      if (r < 0.97) return TrafficKind.truck;
      return TrafficKind.bus;
    }
    if (r < 0.2) return TrafficKind.scooter;
    if (r < 0.3) return TrafficKind.motorbike;
    if (r < 0.52) return TrafficKind.car;
    if (r < 0.66) return TrafficKind.suv;
    if (r < 0.78) return TrafficKind.tempo;
    if (r < 0.93) return TrafficKind.truck;
    return TrafficKind.bus;
  }

  static const _bodyColors = [
    Color(0xFFF2F2F0),
    Color(0xFFE8E8E8),
    Color(0xFFB8BCC2),
    Color(0xFF6E7378),
    Color(0xFF2B2D30),
    Color(0xFF9E1B1B),
    Color(0xFF274C8A),
    Color(0xFF7A5A3A),
  ];
  static const _clothes = [
    Color(0xFFD81B60),
    Color(0xFFF57C00),
    Color(0xFF3949AB),
    Color(0xFF00897B),
    Color(0xFFFDD835),
    Color(0xFF8E24AA),
    Color(0xFFE53935),
    Color(0xFFFAFAFA),
    Color(0xFF6D4C41),
    Color(0xFF455A64),
  ];

  double _cruiseFor(TrafficKind k) {
    final r = rng.nextDouble();
    final kmh = switch (k) {
      TrafficKind.scooter => 32 + r * 20,
      TrafficKind.motorbike => 40 + r * 30,
      TrafficKind.auto => 28 + r * 14,
      TrafficKind.car => 60 + r * 35,
      TrafficKind.suv => 62 + r * 35,
      TrafficKind.tempo => 52 + r * 22,
      TrafficKind.truck => 30 + r * 18,
      TrafficKind.bus => 45 + r * 20,
      TrafficKind.person => 0,
    };
    return kmh / 3.6;
  }

  double _laneFor(TrafficKind k) {
    switch (k) {
      case TrafficKind.scooter:
      case TrafficKind.motorbike:
        return -kRoadHalf + 0.5 + rng.nextDouble() * 4.5;
      case TrafficKind.auto:
      case TrafficKind.truck:
        return -kLaneW / 2 + (rng.nextDouble() - 0.5) * 0.5;
      default:
        return rng.nextDouble() < 0.55 ? kLaneW / 2 : -kLaneW / 2;
    }
  }

  void _spawn(double atZ, {TrafficKind? forceKind, bool fast = false}) {
    final kind = forceKind ?? _randomKind();
    var lane = _laneFor(kind);
    if (fast) lane = kLaneW / 2;
    final v = TrafficVehicle(
      kind: kind,
      z: atZ,
      x: lane,
      cruise: fast ? 95 / 3.6 : _cruiseFor(kind),
      color: kind == TrafficKind.tempo
          ? const Color(0xFFF4F4F2)
          : kind == TrafficKind.auto
          ? const Color(0xFF1B1B1B)
          : _bodyColors[rng.nextInt(_bodyColors.length)],
      accent: _clothes[rng.nextInt(_clothes.length)],
      seed: rng.nextInt(1 << 20),
    );
    // Keep a sane gap from everything already there.
    for (final o in traffic) {
      if (o.oncoming) continue;
      if ((o.x - v.x).abs() < (o.width + v.width) / 2 + 0.4 &&
          (o.z - v.z).abs() < max(o.length, v.length) + 3) {
        return;
      }
    }
    if ((v.x - x).abs() < 2.4 && (v.z - z).abs() < 12) return;
    if (road == CockpitRoad.jam) v.speed = 0;
    traffic.add(v);
  }

  void _spawnOncoming() {
    final kind = _randomKind();
    final laneX = kOncomingNear + kLaneW / 2 + (rng.nextBool() ? 0 : kLaneW);
    traffic.add(
      TrafficVehicle(
        kind: kind,
        z: z + 700 + rng.nextDouble() * 150,
        x: kind == TrafficKind.scooter || kind == TrafficKind.motorbike
            ? kOncomingNear + kLaneW * 2 - 0.8
            : laneX,
        cruise:
            (road == CockpitRoad.jam
                ? 14 + rng.nextDouble() * 20
                : 45 + rng.nextDouble() * 40) /
            3.6,
        color: _bodyColors[rng.nextInt(_bodyColors.length)],
        accent: _clothes[rng.nextInt(_clothes.length)],
        seed: rng.nextInt(1 << 20),
        oncoming: true,
      ),
    );
  }

  void _spawnPerson(double atZ) {
    traffic.add(
      TrafficVehicle(
        kind: TrafficKind.person,
        z: atZ,
        // Ghat: walking along the shoulder below the rock cutting.
        // Jam: on the footpath in front of the shops.
        x: road == CockpitRoad.ghat
            ? -kRoadHalf - kShoulder + 0.5 + rng.nextDouble() * 0.4
            : -kRoadHalf - kShoulder - 0.4 - rng.nextDouble() * 1.2,
        cruise: 0,
        color: _clothes[rng.nextInt(_clothes.length)],
        accent: _clothes[rng.nextInt(_clothes.length)],
        seed: rng.nextInt(1 << 20),
      ),
    );
  }

  /// Jam traffic moves in stop-and-go waves that travel backwards.
  double _jamFlow(double atZ) {
    final w =
        sin(atZ / 55 + time * 0.35) * 0.6 + sin(atZ / 23 - time * 0.2) * 0.4;
    return ((w + 0.35) * 16 / 3.6).clamp(0.0, 16 / 3.6);
  }

  void _updateAi(TrafficVehicle v, double dt) {
    v.life += dt;
    v.bubbleCooldown -= dt;
    v.laneCooldown -= dt;

    var target = road == CockpitRoad.jam
        ? (v.twoWheeler ? max(_jamFlow(v.z) * 1.4, 2.5) : _jamFlow(v.z))
        : v.cruise;

    // Leader: nearest thing ahead overlapping our width.
    double gapAhead(double atX, double width) {
      var best = double.infinity;
      for (final o in traffic) {
        if (identical(o, v) || o.oncoming || o.kind == TrafficKind.person) {
          continue;
        }
        if ((o.x - atX).abs() > (o.width + width) / 2 + 0.25) continue;
        final g = o.z - (v.z + v.length);
        if (g > -0.5 && g < best) best = g;
      }
      if ((x - atX).abs() < (playerWidth + width) / 2 + 0.25) {
        final g = (z + kBonnetLen - playerLength) - (v.z + v.length);
        if (g > -0.5 && g < best) best = g;
      }
      return best;
    }

    final gap = gapAhead(v.x, v.width);
    final safe =
        (v.twoWheeler ? 1.2 : 2.5) + v.speed * (v.twoWheeler ? 0.6 : 1.1);
    if (gap < safe) {
      target = min(target, max(0.0, (gap - 1.0) / max(safe, 0.1) * v.speed));
      if (gap < 1.2) target = 0;
    }
    v.braking = target < v.speed - 0.3;
    final accel = switch (v.kind) {
      TrafficKind.truck || TrafficKind.bus => 0.7,
      TrafficKind.tempo || TrafficKind.auto => 1.2,
      TrafficKind.scooter || TrafficKind.motorbike => 2.2,
      _ => 1.8,
    };
    v.speed = v.speed < target
        ? min(target, v.speed + accel * dt)
        : max(target, v.speed - 6 * dt);

    // Lateral behaviour.
    final blocked = gap < safe * 1.4 && target < v.cruise * 0.8;
    v.stuck = blocked ? v.stuck + dt : 0;
    if (v.twoWheeler) {
      // Filter: pick the lateral slot with the most room ahead.
      if (blocked || rng.nextDouble() < dt * 0.15) {
        var bestX = v.targetX, bestGap = gapAhead(v.targetX, v.width);
        for (var k = 0; k < 6; k++) {
          final cand =
              -kRoadHalf - 1.2 + rng.nextDouble() * (2 * kRoadHalf + 0.7);
          final g = gapAhead(cand, v.width + 0.3);
          if (g > bestGap + 2) {
            bestGap = g;
            bestX = cand;
          }
        }
        v.targetX = bestX;
      }
      final wobble = sin(v.life * 1.7 + v.seed) * 0.12;
      final dx = (v.targetX + wobble) - v.x;
      v.x += dx.clamp(-1.8 * dt, 1.8 * dt);
    } else {
      if (v.stuck > 2 && v.laneCooldown <= 0 && v.kind != TrafficKind.truck) {
        final other = v.x > 0 ? -kLaneW / 2 : kLaneW / 2;
        if (gapAhead(other, v.width) > gap + 8 && _laneClearBehind(v, other)) {
          v.targetX = other;
          v.laneCooldown = 6;
          if (v.bubbleCooldown <= 0 && rng.nextDouble() < 0.25) {
            _say(v, _pick(['Pom pom!', 'Paaa-om!', 'Chalo!']));
          }
        }
      }
      // Drift back to the left lane after overtaking on the highway.
      if (road == CockpitRoad.ghat &&
          v.x > 0 &&
          v.laneCooldown <= -4 &&
          rng.nextDouble() < dt * 0.2) {
        if (_laneClearBehind(v, -kLaneW / 2) &&
            gapAhead(-kLaneW / 2, v.width) > 30) {
          v.targetX = -kLaneW / 2;
          v.laneCooldown = 6;
        }
      }
      final dx = v.targetX - v.x;
      v.x += dx.clamp(-1.1 * dt, 1.1 * dt);
    }
    if (blocked &&
        v.stuck > 1.5 &&
        v.bubbleCooldown <= 0 &&
        rng.nextDouble() < dt * 0.6) {
      _say(v, _pick(['Pom pom!', 'Peep peep!', 'Arre chalo!']));
    }
    v.z += v.speed * dt;
  }

  bool _laneClearBehind(TrafficVehicle v, double laneX) {
    for (final o in traffic) {
      if (identical(o, v) || o.oncoming) continue;
      if ((o.x - laneX).abs() > (o.width + v.width) / 2 + 0.3) continue;
      if (o.z + o.length > v.z - 6 && o.z < v.z + v.length + 4) return false;
    }
    if ((x - laneX).abs() < (playerWidth + v.width) / 2 + 0.3 &&
        z + kBonnetLen > v.z - 6 &&
        z < v.z + v.length + 4) {
      return false;
    }
    return true;
  }

  // ------------------------------------------------------------ collisions

  void _collide() {
    final front = z + kBonnetLen;
    final rear = front - playerLength;
    for (final v in traffic) {
      if (v.oncoming) continue;
      final overlapX = (playerWidth + v.width) / 2 - (v.x - x).abs();
      if (overlapX <= 0) continue;
      final vFront = v.z + v.length;
      if (v.z >= front || vFront <= rear) continue;
      if (v.kind == TrafficKind.person) {
        v.x -= 1.5;
        speed = min(speed, 2);
        continue;
      }
      if (v.z > rear + playerLength * 0.6) {
        // We ran into its back.
        final closing = speed - v.speed;
        z = v.z - kBonnetLen - 0.05;
        if (closing > 1.5) {
          bumps++;
          events.add('bump');
          shake = min(1.0, 0.3 + closing / 10);
          if (v.bubbleCooldown <= 0) {
            _say(
              v,
              _pick(['Oye!', 'Dekh ke chala!', 'Arre yaar!', 'Insurance hai?']),
            );
          }
        }
        speed = max(0, v.speed - closing * 0.2);
      } else if (vFront < front - playerLength * 0.6) {
        // Something hit us from behind.
        v.z = rear - v.length - 0.05;
        v.speed = min(v.speed, speed);
      } else {
        // Side by side: push apart sideways.
        final dir = (v.x - x).sign == 0 ? 1.0 : (v.x - x).sign;
        v.x += dir * overlapX * 0.7;
        x -= dir * overlapX * 0.3;
        if (v.twoWheeler) v.targetX = v.x + dir * 0.6;
        if (speed > 4 && scrapeTimer <= 0) {
          bumps++;
          events.add('bump');
          shake = 0.6;
          scrapeTimer = 1;
          if (v.bubbleCooldown <= 0) {
            _say(v, _pick(['Oye!', 'Side mirror!', 'Arre!']));
          }
        }
      }
    }
  }

  void _say(TrafficVehicle v, String text) {
    v.bubbleCooldown = 5;
    bubbles.add(CockpitBubble(text, v));
    if (_isHonk(text)) {
      final big = v.kind == TrafficKind.truck || v.kind == TrafficKind.bus;
      events.add(big ? 'honk_big' : 'honk');
    }
  }

  static bool _isHonk(String t) =>
      t.startsWith('Pom') || t.startsWith('Peep') || t.startsWith('Paa');

  String _pick(List<String> o) => o[rng.nextInt(o.length)];
}
