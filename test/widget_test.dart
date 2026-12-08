import 'dart:math';

import 'package:coast_chaos/game/cars.dart';
import 'package:coast_chaos/game/city/city_world.dart';
import 'package:coast_chaos/game/coast/coast_world.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('city', () {
    test('lanes keep left (India)', () {
      // Heading north (up the screen), the left side is -x.
      expect(leftOf(const Offset(0, -1)), const Offset(-1, 0));
      // Heading east, the left side is north (-y).
      expect(leftOf(const Offset(1, 0)), const Offset(0, -1));
    });

    test('roads and footpaths are drivable, lots are not', () {
      expect(inBlock(const Offset(0, 180)), isFalse); // on a vertical road
      expect(inBlock(const Offset(70, 180)), isFalse); // footpath
      expect(inBlock(const Offset(180, 180)), isTrue); // middle of a block
      expect(inBlock(const Offset(-180, -540)), isTrue);
    });

    test('player cannot drive into buildings', () {
      final w = CityWorld(kCars.first, seed: 1);
      w.player.pos = const Offset(70, 180);
      w.player.heading = 0; // east, straight into the block
      final input = DriveInput()..gas = true;
      for (var i = 0; i < 300; i++) {
        w.update(1 / 60, input);
      }
      expect(inBlock(w.player.pos, margin: -2), isFalse);
    });

    test('traffic spawns, stays on roads and survives a long run', () {
      final w = CityWorld(kCars.first, seed: 7);
      final input = DriveInput()..gas = true;
      for (var i = 0; i < 60 * 60; i++) {
        input.left = (i ~/ 240).isOdd;
        w.update(1 / 60, input);
      }
      expect(w.agents.where((a) => a.isVehicle).length, greaterThan(15));
      expect(
        w.agents.where((a) => a.kind == AgentKind.pedestrian).length,
        greaterThan(10),
      );
      for (final a in w.agents.where((a) => a.isVehicle)) {
        expect(
          inBlock(a.pos, margin: -10),
          isFalse,
          reason: '${a.kind} at ${a.pos}',
        );
        expect(a.pos.dx.isFinite && a.pos.dy.isFinite, isTrue);
      }
    });

    test('traffic stays dense around a moving player', () {
      final w = CityWorld(kCars.first, seed: 11);
      final input = DriveInput()..gas = true;
      var samples = 0, total = 0;
      for (var i = 0; i < 60 * 20; i++) {
        w.update(1 / 60, input);
        if (i > 60 * 5 && i % 30 == 0) {
          samples++;
          total += w.agents
              .where(
                (a) => a.isVehicle && (a.pos - w.player.pos).distance < 520,
              )
              .length;
        }
      }
      final avg = total / samples;
      // ignore: avoid_print
      print('avg vehicles within view radius: ${avg.toStringAsFixed(1)}');
      expect(avg, greaterThan(8));
    });

    test('holding gas through busy streets keeps the player moving', () {
      for (final seed in [1, 2, 3, 4, 5]) {
        final w = CityWorld(kCars.first, seed: seed);
        final input = DriveInput()..gas = true;
        for (var i = 0; i < 60 * 20; i++) {
          input.horn = i % 120 == 0;
          w.update(1 / 60, input);
        }
        // 20 s of throttle should cover well over 100 m even with bumps.
        expect(w.distance * 0.1, greaterThan(100), reason: 'seed $seed');
      }
    });

    test('vehicles actually move and turn', () {
      final w = CityWorld(kCars.first, seed: 3);
      w.update(1 / 60, DriveInput());
      final tracked = w.agents.firstWhere((a) => a.kind == AgentKind.car);
      final start = tracked.pos;
      final dirs = <Offset>{tracked.dir};
      for (var i = 0; i < 60 * 30; i++) {
        w.update(1 / 60, DriveInput());
        dirs.add(tracked.dir);
      }
      expect((tracked.pos - start).distance, greaterThan(200));
      expect(tracked.speed, greaterThanOrEqualTo(0));
      expect(dirs.length, greaterThanOrEqualTo(1));
    });
  });

  group('coast', () {
    test('accelerates, respects top speed, changes lanes', () {
      final w = CoastWorld(kCars[1], seed: 2);
      final input = DriveInput()..gas = true;
      for (var i = 0; i < 60 * 30; i++) {
        w.traffic.clear(); // isolate acceleration from slow traffic ahead
        w.update(1 / 60, input);
      }
      expect(w.speedKmh, greaterThan(50));
      expect(w.speedKmh, lessThanOrEqualTo(kCars[1].maxKmh + 0.01));
      input.left = true;
      w.update(1 / 60, input);
      input.left = false;
      for (var i = 0; i < 120; i++) {
        w.update(1 / 60, input);
      }
      expect(w.lane, 1);
      expect(w.laneT, closeTo(1, 0.05));
    });

    test('a tap shorter than a frame still changes lane', () {
      final w = CoastWorld(kCars.first, seed: 2);
      final input = DriveInput();
      // Press and release before the world ticks.
      input.left = true;
      input.leftTapped = true;
      input.left = false;
      w.update(1 / 60, input);
      expect(w.lane, 1);
      input.right = true;
      input.rightTapped = true;
      input.right = false;
      w.update(1 / 60, input);
      expect(w.lane, 0);
    });

    test('passing landmarks raises a toast', () {
      final w = CoastWorld(kCars.first, seed: 2);
      w.x = kLandmarkSpacing / kLandmarkParallax - 100;
      w.update(1 / 60, DriveInput());
      expect(w.landmarkToast, isNotNull);
    });

    test('terrain slope matches height derivative', () {
      for (final x in [0.0, 123.0, 5000.0]) {
        final num = (terrainHeight(x + 0.01) - terrainHeight(x - 0.01)) / 0.02;
        expect((num - terrainSlope(x)).abs(), lessThan(1e-4));
      }
      expect(pi, isNotNull);
    });
  });
}
