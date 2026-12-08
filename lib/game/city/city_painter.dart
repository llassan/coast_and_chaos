import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../cars.dart';
import 'city_world.dart';

class CityPainter extends CustomPainter {
  CityPainter(this.world, {required Listenable repaint})
    : super(repaint: repaint);

  final CityWorld world;

  static const _asphalt = Color(0xFF45484E);
  static const _footpath = Color(0xFFB9B1A3);
  static const _kerb = Color(0xFFE0D8C8);
  static const _ground = Color(0xFFA58E6E);

  static final _fill = Paint()..isAntiAlias = true;
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    final p = world.player;
    final base = size.shortestSide / 400;
    final zoom = base * (1 - 0.22 * world.zoomSpeedFactor);

    canvas.drawRect(Offset.zero & size, _fill..color = _asphalt);
    canvas.save();
    // Put the player a little below centre so more road ahead is visible.
    final anchor = world.rotateCamera
        ? Offset(size.width / 2, size.height * 0.68)
        : Offset(size.width / 2, size.height / 2);
    canvas.translate(anchor.dx, anchor.dy);
    if (world.rotateCamera) canvas.rotate(-(world.cameraHeading + pi / 2));
    canvas.scale(zoom);
    canvas.translate(-p.pos.dx, -p.pos.dy);

    final reach = size.longestSide / zoom;
    final view = Rect.fromCenter(
      center: p.pos,
      width: reach * 2,
      height: reach * 2,
    );

    _drawBlocks(canvas, view);
    _drawMarkings(canvas, view);

    // Shadows first, then bodies, so nothing casts onto a roof above it.
    for (final a in world.agents) {
      if (!view.contains(a.pos)) continue;
      _drawAgent(canvas, a);
    }
    _drawPlayer(canvas, p);
    _drawTreeCanopies(canvas, view);

    for (final r in world.hornRings) {
      final t = r / 0.7;
      canvas.drawCircle(
        p.pos + p.forward * (p.length / 2),
        20 + t * 90,
        _stroke
          ..color = Colors.white.withValues(alpha: 0.6 * (1 - t))
          ..strokeWidth = 3,
      );
    }
    canvas.restore();

    // Speech bubbles are drawn upright in screen space.
    for (final b in world.bubbles) {
      final sp = _toScreen(b.pos, anchor, zoom);
      _drawBubble(canvas, b, sp);
    }
  }

  Offset _toScreen(Offset w, Offset anchor, double zoom) {
    var d = (w - world.player.pos) * zoom;
    if (world.rotateCamera) {
      final a = -(world.cameraHeading + pi / 2);
      d = Offset(d.dx * cos(a) - d.dy * sin(a), d.dx * sin(a) + d.dy * cos(a));
    }
    return anchor + d;
  }

  // ------------------------------------------------------------------ city

  void _drawBlocks(Canvas canvas, Rect view) {
    final i0 = (view.left / kBlock).floor(), i1 = (view.right / kBlock).floor();
    final j0 = (view.top / kBlock).floor(), j1 = (view.bottom / kBlock).floor();
    for (var i = i0; i <= i1; i++) {
      for (var j = j0; j <= j1; j++) {
        final x = i * kBlock, y = j * kBlock;
        final walk = Rect.fromLTRB(
          x + kRoadHalf,
          y + kRoadHalf,
          x + kBlock - kRoadHalf,
          y + kBlock - kRoadHalf,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(walk, const Radius.circular(10)),
          _fill..color = _footpath,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(walk.deflate(1), const Radius.circular(10)),
          _stroke
            ..color = _kerb
            ..strokeWidth = 2,
        );
        final lot = Rect.fromLTRB(
          x + kWalkOuter,
          y + kWalkOuter,
          x + kBlock - kWalkOuter,
          y + kBlock - kWalkOuter,
        );
        _drawLot(canvas, lot, _hash(i, j));
      }
    }
  }

  static int _hash(int i, int j) {
    var h = i * 73856093 ^ j * 19349663;
    h = (h ^ (h >> 13)) * 1274126177;
    return h & 0x7fffffff;
  }

  static const _buildingColors = [
    Color(0xFFE8A87C),
    Color(0xFFF2D388),
    Color(0xFF8FC1B5),
    Color(0xFFF4B6C2),
    Color(0xFFEDE6D6),
    Color(0xFFB5A8D5),
    Color(0xFFF6C37A),
    Color(0xFFA8C686),
    Color(0xFFE07A5F),
    Color(0xFF9AD1D4),
  ];

  void _drawLot(Canvas canvas, Rect lot, int seed) {
    final rng = Random(seed);
    final kind = seed % 20;
    if (kind < 3) {
      _drawPark(canvas, lot, rng);
      return;
    }
    if (kind == 3) {
      _drawTemple(canvas, lot, rng);
      return;
    }
    if (kind == 4) {
      _drawParking(canvas, lot, rng);
      return;
    }
    canvas.drawRect(lot, _fill..color = _ground);
    // Split into 2-4 buildings.
    final cols = 1 + rng.nextInt(2), rows = 1 + rng.nextInt(2);
    final cw = lot.width / cols, rh = lot.height / rows;
    for (var c = 0; c < cols; c++) {
      for (var r = 0; r < rows; r++) {
        final cell = Rect.fromLTWH(
          lot.left + c * cw,
          lot.top + r * rh,
          cw,
          rh,
        ).deflate(4);
        final col = _buildingColors[rng.nextInt(_buildingColors.length)];
        // Drop shadow.
        canvas.drawRect(
          cell.shift(const Offset(6, 6)),
          _fill..color = Colors.black.withValues(alpha: 0.25),
        );
        canvas.drawRect(cell, _fill..color = col);
        canvas.drawRect(
          cell.deflate(3),
          _stroke
            ..color = Color.lerp(col, Colors.black, 0.18)!
            ..strokeWidth = 3,
        );
        // Rooftop clutter: water tanks, AC units, solar panels, stairwell.
        final tanks = 1 + rng.nextInt(3);
        for (var t = 0; t < tanks; t++) {
          final tp = Offset(
            cell.left + 14 + rng.nextDouble() * (cell.width - 28),
            cell.top + 14 + rng.nextDouble() * (cell.height - 28),
          );
          canvas.drawCircle(
            tp.translate(2, 2),
            8,
            _fill..color = Colors.black26,
          );
          canvas.drawCircle(tp, 8, _fill..color = const Color(0xFF1F1F1F));
          canvas.drawCircle(
            tp.translate(-2, -2),
            3,
            _fill..color = const Color(0xFF555555),
          );
        }
        if (rng.nextDouble() < 0.5) {
          final sp = Rect.fromLTWH(cell.left + 8, cell.bottom - 30, 30, 20);
          canvas.drawRect(sp, _fill..color = const Color(0xFF263D73));
          for (var k = 1; k < 3; k++) {
            canvas.drawLine(
              Offset(sp.left + k * 10, sp.top),
              Offset(sp.left + k * 10, sp.bottom),
              _stroke
                ..color = const Color(0xFF8AA4D6)
                ..strokeWidth = 1,
            );
          }
        }
        if (rng.nextDouble() < 0.6) {
          final st = Rect.fromLTWH(cell.right - 30, cell.top + 8, 20, 16);
          canvas.drawRect(
            st,
            _fill..color = Color.lerp(col, Colors.black, 0.3)!,
          );
        }
      }
    }
    // Shop awnings along one footpath edge.
    if (rng.nextDouble() < 0.6) {
      final n = 3 + rng.nextInt(3);
      final w = lot.width / n;
      for (var k = 0; k < n; k++) {
        final aw = Rect.fromLTWH(
          lot.left + k * w + 2,
          lot.bottom - 2,
          w - 4,
          9,
        );
        final ac = [
          const Color(0xFFD32F2F),
          const Color(0xFF1976D2),
          const Color(0xFFFBC02D),
          const Color(0xFF388E3C),
          const Color(0xFFF57C00),
        ][rng.nextInt(5)];
        canvas.drawRect(aw, _fill..color = ac);
        canvas.drawRect(
          Rect.fromLTWH(aw.left, aw.bottom - 3, aw.width, 3),
          _fill..color = Colors.white70,
        );
      }
    }
  }

  void _drawPark(Canvas canvas, Rect lot, Random rng) {
    canvas.drawRect(lot, _fill..color = const Color(0xFF6FA35A));
    final path = Path()
      ..moveTo(lot.left, lot.center.dy)
      ..quadraticBezierTo(
        lot.center.dx,
        lot.top + 30,
        lot.right,
        lot.center.dy + 20,
      );
    canvas.drawPath(
      path,
      _stroke
        ..color = const Color(0xFFD9C9A3)
        ..strokeWidth = 12,
    );
    for (var t = 0; t < 7; t++) {
      final tp = Offset(
        lot.left + 20 + rng.nextDouble() * (lot.width - 40),
        lot.top + 20 + rng.nextDouble() * (lot.height - 40),
      );
      _tree(canvas, tp, 14 + rng.nextDouble() * 10);
    }
  }

  void _drawTemple(Canvas canvas, Rect lot, Random rng) {
    canvas.drawRect(lot, _fill..color = const Color(0xFFE9DCC0));
    final c = lot.center;
    canvas.drawRect(
      Rect.fromCenter(center: c, width: 120, height: 120),
      _fill..color = const Color(0xFFF2E2C4),
    );
    canvas.drawCircle(c.translate(5, 5), 44, _fill..color = Colors.black26);
    for (var r = 44.0; r > 6; r -= 9) {
      canvas.drawCircle(
        c,
        r,
        _fill
          ..color = Color.lerp(
            const Color(0xFFFF8F00),
            const Color(0xFFFFE082),
            1 - r / 44,
          )!,
      );
    }
    // Saffron flag.
    canvas.drawLine(
      c,
      c.translate(0, -60),
      _stroke
        ..color = Colors.brown
        ..strokeWidth = 2,
    );
    final flag = Path()
      ..moveTo(c.dx, c.dy - 60)
      ..lineTo(c.dx + 22, c.dy - 52)
      ..lineTo(c.dx, c.dy - 44)
      ..close();
    canvas.drawPath(flag, _fill..color = const Color(0xFFFF6F00));
    for (final corner in [
      lot.topLeft,
      lot.topRight,
      lot.bottomLeft,
      lot.bottomRight,
    ]) {
      _tree(canvas, Offset.lerp(corner, c, 0.18)!, 16);
    }
  }

  void _drawParking(Canvas canvas, Rect lot, Random rng) {
    canvas.drawRect(lot, _fill..color = const Color(0xFF5B5E63));
    for (var k = 0; k < 6; k++) {
      final x = lot.left + 14 + k * 30.0;
      canvas.drawLine(
        Offset(x, lot.top + 10),
        Offset(x, lot.top + 60),
        _stroke
          ..color = Colors.white54
          ..strokeWidth = 2,
      );
      if (rng.nextDouble() < 0.7 && k < 5) {
        canvas.save();
        canvas.translate(x + 15, lot.top + 36);
        canvas.rotate(pi / 2);
        _carBody(
          canvas,
          42,
          19,
          [Colors.white, Colors.grey, Colors.redAccent, Colors.blueGrey][rng
              .nextInt(4)],
          CarShape.sedan,
        );
        canvas.restore();
      }
    }
  }

  /// Trees along footpaths: canopies drawn last so they overhang traffic.
  void _drawTreeCanopies(Canvas canvas, Rect view) {
    final i0 = (view.left / kBlock).floor(), i1 = (view.right / kBlock).floor();
    final j0 = (view.top / kBlock).floor(), j1 = (view.bottom / kBlock).floor();
    for (var i = i0; i <= i1; i++) {
      for (var j = j0; j <= j1; j++) {
        final h = _hash(i + 1000, j - 77);
        if (h % 3 != 0) continue;
        final x = i * kBlock, y = j * kBlock;
        final rng = Random(h);
        final count = 1 + rng.nextInt(3);
        for (var k = 0; k < count; k++) {
          final along =
              kWalkOuter +
              30 +
              rng.nextDouble() * (kBlock - 2 * kWalkOuter - 60);
          final side = rng.nextInt(4);
          final tp = switch (side) {
            0 => Offset(x + along, y + kRoadHalf + 10),
            1 => Offset(x + along, y + kBlock - kRoadHalf - 10),
            2 => Offset(x + kRoadHalf + 10, y + along),
            _ => Offset(x + kBlock - kRoadHalf - 10, y + along),
          };
          _tree(canvas, tp, 18 + rng.nextDouble() * 6, alpha: 0.92);
        }
      }
    }
  }

  void _tree(Canvas canvas, Offset c, double r, {double alpha = 1}) {
    canvas.drawCircle(
      c.translate(r * 0.3, r * 0.3),
      r,
      _fill..color = Colors.black.withValues(alpha: 0.22),
    );
    canvas.drawCircle(
      c,
      r,
      _fill..color = const Color(0xFF2F6B2F).withValues(alpha: alpha),
    );
    canvas.drawCircle(
      c.translate(-r * 0.25, -r * 0.25),
      r * 0.6,
      _fill..color = const Color(0xFF4C8F3A).withValues(alpha: alpha),
    );
    canvas.drawCircle(
      c.translate(-r * 0.35, -r * 0.35),
      r * 0.25,
      _fill..color = const Color(0xFF7DBA5B).withValues(alpha: alpha),
    );
  }

  void _drawMarkings(Canvas canvas, Rect view) {
    final i0 = (view.left / kBlock).floor(), i1 = (view.right / kBlock).ceil();
    final j0 = (view.top / kBlock).floor(), j1 = (view.bottom / kBlock).ceil();
    final dash = Paint()
      ..color = Colors.white.withValues(alpha: 0.7)
      ..strokeWidth = 2;
    final centre = Paint()
      ..color = const Color(0xFFF2C94C)
      ..strokeWidth = 2.5;
    final zebra = Paint()..color = Colors.white.withValues(alpha: 0.75);

    for (var i = i0; i <= i1; i++) {
      final x = i * kBlock;
      for (var j = j0; j < j1; j++) {
        final ya = j * kBlock + kRoadHalf, yb = (j + 1) * kBlock - kRoadHalf;
        // Vertical road segment between two intersections.
        canvas.drawLine(
          Offset(x - 1.5, ya + 14),
          Offset(x - 1.5, yb - 14),
          centre,
        );
        canvas.drawLine(
          Offset(x + 1.5, ya + 14),
          Offset(x + 1.5, yb - 14),
          centre,
        );
        for (final lx in [x - 30.0, x + 30.0]) {
          for (var y = ya + 20; y < yb - 20; y += 26) {
            canvas.drawLine(Offset(lx, y), Offset(lx, y + 12), dash);
          }
        }
        for (final zy in [ya, yb - 12]) {
          for (var zx = x - kRoadHalf + 4; zx < x + kRoadHalf - 4; zx += 10) {
            canvas.drawRect(Rect.fromLTWH(zx, zy, 6, 12), zebra);
          }
        }
      }
    }
    for (var j = j0; j <= j1; j++) {
      final y = j * kBlock;
      for (var i = i0; i < i1; i++) {
        final xa = i * kBlock + kRoadHalf, xb = (i + 1) * kBlock - kRoadHalf;
        canvas.drawLine(
          Offset(xa + 14, y - 1.5),
          Offset(xb - 14, y - 1.5),
          centre,
        );
        canvas.drawLine(
          Offset(xa + 14, y + 1.5),
          Offset(xb - 14, y + 1.5),
          centre,
        );
        for (final ly in [y - 30.0, y + 30.0]) {
          for (var xx = xa + 20; xx < xb - 20; xx += 26) {
            canvas.drawLine(Offset(xx, ly), Offset(xx + 12, ly), dash);
          }
        }
        for (final zx in [xa, xb - 12]) {
          for (var zy = y - kRoadHalf + 4; zy < y + kRoadHalf - 4; zy += 10) {
            canvas.drawRect(Rect.fromLTWH(zx, zy, 12, 6), zebra);
          }
        }
      }
    }
  }

  // ------------------------------------------------------------- vehicles

  void _drawAgent(Canvas canvas, Agent a) {
    canvas.save();
    canvas.translate(a.pos.dx, a.pos.dy);
    canvas.rotate(a.heading);
    switch (a.kind) {
      case AgentKind.car:
        _carBody(canvas, a.length, a.width, a.color, CarShape.sedan);
      case AgentKind.auto:
        _auto(canvas, a);
      case AgentKind.bike:
        _bike(canvas, a);
      case AgentKind.bus:
        _bus(canvas, a);
      case AgentKind.truck:
        _truck(canvas, a);
      case AgentKind.pedestrian:
        _pedestrian(canvas, a);
      case AgentKind.cow:
        _cow(canvas, a);
    }
    canvas.restore();
  }

  void _drawPlayer(Canvas canvas, PlayerCar p) {
    canvas.save();
    canvas.translate(p.pos.dx, p.pos.dy);
    canvas.rotate(p.heading);
    // Headlight cones.
    final cone = Path()
      ..moveTo(p.length / 2, -p.width / 2 + 3)
      ..lineTo(p.length / 2 + 70, -p.width / 2 - 14)
      ..lineTo(p.length / 2 + 70, p.width / 2 + 14)
      ..lineTo(p.length / 2, p.width / 2 - 3)
      ..close();
    canvas.drawPath(cone, _fill..color = const Color(0x22FFF8E1));
    _carBody(
      canvas,
      p.length,
      p.width,
      p.spec.color,
      p.spec.shape,
      player: true,
    );
    canvas.restore();
  }

  /// Generic top-down car facing +x, centred on the origin.
  static void _carBody(
    Canvas canvas,
    double l,
    double w,
    Color color,
    CarShape shape, {
    bool player = false,
  }) {
    final hl = l / 2, hw = w / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(-hl + 3, -hw + 3, hl + 3, hw + 3),
        const Radius.circular(6),
      ),
      _fill..color = Colors.black.withValues(alpha: 0.3),
    );
    final body = RRect.fromRectAndRadius(
      Rect.fromLTRB(-hl, -hw, hl, hw),
      Radius.circular(shape == CarShape.supercar ? 9 : 5),
    );
    canvas.drawRRect(body, _fill..color = color);
    canvas.drawRRect(
      body,
      _stroke
        ..color = Color.lerp(color, Colors.black, 0.35)!
        ..strokeWidth = 1.2,
    );
    final glass = const Color(0xFF233142);
    // Windscreen and roof proportions per silhouette.
    final (wsFront, roofFront, roofBack, rearBack) = switch (shape) {
      CarShape.hatch => (0.42, 0.18, -0.36, -0.46),
      CarShape.suv => (0.40, 0.22, -0.44, -0.47),
      CarShape.sports => (0.34, 0.08, -0.22, -0.34),
      CarShape.supercar => (0.30, 0.04, -0.16, -0.30),
      _ => (0.36, 0.14, -0.24, -0.38),
    };
    final ws = Path()
      ..moveTo(l * wsFront, -hw + 2.5)
      ..lineTo(l * wsFront, hw - 2.5)
      ..lineTo(l * roofFront, hw - 3.5)
      ..lineTo(l * roofFront, -hw + 3.5)
      ..close();
    canvas.drawPath(ws, _fill..color = glass);
    final rear = Path()
      ..moveTo(l * roofBack, -hw + 3.5)
      ..lineTo(l * roofBack, hw - 3.5)
      ..lineTo(l * rearBack, hw - 2.5)
      ..lineTo(l * rearBack, -hw + 2.5)
      ..close();
    canvas.drawPath(rear, _fill..color = glass);
    final roof = Rect.fromLTRB(
      l * roofBack,
      -hw + 3.5,
      l * roofFront,
      hw - 3.5,
    );
    canvas.drawRect(
      roof,
      _fill..color = Color.lerp(color, Colors.white, 0.12)!,
    );
    if (shape == CarShape.suv) {
      for (final y in [-hw + 4.5, hw - 4.5]) {
        canvas.drawLine(
          Offset(roof.left, y),
          Offset(roof.right, y),
          _stroke
            ..color = Colors.black54
            ..strokeWidth = 1.5,
        );
      }
    }
    if (shape == CarShape.sports || shape == CarShape.supercar) {
      canvas.drawRect(
        Rect.fromLTRB(-hl + 1, -1.5, hl - 1, 1.5),
        _fill..color = Colors.white.withValues(alpha: 0.6),
      );
    }
    // Lights.
    for (final y in [-hw + 3, hw - 3]) {
      canvas.drawCircle(
        Offset(hl - 1.5, y),
        2,
        _fill..color = const Color(0xFFFFF59D),
      );
      canvas.drawCircle(
        Offset(-hl + 1.5, y),
        1.8,
        _fill..color = const Color(0xFFE53935),
      );
    }
    // Mirrors.
    for (final y in [-hw - 1.5, hw + 1.5]) {
      canvas.drawCircle(Offset(l * wsFront - 1, y), 1.8, _fill..color = color);
    }
    if (player) {
      canvas.drawRRect(
        body.inflate(2.5),
        _stroke
          ..color = Colors.white.withValues(alpha: 0.85)
          ..strokeWidth = 1.5,
      );
    }
  }

  void _auto(Canvas canvas, Agent a) {
    final hl = a.length / 2, hw = a.width / 2;
    final shape = Path()
      ..moveTo(-hl, -hw)
      ..lineTo(hl * 0.3, -hw)
      ..quadraticBezierTo(hl, -hw * 0.5, hl, 0)
      ..quadraticBezierTo(hl, hw * 0.5, hl * 0.3, hw)
      ..lineTo(-hl, hw)
      ..close();
    canvas.drawPath(
      shape.shift(const Offset(2.5, 2.5)),
      _fill..color = Colors.black26,
    );
    canvas.drawPath(shape, _fill..color = a.color);
    // Yellow canopy over the passenger area.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(-hl + 1, -hw + 1.5, hl * 0.35, hw - 1.5),
        const Radius.circular(4),
      ),
      _fill..color = const Color(0xFFFFD600),
    );
    canvas.drawLine(
      Offset(-hl + 4, 0),
      Offset(hl * 0.3, 0),
      _stroke
        ..color = const Color(0xFFE6B800)
        ..strokeWidth = 1,
    );
    canvas.drawCircle(
      Offset(hl - 2, 0),
      1.8,
      _fill..color = const Color(0xFFFFF59D),
    );
  }

  void _bike(Canvas canvas, Agent a) {
    final hl = a.length / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(-hl + 2, -2, hl + 2, 4),
        const Radius.circular(3),
      ),
      _fill..color = Colors.black26,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(-hl, -3, hl, 3),
        const Radius.circular(3),
      ),
      _fill..color = a.color,
    );
    canvas.drawLine(
      Offset(hl * 0.55, -6),
      Offset(hl * 0.55, 6),
      _stroke
        ..color = Colors.black87
        ..strokeWidth = 1.5,
    );
    // Rider (and sometimes a pillion).
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 0), width: 7, height: 12),
      _fill..color = a.accent,
    );
    canvas.drawCircle(
      const Offset(1, 0),
      3.4,
      _fill..color = const Color(0xFF263238),
    );
    if (a.seed % 3 == 0) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(-hl * 0.55, 0), width: 6, height: 11),
        _fill..color = const Color(0xFFE91E63),
      );
      canvas.drawCircle(
        Offset(-hl * 0.5, 0),
        2.8,
        _fill..color = const Color(0xFF3E2723),
      );
    }
  }

  void _bus(Canvas canvas, Agent a) {
    final hl = a.length / 2, hw = a.width / 2;
    final r = Rect.fromLTRB(-hl, -hw, hl, hw);
    canvas.drawRect(r.shift(const Offset(4, 4)), _fill..color = Colors.black26);
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(4)),
      _fill..color = a.color,
    );
    canvas.drawRect(
      Rect.fromLTRB(-hl + 4, -hw + 4, hl - 8, hw - 4),
      _fill..color = Color.lerp(a.color, Colors.white, 0.75)!,
    );
    canvas.drawRect(
      Rect.fromLTRB(-10, -7, 12, 7),
      _fill..color = const Color(0xFF9E9E9E),
    );
    canvas.drawRect(
      Rect.fromLTRB(hl - 6, -hw + 2, hl - 1, hw - 2),
      _fill..color = const Color(0xFF233142),
    );
  }

  void _truck(Canvas canvas, Agent a) {
    final hl = a.length / 2, hw = a.width / 2;
    final cab = Rect.fromLTRB(hl - 18, -hw + 1, hl, hw - 1);
    final box = Rect.fromLTRB(-hl, -hw, hl - 20, hw);
    canvas.drawRect(
      box.shift(const Offset(4, 4)),
      _fill..color = Colors.black26,
    );
    // Painted truck: bands of colour over the cargo tarp.
    const bands = [
      Color(0xFFE53935),
      Color(0xFFFFEB3B),
      Color(0xFF43A047),
      Color(0xFF1E88E5),
      Color(0xFFFF9800),
    ];
    final bw = box.width / bands.length;
    for (var k = 0; k < bands.length; k++) {
      canvas.drawRect(
        Rect.fromLTWH(box.left + k * bw, box.top, bw + 0.5, box.height),
        _fill..color = bands[k],
      );
    }
    canvas.drawRect(box.deflate(4), _fill..color = const Color(0xFF6D4C41));
    canvas.drawRRect(
      RRect.fromRectAndRadius(cab, const Radius.circular(3)),
      _fill..color = a.color,
    );
    canvas.drawRect(
      Rect.fromLTRB(hl - 8, -hw + 3, hl - 2, hw - 3),
      _fill..color = const Color(0xFF233142),
    );
  }

  void _pedestrian(Canvas canvas, Agent a) {
    final swing = sin(a.life * 9 + a.seed) * (a.speed > 1 ? 3 : 0);
    canvas.scale(1.35);
    canvas.drawCircle(const Offset(1.5, 1.5), 5, _fill..color = Colors.black26);
    canvas.drawLine(
      Offset(swing, -4),
      Offset(-swing, -4),
      _stroke
        ..color = const Color(0xFF8D5524)
        ..strokeWidth = 2,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 6, height: 10),
      _fill..color = a.color,
    );
    canvas.drawCircle(
      const Offset(0.5, 0),
      2.6,
      _fill..color = const Color(0xFF2B1B10),
    );
  }

  void _cow(Canvas canvas, Agent a) {
    final hl = a.length / 2, hw = a.width / 2;
    canvas.drawOval(
      Rect.fromLTRB(-hl + 3, -hw + 3, hl - 5, hw + 3),
      _fill..color = Colors.black26,
    );
    canvas.drawOval(
      Rect.fromLTRB(-hl, -hw, hl - 8, hw),
      _fill..color = a.color,
    );
    canvas.drawCircle(
      Offset(-hl * 0.3, -2),
      3.5,
      _fill..color = const Color(0xFF5D4037).withValues(alpha: 0.5),
    );
    canvas.drawOval(
      Rect.fromLTRB(hl - 12, -4.5, hl, 4.5),
      _fill..color = Color.lerp(a.color, Colors.black, 0.1)!,
    );
    for (final y in [-5.5, 5.5]) {
      canvas.drawLine(
        Offset(hl - 9, y * 0.6),
        Offset(hl - 6, y),
        _stroke
          ..color = const Color(0xFFD7CCC8)
          ..strokeWidth = 1.5,
      );
    }
    canvas.drawLine(
      Offset(-hl, 0),
      Offset(-hl - 5, sin(a.life * 2) * 2),
      _stroke
        ..color = a.color
        ..strokeWidth = 1.2,
    );
  }

  void _drawBubble(Canvas canvas, Bubble b, Offset at) {
    final alpha = (b.ttl / 0.4).clamp(0.0, 1.0);
    final tp = TextPainter(
      text: TextSpan(
        text: b.text,
        style: TextStyle(
          color: const Color(0xFF1A1A1A).withValues(alpha: alpha),
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final r = Rect.fromCenter(
      center: at.translate(0, -26),
      width: tp.width + 14,
      height: tp.height + 8,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(10)),
      _fill..color = b.color.withValues(alpha: 0.92 * alpha),
    );
    final tail = Path()
      ..moveTo(r.center.dx - 5, r.bottom)
      ..lineTo(r.center.dx, r.bottom + 6)
      ..lineTo(r.center.dx + 5, r.bottom)
      ..close();
    canvas.drawPath(
      tail,
      _fill..color = b.color.withValues(alpha: 0.92 * alpha),
    );
    tp.paint(canvas, Offset(r.left + 7, r.top + 4));
  }

  @override
  bool shouldRepaint(covariant CityPainter oldDelegate) => true;
}

/// Exposed so the garage can preview cars with the same art.
void paintTopDownCar(Canvas canvas, CarSpec spec) => CityPainter._carBody(
  canvas,
  spec.length,
  spec.width,
  spec.color,
  spec.shape,
  player: false,
);
