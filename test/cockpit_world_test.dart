import 'package:coast_chaos/game/cars.dart';
import 'package:coast_chaos/game/cockpit/cockpit_world.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ghat: accelerates through gears and stays on the road', () {
    final w = CockpitWorld(kCars.first, CockpitRoad.ghat, seed: 3);
    final input = DriveInput()..gas = true;
    var maxGear = 1;
    for (var i = 0; i < 60 * 90; i++) {
      input.right = (i ~/ 240).isOdd && i % 5 == 0;
      w.update(1 / 60, input);
      if (w.gear > maxGear) maxGear = w.gear;
      expect(w.x.isFinite && w.z.isFinite && w.speed.isFinite, isTrue);
      expect(w.x, inInclusiveRange(-kRoadHalf - kShoulder - 0.5, kMedianX));
    }
    expect(maxGear, greaterThanOrEqualTo(3));
    expect(w.distance, greaterThan(500));
    expect(w.speedKmh, lessThanOrEqualTo(kCars.first.maxKmh * 1.5 + 1));
    expect(w.traffic.where((v) => !v.oncoming), isNotEmpty);
  });

  test('jam is denser and slower than the ghat', () {
    double avg(CockpitRoad road) {
      final w = CockpitWorld(kCars[1], road, seed: 5);
      final input = DriveInput()..gas = true;
      var sum = 0.0;
      for (var i = 0; i < 60 * 60; i++) {
        w.update(1 / 60, input);
        sum += w.speedKmh;
      }
      return sum / (60 * 60);
    }

    final jam = CockpitWorld(kCars[1], CockpitRoad.jam, seed: 5);
    final ghat = CockpitWorld(kCars[1], CockpitRoad.ghat, seed: 5);
    final idle = DriveInput();
    for (var i = 0; i < 120; i++) {
      jam.update(1 / 60, idle);
      ghat.update(1 / 60, idle);
    }
    expect(jam.traffic.length, greaterThan(ghat.traffic.length));
    expect(avg(CockpitRoad.jam), lessThan(avg(CockpitRoad.ghat)));
  });

  test('brake brings the car to a stop', () {
    final w = CockpitWorld(kCars.first, CockpitRoad.ghat, seed: 1);
    final input = DriveInput()..gas = true;
    for (var i = 0; i < 600; i++) {
      w.update(1 / 60, input);
    }
    input
      ..gas = false
      ..brake = true;
    for (var i = 0; i < 600; i++) {
      w.update(1 / 60, input);
    }
    expect(w.speed, lessThan(0.5));
  });
}
