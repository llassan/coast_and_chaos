import 'dart:math';
import 'dart:ui';

import '../cars.dart';

/// Grid pitch: one city block plus its roads, in world units (1 unit = 0.1 m).
const double kBlock = 360;

/// Half the asphalt width of every road (2 lanes each way, 30 units each).
const double kRoadHalf = 60;

/// Outer edge of the footpath, measured from the road centre line.
const double kWalkOuter = 80;

const double kLaneInner = 15;
const double kLaneOuter = 45;

/// City speed limit for the player (km/h) – it's a city, not a racetrack.
const double kCityMaxKmh = 80;

enum AgentKind { car, auto, bike, bus, truck, pedestrian, cow }

/// Left of a direction in screen space (y grows downward). India drives on
/// the left, so lanes sit on this side of the centre line.
Offset leftOf(Offset d) => Offset(d.dy, -d.dx);

double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;

double posMod(double a, double m) => ((a % m) + m) % m;

/// Distance from [v] to the nearest grid line.
double distToGrid(double v) {
  final m = posMod(v, kBlock);
  return min(m, kBlock - m);
}

/// True if the point is inside a building lot (not road or footpath).
bool inBlock(Offset p, {double margin = 0}) =>
    distToGrid(p.dx) > kWalkOuter - margin &&
    distToGrid(p.dy) > kWalkOuter - margin;

class Agent {
  Agent({
    required this.kind,
    required this.dir,
    required this.roadCenter,
    required this.offset,
    required double along,
    required this.cruise,
    required this.color,
    required this.accent,
    required this.seed,
  }) : targetOffset = offset {
    pos = _place(along);
    heading = atan2(dir.dy, dir.dx);
    speed = cruise * 0.7;
  }

  final AgentKind kind;
  Offset dir;

  /// Perpendicular coordinate of the road centre this agent follows.
  double roadCenter;

  /// Lateral distance from the road centre toward [leftOf(dir)].
  double offset;
  double targetOffset;
  double cruise;
  final Color color;
  final Color accent;
  final int seed;

  late Offset pos;
  double heading = 0;
  double speed = 0;

  // Route planning at intersections.
  Offset? turnDir;
  double turnOffset = kLaneOuter;
  double turnS = double.infinity;
  double planS = double.infinity;
  double turnRoadCenter = 0;

  double stopTimer = 0; // auto pick-up stops
  double stuckTimer = 0;
  double ignoreCrossTimer = 0;
  double bubbleCooldown = 0;
  double life = 0;

  // Pedestrians.
  bool crossing = false;
  double crossCooldown = 0;
  double fleeTimer = 0;

  double get length => switch (kind) {
    AgentKind.car => 42,
    AgentKind.auto => 30,
    AgentKind.bike => 20,
    AgentKind.bus => 100,
    AgentKind.truck => 78,
    AgentKind.pedestrian => 7,
    AgentKind.cow => 30,
  };

  double get width => switch (kind) {
    AgentKind.car => 19,
    AgentKind.auto => 16,
    AgentKind.bike => 8,
    AgentKind.bus => 26,
    AgentKind.truck => 24,
    AgentKind.pedestrian => 8,
    AgentKind.cow => 14,
  };

  bool get isVehicle => kind != AgentKind.pedestrian && kind != AgentKind.cow;

  /// Along-axis coordinate (projection of position on direction).
  double get s => _dot(pos, dir);

  Offset _place(double along) {
    final l = leftOf(dir);
    if (dir.dx != 0) {
      return Offset(along * dir.dx, roadCenter + l.dy * offset);
    }
    return Offset(roadCenter + l.dx * offset, along * dir.dy);
  }

  void syncLateral() {
    final l = leftOf(dir);
    if (dir.dx != 0) {
      pos = Offset(pos.dx, roadCenter + l.dy * offset);
    } else {
      pos = Offset(roadCenter + l.dx * offset, pos.dy);
    }
  }
}

class PlayerCar {
  PlayerCar(this.spec);
  CarSpec spec;
  Offset pos = const Offset(-kLaneOuter, kBlock * 0.5);
  double heading = -pi / 2; // facing north
  double speed = 0;
  double bumpCooldown = 0;
  double get length => spec.length;
  double get width => spec.width;
  Offset get forward => Offset(cos(heading), sin(heading));
}

class Bubble {
  Bubble(this.text, this.pos, {this.color = const Color(0xFFFFFFFF)});
  final String text;
  Offset pos;
  final Color color;
  double ttl = 1.6;
}

/// Simulation state for the top-down city.
class CityWorld {
  CityWorld(CarSpec spec, {int? seed})
    : player = PlayerCar(spec),
      rng = Random(seed);

  final PlayerCar player;
  final Random rng;
  final List<Agent> agents = [];
  final List<Bubble> bubbles = [];
  final List<double> hornRings = [];

  double time = 0;
  double distance = 0; // world units travelled
  int bumps = 0;
  int nearMisses = 0;
  bool rotateCamera = true;
  double cameraHeading = -pi / 2;
  double zoomSpeedFactor = 0;
  double _hornCooldown = 0;

  /// One-shot events for the UI layer (haptics, sounds).
  final List<String> events = [];

  static const int maxVehicles = 52;
  static const int maxPedestrians = 34;
  static const int maxCows = 3;

  double get speedKmh => player.speed.abs() * 0.36;

  void update(double dt, DriveInput input) {
    time += dt;
    _updatePlayer(dt, input);
    _maintainPopulation();
    for (final a in agents) {
      if (a.kind == AgentKind.pedestrian) {
        _updatePedestrian(a, dt);
      } else if (a.kind == AgentKind.cow) {
        _updateCow(a, dt);
      } else {
        _updateVehicle(a, dt);
      }
    }
    _playerCollisions();
    for (final b in bubbles) {
      b.ttl -= dt;
      b.pos = b.pos.translate(0, -12 * dt);
    }
    bubbles.removeWhere((b) => b.ttl <= 0);
    for (var i = 0; i < hornRings.length; i++) {
      hornRings[i] += dt;
    }
    hornRings.removeWhere((r) => r > 0.7);

    // Camera.
    var diff = player.heading - cameraHeading;
    while (diff > pi) {
      diff -= 2 * pi;
    }
    while (diff < -pi) {
      diff += 2 * pi;
    }
    cameraHeading += diff * min(1, dt * 2.5);
    final zTarget = (player.speed.abs() / 220).clamp(0.0, 1.0);
    zoomSpeedFactor += (zTarget - zoomSpeedFactor) * min(1, dt * 1.5);
  }

  // ---------------------------------------------------------------- player

  void _updatePlayer(double dt, DriveInput input) {
    final p = player;
    final maxF = min(p.spec.maxSpeed, kCityMaxKmh / 0.36);
    const maxRev = 45.0;
    if (input.gas) {
      final headroom = 1 - (p.speed / maxF).clamp(0.0, 1.0);
      p.speed += p.spec.accel * (0.35 + 0.65 * headroom) * dt;
    }
    if (input.brake) {
      if (p.speed > 3) {
        p.speed -= 260 * dt;
      } else {
        p.speed = max(p.speed - 60 * dt, -maxRev);
      }
    }
    if (!input.gas && !input.brake) {
      final drag = min(p.speed.abs(), 28 * dt);
      p.speed -= p.speed.sign * drag;
    }
    p.speed = p.speed.clamp(-maxRev, maxF);

    final grip = (p.speed.abs() / 55).clamp(0.0, 1.0);
    final turn =
        input.steer *
        2.3 *
        p.spec.handling *
        grip /
        (1 + p.speed.abs() / 260) *
        (p.speed >= 0 ? 1 : -1);
    p.heading += turn * dt;

    final step = p.forward * (p.speed * dt);
    p.pos += step;
    distance += step.distance;
    p.bumpCooldown = max(0, p.bumpCooldown - dt);

    _resolveBuildings();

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

  List<Offset> _playerCorners() {
    final p = player;
    final f = p.forward;
    final l = Offset(-f.dy, f.dx);
    final hl = p.length / 2, hw = p.width / 2;
    return [
      p.pos + f * hl + l * hw,
      p.pos + f * hl - l * hw,
      p.pos - f * hl + l * hw,
      p.pos - f * hl - l * hw,
    ];
  }

  void _resolveBuildings() {
    var hit = false;
    for (var iter = 0; iter < 3; iter++) {
      var moved = false;
      for (final c in _playerCorners()) {
        if (!inBlock(c)) continue;
        final penX = distToGrid(c.dx) - kWalkOuter;
        final penY = distToGrid(c.dy) - kWalkOuter;
        if (penX < penY) {
          final m = posMod(c.dx, kBlock);
          final push = (m < kBlock / 2 ? -1.0 : 1.0) * (penX + 0.5);
          player.pos = player.pos.translate(push, 0);
        } else {
          final m = posMod(c.dy, kBlock);
          final push = (m < kBlock / 2 ? -1.0 : 1.0) * (penY + 0.5);
          player.pos = player.pos.translate(0, push);
        }
        moved = true;
        hit = true;
        break;
      }
      if (!moved) break;
    }
    if (hit) {
      if (player.speed.abs() > 60 && player.bumpCooldown <= 0) {
        bumps++;
        player.bumpCooldown = 0.8;
        events.add('bump');
        bubbles.add(
          Bubble('Thud!', player.pos, color: const Color(0xFFFFCC80)),
        );
      }
      player.speed *= -0.25;
    }
  }

  void _reactToHorn() {
    final p = player;
    final f = p.forward;
    for (final a in agents) {
      final rel = a.pos - p.pos;
      final ahead = _dot(rel, f);
      if (ahead < 0 || ahead > 220) continue;
      if ((_dot(rel, Offset(-f.dy, f.dx))).abs() > 60) continue;
      if (a.kind == AgentKind.pedestrian) {
        a.fleeTimer = 1.5;
      } else if (a.isVehicle) {
        // Give way: squeeze toward the kerb.
        a.targetOffset = kLaneOuter + (a.kind == AgentKind.bike ? 8 : 0);
        if (a.bubbleCooldown <= 0 && rng.nextDouble() < 0.35) {
          _say(a, _pick(['Haan haan!', 'Jaane do', 'Side de raha hoon!']));
        }
      } else if (a.kind == AgentKind.cow && rng.nextDouble() < 0.5) {
        _say(a, 'Moo.');
      }
    }
  }

  void _playerCollisions() {
    final p = player;
    final pr = (p.length + p.width) / 4.2;
    for (final a in agents) {
      final ar = (a.length + a.width) / 4.2;
      final d = a.pos - p.pos;
      final dist = d.distance;
      final minD = pr + ar;
      if (dist >= minD || dist < 0.001) {
        // Near miss: fast pass close by a vehicle.
        if (a.isVehicle &&
            dist < minD + 8 &&
            p.speed.abs() > 110 &&
            a.bubbleCooldown <= 0) {
          nearMisses++;
          a.bubbleCooldown = 3;
          bubbles.add(
            Bubble('Close one!', p.pos, color: const Color(0xFF80DEEA)),
          );
        }
        continue;
      }
      final n = d / dist;
      final overlap = minD - dist;
      final closing = _dot(p.forward * p.speed, n);
      if (a.kind == AgentKind.pedestrian) {
        // Pedestrians hop out of the way; the car stops.
        a.pos += n * (overlap + 4);
        a.fleeTimer = 2;
        if (closing > 0) p.speed = min(p.speed, 12);
        if (a.bubbleCooldown <= 0) {
          _say(a, _pick(['Arre bhai!', 'Dekh ke!', 'Oye!']));
        }
        continue;
      }
      p.pos -= n * overlap * 0.8;
      if (a.isVehicle) a.pos += n * overlap * 0.2;
      // Rear-ending someone going our way: we just match their pace.
      final rearEnd = a.isVehicle && _dot(a.dir, p.forward) > 0.7;
      if (closing > 0) {
        p.speed = rearEnd ? min(p.speed, a.speed * 0.9) : p.speed * 0.35;
      }
      if (closing > 50 && p.bumpCooldown <= 0) {
        bumps++;
        p.bumpCooldown = 0.8;
        events.add('bump');
        // A side or head-on knock makes the other driver stop to shout.
        if (a.isVehicle && !rearEnd) a.stopTimer = 1.2;
        _say(
          a,
          a.kind == AgentKind.cow
              ? 'MOOO!'
              : _pick([
                  'Oye!',
                  'Kya kar raha hai?!',
                  'Insurance hai?',
                  'Arre yaar!',
                ]),
        );
      }
    }
  }

  // ---------------------------------------------------------------- traffic

  void _updateVehicle(Agent a, double dt) {
    a.life += dt;
    a.bubbleCooldown -= dt;
    a.ignoreCrossTimer -= dt;
    var target = a.cruise;

    // Autos stop randomly to pick up passengers.
    if (a.kind == AgentKind.auto &&
        a.stopTimer <= 0 &&
        rng.nextDouble() < dt * 0.04) {
      a.stopTimer = 1.5 + rng.nextDouble() * 2.5;
      a.targetOffset = kLaneOuter + 8;
      if (rng.nextDouble() < 0.5) {
        _say(a, _pick(['Chalo?', 'Meter se!', 'Station?']));
      }
    }
    if (a.stopTimer > 0) {
      a.stopTimer -= dt;
      target = 0;
    }

    // Look ahead for anything in our path.
    final look = 40 + a.speed * 0.9 + a.length / 2;
    final l = leftOf(a.dir);
    var blockedByStatic = false;
    void consider(
      Offset otherPos,
      double otherW,
      double otherL,
      Offset? otherDir,
      double otherSpeed,
    ) {
      final rel = otherPos - a.pos;
      final ahead = _dot(rel, a.dir);
      if (ahead <= 0 || ahead > look + otherL / 2) return;
      final lat = _dot(rel, l).abs();
      if (lat > (a.width + otherW) / 2 + 3) return;
      final cross = otherDir == null || _dot(otherDir, a.dir) < 0.7;
      if (cross && a.ignoreCrossTimer > 0) return;
      final gap = ahead - (a.length + otherL) / 2;
      final safe = max(0.0, (gap - 5) * 1.7);
      if (safe < target) target = safe;
      if (otherSpeed < 5 && gap < 30) blockedByStatic = true;
    }

    for (final o in agents) {
      if (identical(o, a)) continue;
      consider(
        o.pos,
        o.width,
        o.kind == AgentKind.pedestrian ? 6 : o.length,
        o.kind == AgentKind.pedestrian ? null : o.dir,
        o.speed,
      );
    }
    consider(
      player.pos,
      player.width,
      player.length,
      player.forward,
      player.speed.abs(),
    );

    // Speed control.
    final accel = a.kind == AgentKind.bus || a.kind == AgentKind.truck
        ? 40.0
        : 75.0;
    if (a.speed < target) {
      a.speed = min(target, a.speed + accel * dt);
    } else {
      a.speed = max(target, a.speed - 260 * dt);
    }

    // Stuck handling: change lane around obstacles, then just go for it.
    if (a.speed < 4 && a.stopTimer <= 0) {
      a.stuckTimer += dt;
      if (a.stuckTimer > 1.0 && blockedByStatic) {
        a.targetOffset = a.targetOffset > 30 ? kLaneInner : kLaneOuter;
      }
      if (a.stuckTimer > 2.6) {
        a.ignoreCrossTimer = 1.4;
        a.stuckTimer = 0;
      }
      if (a.stuckTimer > 1.4 &&
          a.bubbleCooldown <= 0 &&
          rng.nextDouble() < dt * 2) {
        _say(a, _pick(['Pom pom!', 'Peep peep!', 'Paaa-om!', 'Chalo na!']));
      }
    } else {
      a.stuckTimer = 0;
    }

    // Two-wheelers weave constantly; everyone else drifts back to cruise lane.
    if (a.kind == AgentKind.bike) {
      final weave = sin(a.life * 0.9 + a.seed) * 16;
      final base = a.targetOffset;
      a.offset +=
          ((base + weave).clamp(6.0, 56.0) - a.offset) * min(1, dt * 1.5);
    } else {
      a.offset += (a.targetOffset - a.offset) * min(1, dt * 1.2);
    }
    if (a.stopTimer <= 0 &&
        a.kind != AgentKind.bike &&
        rng.nextDouble() < dt * 0.05) {
      a.targetOffset = rng.nextBool() ? kLaneInner : kLaneOuter;
    }

    // Move.
    a.pos += a.dir * (a.speed * dt);
    a.syncLateral();

    // Intersections.
    final s = a.s;
    if (a.turnDir != null && s >= a.turnS) {
      final nd = a.turnDir!;
      final newCenter = a.turnRoadCenter;
      a.dir = nd;
      a.roadCenter = newCenter;
      a.offset = a.turnOffset;
      a.targetOffset = a.turnOffset;
      // Snap onto the new lane at the turn point.
      final alongNew = _dot(a.pos, nd);
      a.pos = a._place(alongNew);
      a.speed *= 0.7;
      _plan(a);
    } else if (a.turnDir == null && s >= a.planS) {
      _plan(a);
    }

    var diff = atan2(a.dir.dy, a.dir.dx) - a.heading;
    while (diff > pi) {
      diff -= 2 * pi;
    }
    while (diff < -pi) {
      diff += 2 * pi;
    }
    a.heading += diff * min(1, dt * 7);
    if (a.kind == AgentKind.bike) {
      a.heading += cos(a.life * 0.9 + a.seed) * 0.004;
    }
  }

  /// Choose what to do at the next intersection.
  void _plan(Agent a) {
    final s = a.s;
    final k = ((s + kRoadHalf + 5) / kBlock).floor() + 1;
    final lineS = k * kBlock; // along-axis coordinate of the next cross road
    final r = rng.nextDouble();
    Offset? nd;
    if (r < 0.2) {
      nd = leftOf(a.dir);
    } else if (r < 0.38) {
      nd = -leftOf(a.dir);
    }
    if (nd == null) {
      a.turnDir = null;
      a.turnS = double.infinity;
      a.planS = lineS + kBlock / 2;
      return;
    }
    final isLeft = nd == leftOf(a.dir);
    final newOffset = isLeft ? kLaneOuter : kLaneInner;
    // Cross road centre in real coordinates.
    final axisSign = a.dir.dx != 0 ? a.dir.dx : a.dir.dy;
    final crossCenter = lineS * axisSign;
    // The new lane lies on leftOf(nd) of the cross road's centre.
    final ln = leftOf(nd);
    final laneCoord = crossCenter + (a.dir.dx != 0 ? ln.dx : ln.dy) * newOffset;
    a.turnDir = nd;
    a.turnOffset = newOffset;
    a.turnS = laneCoord * axisSign;
    a.turnRoadCenter = crossCenter;
    a.planS = double.infinity;
  }

  void _updatePedestrian(Agent a, double dt) {
    a.life += dt;
    a.bubbleCooldown -= dt;
    a.crossCooldown -= dt;
    a.fleeTimer -= dt;
    final hurry = a.fleeTimer > 0 ? 2.6 : 1.0;

    if (!a.crossing) {
      a.speed = a.cruise * hurry;
      a.pos += a.dir * (a.speed * dt);
      final nearX = distToGrid(_dot(a.pos, a.dir).abs());
      if (a.crossCooldown <= 0 &&
          nearX > kWalkOuter + 30 &&
          a.fleeTimer <= 0 &&
          rng.nextDouble() < dt * 0.06) {
        a.crossing = true;
        a.targetOffset = -a.offset;
      }
    } else {
      // Walk across, stopping if a vehicle is right on top of us.
      var wait = false;
      // Never step into the player's car, moving or not.
      final pd = (player.pos - a.pos).distance;
      if (pd < player.length / 2 + 16) wait = true;
      if (!wait && a.fleeTimer <= 0) {
        for (final o in agents) {
          if (!o.isVehicle) continue;
          final d = (o.pos - a.pos).distance;
          if ((d < 34 && o.speed > 20) || d < o.length / 2 + 6) {
            wait = true;
            break;
          }
        }
      }
      final step = (wait ? 0.0 : 14.0 * hurry) * dt;
      final dirSign = (a.targetOffset - a.offset).sign;
      a.offset += dirSign * step;
      a.speed = wait ? 0 : 14 * hurry;
      if ((a.targetOffset - a.offset).abs() < 1.5) {
        a.offset = a.targetOffset;
        a.crossing = false;
        a.crossCooldown = 12;
      }
    }
    a.syncLateral();
    final face = a.crossing
        ? atan2(
            leftOf(a.dir).dy * (a.targetOffset - a.offset).sign,
            leftOf(a.dir).dx * (a.targetOffset - a.offset).sign,
          )
        : atan2(a.dir.dy, a.dir.dx);
    a.heading = face;
  }

  void _updateCow(Agent a, double dt) {
    a.life += dt;
    a.bubbleCooldown -= dt;
    // Mostly standing, occasionally ambling across lanes.
    if (rng.nextDouble() < dt * 0.15) {
      a.targetOffset = (rng.nextDouble() * 2 - 1) * 50;
    }
    a.offset += (a.targetOffset - a.offset).clamp(-4 * dt, 4 * dt);
    a.speed = 0;
    a.syncLateral();
    a.heading += sin(a.life * 0.3 + a.seed) * 0.003;
  }

  // -------------------------------------------------------------- population

  void _maintainPopulation() {
    final pp = player.pos;
    final fwd = player.forward;
    agents.removeWhere((a) {
      final d = a.pos - pp;
      final dist = d.distance;
      // Things well behind us are gone; keep a wider radius ahead.
      final behind = _dot(d, fwd) < -200 && player.speed > 40;
      return dist > 1150 || (behind && dist > 750);
    });
    var vehicles = 0, peds = 0, cows = 0;
    for (final a in agents) {
      if (a.kind == AgentKind.pedestrian) {
        peds++;
      } else if (a.kind == AgentKind.cow) {
        cows++;
      } else {
        vehicles++;
      }
    }
    // Spawn a few per frame at most, close in at the very start.
    final first = time < 0.1;
    for (var i = 0; i < (first ? 60 : 2); i++) {
      if (vehicles < maxVehicles) {
        if (_spawn(_randomVehicleKind(), first)) vehicles++;
      }
      if (peds < maxPedestrians) {
        if (_spawn(AgentKind.pedestrian, first)) peds++;
      }
    }
    if (cows < maxCows && rng.nextDouble() < 0.02) {
      if (_spawn(AgentKind.cow, first)) cows++;
    }
  }

  AgentKind _randomVehicleKind() {
    final r = rng.nextDouble();
    if (r < 0.30) return AgentKind.bike;
    if (r < 0.55) return AgentKind.auto;
    if (r < 0.88) return AgentKind.car;
    if (r < 0.95) return AgentKind.bus;
    return AgentKind.truck;
  }

  static const _carColors = [
    Color(0xFFECEFF1),
    Color(0xFFB0BEC5),
    Color(0xFF424242),
    Color(0xFFC62828),
    Color(0xFF1565C0),
    Color(0xFFF9A825),
    Color(0xFF6D4C41),
    Color(0xFFFFFFFF),
    Color(0xFF2E7D32),
  ];
  static const _clothes = [
    Color(0xFFE91E63),
    Color(0xFFFF9800),
    Color(0xFF3F51B5),
    Color(0xFF009688),
    Color(0xFFFFEB3B),
    Color(0xFF9C27B0),
    Color(0xFFF44336),
    Color(0xFFFFFFFF),
    Color(0xFF8BC34A),
    Color(0xFF795548),
  ];

  bool _spawn(AgentKind kind, bool anywhere) {
    final pp = player.pos;
    // When moving, spawn mostly in the direction of travel.
    final moving = player.speed > 30;
    final ang = moving && rng.nextDouble() < 0.8
        ? player.heading + (rng.nextDouble() - 0.5) * 2.2
        : rng.nextDouble() * 2 * pi;
    final r = anywhere
        ? 90 + rng.nextDouble() * 900
        : 640 + rng.nextDouble() * 380;
    final p = pp + Offset(cos(ang), sin(ang)) * r;
    final vertical = rng.nextBool();
    final dirSign = rng.nextBool() ? 1.0 : -1.0;
    final dir = vertical ? Offset(0, dirSign) : Offset(dirSign, 0);
    final center = ((vertical ? p.dx : p.dy) / kBlock).roundToDouble() * kBlock;
    var alongCoord = vertical ? p.dy : p.dx;
    // Avoid spawning inside intersections.
    if (distToGrid(alongCoord) < kWalkOuter + 10) alongCoord += kBlock / 2;

    double offset;
    double cruise;
    switch (kind) {
      case AgentKind.pedestrian:
        offset =
            (kRoadHalf + 6 + rng.nextDouble() * 12) * (rng.nextBool() ? 1 : -1);
        cruise = 9 + rng.nextDouble() * 7;
      case AgentKind.cow:
        offset = (rng.nextDouble() * 2 - 1) * 50;
        cruise = 0;
      case AgentKind.bike:
        offset = 10 + rng.nextDouble() * 40;
        cruise = 95 + rng.nextDouble() * 45;
      case AgentKind.auto:
        offset = rng.nextBool() ? kLaneInner : kLaneOuter;
        cruise = 70 + rng.nextDouble() * 25;
      case AgentKind.bus:
      case AgentKind.truck:
        offset = kLaneOuter;
        cruise = 60 + rng.nextDouble() * 20;
      case AgentKind.car:
        offset = rng.nextBool() ? kLaneInner : kLaneOuter;
        cruise = 85 + rng.nextDouble() * 40;
    }

    final along = alongCoord * (vertical ? dir.dy : dir.dx);
    final seed = rng.nextInt(1 << 20);
    final color = switch (kind) {
      AgentKind.pedestrian => _clothes[rng.nextInt(_clothes.length)],
      AgentKind.cow =>
        rng.nextDouble() < 0.7
            ? const Color(0xFFF3EEE4)
            : const Color(0xFF8D6E63),
      AgentKind.auto =>
        rng.nextDouble() < 0.7
            ? const Color(0xFF2E7D32)
            : const Color(0xFF212121),
      AgentKind.bus =>
        rng.nextBool() ? const Color(0xFFC62828) : const Color(0xFF1565C0),
      AgentKind.truck => const Color(0xFFEF6C00),
      AgentKind.bike => _carColors[rng.nextInt(_carColors.length)],
      AgentKind.car => _carColors[rng.nextInt(_carColors.length)],
    };
    final accent = _clothes[rng.nextInt(_clothes.length)];
    final a = Agent(
      kind: kind,
      dir: dir,
      roadCenter: center,
      offset: offset,
      along: along,
      cruise: cruise,
      color: color,
      accent: accent,
      seed: seed,
    );
    if ((a.pos - pp).distance < 80) return false;
    for (final o in agents) {
      if ((o.pos - a.pos).distance < (o.length + a.length) / 2 + 6) {
        return false;
      }
    }
    if (kind == AgentKind.pedestrian) {
      a.crossCooldown = 3 + rng.nextDouble() * 10;
    } else if (kind != AgentKind.cow) {
      _plan(a);
    }
    agents.add(a);
    return true;
  }

  void _say(Agent a, String text) {
    a.bubbleCooldown = 4;
    bubbles.add(Bubble(text, a.pos));
    if (text.startsWith('Pom') ||
        text.startsWith('Peep') ||
        text.startsWith('Paa')) {
      final big = a.kind.name == 'bus' || a.kind.name == 'truck';
      events.add(big ? 'honk_big' : 'honk');
    }
  }

  String _pick(List<String> options) => options[rng.nextInt(options.length)];
}
