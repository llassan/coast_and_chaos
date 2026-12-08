import 'dart:ui' as ui;

import 'package:coast_chaos/game/cars.dart';
import 'package:coast_chaos/game/city/city_painter.dart';
import 'package:coast_chaos/game/city/city_world.dart';
import 'package:coast_chaos/game/coast/coast_painter.dart';
import 'package:coast_chaos/game/cockpit/cockpit_painter.dart';
import 'package:coast_chaos/game/cockpit/cockpit_world.dart';
import 'package:coast_chaos/game/coast/coast_world.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void _paint(void Function(ui.Canvas, ui.Size) f) {
  final rec = ui.PictureRecorder();
  f(ui.Canvas(rec), const ui.Size(914, 411));
  rec.endRecording();
}

void main() {
  test('coast painter renders while driving, every car shape', () {
    for (final car in kCars) {
      final w = CoastWorld(car, seed: 4);
      final p = CoastPainter(w, repaint: ValueNotifier(0));
      final input = DriveInput()..gas = true;
      for (var i = 0; i < 60 * 40; i++) {
        w.update(1 / 60, input);
        if (i % 97 == 0) _paint(p.paint);
      }
    }
  });

  test('city painter renders while driving', () {
    final w = CityWorld(kCars.first, seed: 4);
    final p = CityPainter(w, repaint: ValueNotifier(0));
    final input = DriveInput()..gas = true;
    for (var i = 0; i < 60 * 30; i++) {
      input.right = (i ~/ 200).isOdd;
      w.rotateCamera = (i ~/ 500).isEven;
      w.update(1 / 60, input);
      if (i % 61 == 0) _paint(p.paint);
    }
  });

  test('cockpit painter renders both roads while driving', () {
    for (final road in CockpitRoad.values) {
      final w = CockpitWorld(kCars.first, road, seed: 9);
      final p = CockpitPainter(w, repaint: ValueNotifier(0));
      final input = DriveInput()..gas = true;
      for (var i = 0; i < 60 * 60; i++) {
        input.left = (i ~/ 150) % 3 == 0;
        input.horn = i % 400 == 0;
        w.update(1 / 60, input);
        if (i % 73 == 0) _paint(p.paint);
      }
    }
  });
}
