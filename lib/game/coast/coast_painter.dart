import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../cars.dart';
import 'coast_world.dart';

/// Side / three-quarter view of a coastal road at golden hour.
class CoastPainter extends CustomPainter {
  CoastPainter(this.world, {required Listenable repaint})
    : super(repaint: repaint);

  final CoastWorld world;

  static final _fill = Paint()..isAntiAlias = true;
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..isAntiAlias = true
    ..strokeCap = StrokeCap.round;

  late double _scale;
  late double _carX;
  late double _groundBase; // screen y of road edge at camera height
  late double _roadDepth;

  double _layerToScreen(double u, double parallax) =>
      _carX + (u - world.x * parallax) * _scale;

  double _groundY(double wx) =>
      _groundBase - (terrainHeight(wx) - world.cameraY) * _scale;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    _scale = h / 340;
    _carX = w * 0.33;
    _groundBase = h * 0.80;
    _roadDepth = 64 * _scale;
    final horizon = h * 0.40;

    _sky(canvas, size, horizon);
    _sea(canvas, size, horizon);
    _beach(canvas, size, horizon);
    _landmarks(canvas, size);
    _palms(canvas, size, 0.78, 520, h * 0.62, 0.8);
    _road(canvas, size);
    _vehicles(canvas, size);
    _embankment(canvas, size);
    _foreground(canvas, size);
  }

  // ------------------------------------------------------------------ sky

  void _sky(Canvas canvas, Size size, double horizon) {
    final rect = Rect.fromLTWH(0, 0, size.width, horizon + 2);
    canvas.drawRect(
      rect,
      _fill
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF5DB7F0), Color(0xFFA6D9F2), Color(0xFFFFE0B0)],
          stops: [0, 0.6, 1],
        ).createShader(rect),
    );
    _fill.shader = null;

    final sun = Offset(size.width * 0.78, horizon * 0.42);
    canvas.drawCircle(
      sun,
      horizon * 0.5,
      _fill
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFF3C4).withValues(alpha: 0.9),
            const Color(0xFFFFE0B0).withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: sun, radius: horizon * 0.5)),
    );
    _fill.shader = null;
    canvas.drawCircle(
      sun,
      horizon * 0.11,
      _fill..color = const Color(0xFFFFF8E1),
    );

    // Clouds drift slowly regardless of speed.
    for (var k = 0; k < 6; k++) {
      final span = size.width + 300;
      final cx = (k * 260.0 - world.x * 0.04 * _scale - world.time * 6) % span;
      final cy = horizon * (0.18 + 0.12 * ((k * 37) % 5) / 5);
      _cloud(canvas, Offset(cx - 150, cy), 0.7 + (k % 3) * 0.25);
    }

    // Birds.
    for (var k = 0; k < 3; k++) {
      final bx =
          (size.width * 0.5 + k * 40 - world.time * 18 - world.x * 0.05) %
              (size.width + 200) -
          100;
      final by = horizon * 0.35 + sin(world.time * 0.8 + k) * 6 + k * 10;
      final flap = sin(world.time * 8 + k * 2) * 4;
      final path = Path()
        ..moveTo(bx - 8, by - flap)
        ..quadraticBezierTo(bx - 4, by - 3, bx, by)
        ..quadraticBezierTo(bx + 4, by - 3, bx + 8, by - flap);
      canvas.drawPath(
        path,
        _stroke
          ..color = const Color(0xFF37474F)
          ..strokeWidth = 1.6,
      );
    }
  }

  void _cloud(Canvas canvas, Offset c, double s) {
    final p = _fill..color = Colors.white.withValues(alpha: 0.85);
    canvas.drawOval(
      Rect.fromCenter(center: c, width: 120 * s, height: 26 * s),
      p,
    );
    canvas.drawCircle(c.translate(-18 * s, -10 * s), 18 * s, p);
    canvas.drawCircle(c.translate(10 * s, -14 * s), 22 * s, p);
  }

  // ------------------------------------------------------------------ sea

  void _sea(Canvas canvas, Size size, double horizon) {
    final seaRect = Rect.fromLTRB(0, horizon, size.width, size.height);
    canvas.drawRect(
      seaRect,
      _fill
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3FA7C9), Color(0xFF1E7FA8), Color(0xFF18A4B0)],
        ).createShader(seaRect),
    );
    _fill.shader = null;

    // Distant islands.
    for (var k = -1; k < 4; k++) {
      final u = ((world.x * 0.06 / 900).floor() + k) * 900.0;
      final sx = _layerToScreen(u, 0.06);
      final r = Random(u.toInt() * 7 + 3);
      if (r.nextDouble() < 0.4) continue;
      final wdt = (120 + r.nextDouble() * 220) * _scale * 0.5;
      final hgt = (14 + r.nextDouble() * 26) * _scale * 0.5;
      final island = Path()
        ..moveTo(sx - wdt, horizon + 1)
        ..quadraticBezierTo(
          sx - wdt * 0.3,
          horizon - hgt * 1.4,
          sx,
          horizon - hgt,
        )
        ..quadraticBezierTo(
          sx + wdt * 0.5,
          horizon - hgt * 0.6,
          sx + wdt,
          horizon + 1,
        )
        ..close();
      canvas.drawPath(
        island,
        _fill..color = const Color(0xFF4E8A86).withValues(alpha: 0.75),
      );
    }

    // Sun glitter on the water.
    final rng = Random(5);
    for (var k = 0; k < 40; k++) {
      final gx =
          size.width * 0.78 + (rng.nextDouble() - 0.5) * size.width * 0.35;
      final gy = horizon + 4 + rng.nextDouble() * size.height * 0.16;
      final a = (sin(world.time * 3 + k) + 1) / 2;
      canvas.drawLine(
        Offset(gx - 6, gy),
        Offset(gx + 6, gy),
        _stroke
          ..color = Colors.white.withValues(alpha: 0.5 * a)
          ..strokeWidth = 1.4,
      );
    }

    // Sailboats.
    for (var k = -1; k < 3; k++) {
      final u = ((world.x * 0.14 / 700).floor() + k) * 700.0;
      final r = Random(u.toInt() + 11);
      if (r.nextDouble() < 0.45) continue;
      final drift = sin(world.time * 0.2 + k) * 20;
      final sx = _layerToScreen(u + r.nextDouble() * 400 + drift, 0.14);
      final sy = horizon + 10 + r.nextDouble() * size.height * 0.08;
      final hull = Path()
        ..moveTo(sx - 14, sy)
        ..lineTo(sx + 14, sy)
        ..lineTo(sx + 9, sy + 5)
        ..lineTo(sx - 9, sy + 5)
        ..close();
      canvas.drawPath(hull, _fill..color = const Color(0xFF5D4037));
      final sail = Path()
        ..moveTo(sx, sy - 1)
        ..lineTo(sx, sy - 26)
        ..lineTo(sx + 13, sy - 2)
        ..close();
      canvas.drawPath(
        sail,
        _fill..color = r.nextBool() ? Colors.white : const Color(0xFFFFCC80),
      );
    }

    // Wave lines.
    for (var row = 0; row < 6; row++) {
      final y = horizon + 18 + row * size.height * 0.035;
      final par = 0.2 + row * 0.05;
      final phase = world.x * par * _scale + world.time * 20;
      for (var k = -1; k < 14; k++) {
        final x = (k * 90 - phase) % (size.width + 180) - 90;
        canvas.drawLine(
          Offset(x, y),
          Offset(x + 30 + row * 4, y),
          _stroke
            ..color = Colors.white.withValues(alpha: 0.18 + row * 0.03)
            ..strokeWidth = 1.5,
        );
      }
    }
  }

  // ---------------------------------------------------------------- beach

  void _beach(Canvas canvas, Size size, double horizon) {
    const par = 0.45;
    final top = size.height * 0.58;
    final shore = Path()..moveTo(0, size.height);
    final foam = Path();
    for (var sx = 0.0; sx <= size.width + 8; sx += 8) {
      final u = world.x * par + (sx - _carX) / _scale;
      final y = top + sin(u / 140) * 6 + sin(u / 53) * 3;
      shore.lineTo(sx, y);
      final fy = y - 3 + sin(world.time * 1.6 + u / 40) * 2.2;
      if (sx == 0) {
        foam.moveTo(sx, fy);
      } else {
        foam.lineTo(sx, fy);
      }
    }
    shore
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(shore, _fill..color = const Color(0xFFF1D9A6));
    canvas.drawPath(
      foam,
      _stroke
        ..color = Colors.white.withValues(alpha: 0.85)
        ..strokeWidth = 3,
    );
    // Wet-sand band.
    canvas.drawRect(
      Rect.fromLTWH(0, top + 6, size.width, 8),
      _fill..color = const Color(0xFFD9BC85).withValues(alpha: 0.6),
    );

    // Beach umbrellas and people dots.
    for (var k = -1; k < 6; k++) {
      final u = ((world.x * par / 360).floor() + k) * 360.0;
      final r = Random(u.toInt() * 3 + 1);
      if (r.nextDouble() < 0.5) continue;
      final sx = _layerToScreen(u + r.nextDouble() * 200, par);
      final sy = top + 22 + r.nextDouble() * 16;
      final col = [
        Colors.red,
        Colors.orange,
        Colors.blue,
        Colors.pink,
        Colors.teal,
      ][r.nextInt(5)];
      canvas.drawLine(
        Offset(sx, sy),
        Offset(sx, sy - 22),
        _stroke
          ..color = Colors.brown.shade300
          ..strokeWidth = 1.5,
      );
      canvas.drawPath(
        Path()
          ..moveTo(sx - 15, sy - 18)
          ..quadraticBezierTo(sx, sy - 34, sx + 15, sy - 18)
          ..close(),
        _fill..color = col,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(sx + 6, sy + 2), width: 16, height: 5),
        _fill..color = col.shade100,
      );
    }
  }

  // ------------------------------------------------------------- landmarks

  void _landmarks(Canvas canvas, Size size) {
    const par = kLandmarkParallax;
    final baseY = size.height * 0.62;
    final cur = (world.x * par / kLandmarkSpacing).floor();
    for (var idx = cur - 1; idx <= cur + 2; idx++) {
      if (idx < 1) continue;
      final sx = _layerToScreen(idx * kLandmarkSpacing, par);
      if (sx < -300 || sx > size.width + 300) continue;
      switch (kLandmarks[idx % kLandmarks.length].type) {
        case 0:
          _lighthouse(canvas, Offset(sx, baseY));
        case 1:
          _village(canvas, Offset(sx, baseY));
        case 2:
          for (var k = -2; k <= 2; k++) {
            _palm(
              canvas,
              Offset(sx + k * 34 * _scale * 0.6, baseY + (k.isEven ? 0 : 6)),
              0.95 + (k.abs() % 2) * 0.15,
              k * 0.08,
            );
          }
        case 3:
          _cove(canvas, Offset(sx, baseY));
        case 4:
          _fort(canvas, Offset(sx, baseY));
        default:
          _shacks(canvas, Offset(sx, baseY));
      }
    }
  }

  void _lighthouse(Canvas canvas, Offset b) {
    final s = _scale * 0.9;
    canvas.drawPath(
      Path()
        ..moveTo(b.dx - 40 * s, b.dy)
        ..quadraticBezierTo(b.dx, b.dy - 26 * s, b.dx + 40 * s, b.dy)
        ..close(),
      _fill..color = const Color(0xFF7D6E5D),
    );
    final tower = Path()
      ..moveTo(b.dx - 11 * s, b.dy - 12 * s)
      ..lineTo(b.dx - 7 * s, b.dy - 100 * s)
      ..lineTo(b.dx + 7 * s, b.dy - 100 * s)
      ..lineTo(b.dx + 11 * s, b.dy - 12 * s)
      ..close();
    canvas.drawPath(tower, _fill..color = Colors.white);
    canvas.save();
    canvas.clipPath(tower);
    for (var k = 0; k < 4; k++) {
      canvas.drawRect(
        Rect.fromLTWH(b.dx - 12 * s, b.dy - (30 + k * 22) * s, 24 * s, 11 * s),
        _fill..color = const Color(0xFFD32F2F),
      );
    }
    canvas.restore();
    canvas.drawRect(
      Rect.fromLTWH(b.dx - 8 * s, b.dy - 112 * s, 16 * s, 12 * s),
      _fill..color = const Color(0xFFFFF59D),
    );
    canvas.drawPath(
      Path()
        ..moveTo(b.dx - 10 * s, b.dy - 112 * s)
        ..lineTo(b.dx, b.dy - 122 * s)
        ..lineTo(b.dx + 10 * s, b.dy - 112 * s)
        ..close(),
      _fill..color = const Color(0xFFB71C1C),
    );
  }

  void _hut(Canvas canvas, Offset b, double s, Color wall) {
    canvas.drawRect(
      Rect.fromLTWH(b.dx - 14 * s, b.dy - 18 * s, 28 * s, 18 * s),
      _fill..color = wall,
    );
    canvas.drawRect(
      Rect.fromLTWH(b.dx - 4 * s, b.dy - 12 * s, 8 * s, 12 * s),
      _fill..color = const Color(0xFF4E342E),
    );
    canvas.drawPath(
      Path()
        ..moveTo(b.dx - 19 * s, b.dy - 16 * s)
        ..lineTo(b.dx, b.dy - 32 * s)
        ..lineTo(b.dx + 19 * s, b.dy - 16 * s)
        ..close(),
      _fill..color = const Color(0xFFA1887F),
    );
  }

  void _village(Canvas canvas, Offset b) {
    final s = _scale * 0.8;
    _hut(canvas, b.translate(-50 * s, 0), s, const Color(0xFF80CBC4));
    _hut(canvas, b, s * 1.1, const Color(0xFFFFCC80));
    _hut(canvas, b.translate(52 * s, 2), s, const Color(0xFFF48FB1));
    // Boats pulled up on the sand, nets drying.
    for (final dx in [-90.0, 95.0]) {
      final p = b.translate(dx * s, 10 * s);
      canvas.drawPath(
        Path()
          ..moveTo(p.dx - 22 * s, p.dy - 6 * s)
          ..quadraticBezierTo(p.dx, p.dy + 6 * s, p.dx + 22 * s, p.dy - 6 * s)
          ..close(),
        _fill..color = const Color(0xFF1565C0),
      );
    }
  }

  void _cove(Canvas canvas, Offset b) {
    final s = _scale;
    canvas.drawPath(
      Path()
        ..moveTo(b.dx - 90 * s, b.dy)
        ..lineTo(b.dx - 60 * s, b.dy - 50 * s)
        ..lineTo(b.dx - 20 * s, b.dy - 62 * s)
        ..lineTo(b.dx + 10 * s, b.dy - 30 * s)
        ..lineTo(b.dx + 40 * s, b.dy)
        ..close(),
      _fill..color = const Color(0xFF8D7B68),
    );
    canvas.drawPath(
      Path()
        ..moveTo(b.dx - 60 * s, b.dy - 50 * s)
        ..lineTo(b.dx - 20 * s, b.dy - 62 * s)
        ..lineTo(b.dx - 30 * s, b.dy - 40 * s)
        ..close(),
      _fill..color = const Color(0xFFA89580),
    );
    // A bench to watch the sunset.
    canvas.drawRect(
      Rect.fromLTWH(b.dx + 50 * s, b.dy - 8 * s, 24 * s, 3 * s),
      _fill..color = const Color(0xFF6D4C41),
    );
  }

  void _fort(Canvas canvas, Offset b) {
    final s = _scale * 0.85;
    const stone = Color(0xFFA1887F);
    canvas.drawRect(
      Rect.fromLTWH(b.dx - 80 * s, b.dy - 40 * s, 160 * s, 40 * s),
      _fill..color = stone,
    );
    for (final dx in [-80.0, 50.0]) {
      canvas.drawRect(
        Rect.fromLTWH(b.dx + dx * s, b.dy - 62 * s, 30 * s, 62 * s),
        _fill..color = const Color(0xFF8D6E63),
      );
    }
    for (var k = 0; k < 8; k++) {
      canvas.drawRect(
        Rect.fromLTWH(b.dx + (-78 + k * 20) * s, b.dy - 47 * s, 10 * s, 7 * s),
        _fill..color = stone,
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(b.dx - 10 * s, b.dy)
        ..lineTo(b.dx - 10 * s, b.dy - 18 * s)
        ..quadraticBezierTo(b.dx, b.dy - 28 * s, b.dx + 10 * s, b.dy - 18 * s)
        ..lineTo(b.dx + 10 * s, b.dy)
        ..close(),
      _fill..color = const Color(0xFF4E342E),
    );
    canvas.drawLine(
      Offset(b.dx + 65 * s, b.dy - 62 * s),
      Offset(b.dx + 65 * s, b.dy - 84 * s),
      _stroke
        ..color = Colors.brown
        ..strokeWidth = 1.5,
    );
    canvas.drawRect(
      Rect.fromLTWH(b.dx + 65 * s, b.dy - 84 * s, 14 * s, 8 * s),
      _fill..color = const Color(0xFFFF6F00),
    );
  }

  void _shacks(Canvas canvas, Offset b) {
    final s = _scale * 0.85;
    for (var k = 0; k < 3; k++) {
      final p = b.translate((k - 1) * 60 * s, 0);
      canvas.drawRect(
        Rect.fromLTWH(p.dx - 20 * s, p.dy - 22 * s, 40 * s, 22 * s),
        _fill..color = const Color(0xFFBCAAA4),
      );
      canvas.drawPath(
        Path()
          ..moveTo(p.dx - 26 * s, p.dy - 20 * s)
          ..lineTo(p.dx, p.dy - 36 * s)
          ..lineTo(p.dx + 26 * s, p.dy - 20 * s)
          ..close(),
        _fill..color = const Color(0xFFD7B56D),
      );
      // Fairy lights.
      for (var l = 0; l < 6; l++) {
        final on = ((world.time * 2).floor() + l + k) % 2 == 0;
        canvas.drawCircle(
          Offset(p.dx - 18 * s + l * 7 * s, p.dy - 18 * s),
          1.6 * s,
          _fill..color = on ? const Color(0xFFFFEB3B) : const Color(0xFFFF7043),
        );
      }
    }
  }

  // ---------------------------------------------------------------- palms

  void _palms(
    Canvas canvas,
    Size size,
    double par,
    double spacing,
    double baseY,
    double scale,
  ) {
    for (var k = -1; k < 6; k++) {
      final u = ((world.x * par / spacing).floor() + k) * spacing;
      final r = Random(u.toInt() * 13 + 7);
      final count = 1 + r.nextInt(3);
      for (var c = 0; c < count; c++) {
        final sx = _layerToScreen(u + r.nextDouble() * spacing * 0.8, par);
        if (sx < -120 || sx > size.width + 120) continue;
        _palm(
          canvas,
          Offset(sx, baseY + r.nextDouble() * 14),
          scale * (0.8 + r.nextDouble() * 0.4),
          (r.nextDouble() - 0.5) * 0.4,
        );
      }
    }
  }

  void _palm(Canvas canvas, Offset base, double s, double lean) {
    final sc = _scale * s;
    final top = base.translate(lean * 60 * sc + 14 * sc, -95 * sc);
    final trunk = Path()
      ..moveTo(base.dx, base.dy)
      ..quadraticBezierTo(
        base.dx + lean * 10 * sc - 8 * sc,
        base.dy - 50 * sc,
        top.dx,
        top.dy,
      );
    canvas.drawPath(
      trunk,
      _stroke
        ..color = const Color(0xFF8D6E4A)
        ..strokeWidth = 6 * sc,
    );
    final sway = sin(world.time * 1.2 + base.dx * 0.01) * 0.06;
    for (var k = 0; k < 7; k++) {
      final ang = -pi + k * pi / 6 + sway;
      final len = 46 * sc;
      final tip = top + Offset(cos(ang), sin(ang) * 0.6 + 0.55) * len;
      final mid =
          top + Offset(cos(ang) * len * 0.55, sin(ang) * len * 0.45 - 10 * sc);
      final leaf = Path()
        ..moveTo(top.dx, top.dy)
        ..quadraticBezierTo(mid.dx, mid.dy - 6 * sc, tip.dx, tip.dy)
        ..quadraticBezierTo(mid.dx, mid.dy + 4 * sc, top.dx, top.dy + 2 * sc);
      canvas.drawPath(
        leaf,
        _fill
          ..color = k.isEven
              ? const Color(0xFF2E7D32)
              : const Color(0xFF43A047),
      );
    }
    for (final d in [
      const Offset(-3, 3),
      const Offset(3, 4),
      const Offset(0, 6),
    ]) {
      canvas.drawCircle(
        top + d * sc,
        3.2 * sc,
        _fill..color = const Color(0xFF5D4037),
      );
    }
  }

  // ----------------------------------------------------------------- road

  void _road(Canvas canvas, Size size) {
    final far = Path(), near = Path();
    final pts = <Offset>[];
    for (var sx = -10.0; sx <= size.width + 10; sx += 6) {
      final wx = world.x + (sx - _carX) / _scale;
      pts.add(Offset(sx, _groundY(wx)));
    }
    near.moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts) {
      near.lineTo(p.dx, p.dy);
    }
    far.moveTo(pts.last.dx, pts.last.dy - _roadDepth);
    for (final p in pts.reversed) {
      far.lineTo(p.dx, p.dy - _roadDepth);
    }
    final surface = Path()
      ..addPath(near, Offset.zero)
      ..extendWithPath(far, Offset.zero)
      ..close();

    // Sea wall below the far edge.
    canvas.drawPath(
      Path()
        ..addPolygon([for (final p in pts) p.translate(0, -_roadDepth)], false)
        ..lineTo(size.width + 10, pts.last.dy - _roadDepth - 8 * _scale)
        ..lineTo(-10, pts.first.dy - _roadDepth - 8 * _scale)
        ..close(),
      _fill..color = const Color(0xFFBDB6A8),
    );
    canvas.drawPath(surface, _fill..color = const Color(0xFF55585E));

    // Guard rail posts on the sea side.
    final postGap = 60.0;
    final first = ((world.x - _carX / _scale) / postGap).floor();
    for (var k = first; k < first + size.width / _scale / postGap + 2; k++) {
      final wx = k * postGap;
      final sx = _carX + (wx - world.x) * _scale;
      final gy = _groundY(wx) - _roadDepth;
      canvas.drawLine(
        Offset(sx, gy),
        Offset(sx, gy - 9 * _scale),
        _stroke
          ..color = const Color(0xFFECEFF1)
          ..strokeWidth = 2 * _scale,
      );
    }
    canvas.drawPath(
      Path()..addPolygon([
        for (final p in pts) p.translate(0, -_roadDepth - 8 * _scale),
      ], false),
      _stroke
        ..color = const Color(0xFFCFD8DC)
        ..strokeWidth = 2.2 * _scale,
    );

    // Lane markings: dashed centre, solid edges.
    final dashGap = 40.0;
    final firstDash = ((world.x - _carX / _scale) / dashGap).floor();
    for (
      var k = firstDash;
      k < firstDash + size.width / _scale / dashGap + 2;
      k++
    ) {
      if (k.isOdd) continue;
      final wa = k * dashGap, wb = wa + dashGap * 0.9;
      final a = Offset(
        _carX + (wa - world.x) * _scale,
        _groundY(wa) - _roadDepth * 0.5,
      );
      final b = Offset(
        _carX + (wb - world.x) * _scale,
        _groundY(wb) - _roadDepth * 0.5,
      );
      canvas.drawLine(
        a,
        b,
        _stroke
          ..color = Colors.white.withValues(alpha: 0.85)
          ..strokeWidth = 2 * _scale,
      );
    }
    for (final f in [0.08, 0.92]) {
      canvas.drawPath(
        Path()..addPolygon([
          for (final p in pts) p.translate(0, -_roadDepth * f),
        ], false),
        _stroke
          ..color = const Color(0xFFF2C94C).withValues(alpha: 0.85)
          ..strokeWidth = 1.5 * _scale,
      );
    }
  }

  double _laneY(double wx, double laneT) =>
      _groundY(wx) - _roadDepth * (0.26 + 0.48 * laneT);

  void _vehicles(Canvas canvas, Size size) {
    final items = <(double, void Function())>[];
    for (final t in world.traffic) {
      final sx = _carX + (t.x - world.x) * _scale;
      if (sx < -200 || sx > size.width + 200) continue;
      items.add((t.lane.toDouble(), () => _drawTraffic(canvas, t, sx)));
    }
    items.add((world.laneT, () => _drawPlayer(canvas)));
    // Far lane first.
    items.sort((a, b) => b.$1.compareTo(a.$1));
    for (final i in items) {
      i.$2();
    }
  }

  void _drawPlayer(Canvas canvas) {
    final y = _laneY(world.x, world.laneT) - world.bob * _scale * 0.3;
    final laneScale = 1 - 0.1 * world.laneT;
    final pos = Offset(_carX, y);
    for (final r in world.hornRings) {
      final t = r / 0.7;
      canvas.drawCircle(
        pos.translate(
          world.spec.length * kSideCarScale * _scale * 0.5,
          -14 * _scale,
        ),
        10 + t * 60,
        _stroke
          ..color = Colors.white.withValues(alpha: 0.7 * (1 - t))
          ..strokeWidth = 2.5,
      );
    }
    paintSideCar(
      canvas,
      pos,
      world.spec.length * _scale * laneScale * kSideCarScale,
      world.spec.shape,
      world.spec.color,
      world.wheelAngle,
      -world.tilt,
    );
  }

  void _drawTraffic(Canvas canvas, CoastTraffic t, double sx) {
    final laneScale = 1 - 0.1 * t.lane;
    final y = _laneY(t.x, t.lane.toDouble());
    final tilt = -atan(terrainSlope(t.x));
    final len = t.length * _scale * laneScale * kSideCarScale;
    final color = Color(t.colorValue);
    canvas.save();
    canvas.translate(sx, y);
    if (t.v < 0) canvas.scale(-1, 1);
    switch (t.kind) {
      case CoastTrafficKind.car:
        paintSideCar(
          canvas,
          Offset.zero,
          len,
          t.shape,
          color,
          t.wheel.abs(),
          t.v < 0 ? -tilt : tilt,
        );
      case CoastTrafficKind.bus:
        _sideBus(canvas, len, color, t.wheel.abs(), t.v < 0 ? -tilt : tilt);
      case CoastTrafficKind.cyclist:
      case CoastTrafficKind.scooter:
        _sideTwoWheeler(
          canvas,
          len,
          color,
          t.wheel,
          t.kind == CoastTrafficKind.scooter,
        );
    }
    canvas.restore();
  }

  void _sideBus(
    Canvas canvas,
    double len,
    Color color,
    double wheel,
    double tilt,
  ) {
    canvas.save();
    canvas.rotate(tilt);
    final h = len * 0.3;
    final r = len * 0.07;
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 0), width: len * 1.05, height: r),
      _fill..color = Colors.black26,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(-len / 2, -h - r, len, h),
        Radius.circular(len * 0.03),
      ),
      _fill..color = color,
    );
    canvas.drawRect(
      Rect.fromLTWH(-len / 2, -h * 0.55 - r, len, h * 0.12),
      _fill..color = Colors.white.withValues(alpha: 0.8),
    );
    for (var k = 0; k < 7; k++) {
      canvas.drawRect(
        Rect.fromLTWH(
          -len / 2 + len * 0.06 + k * len * 0.13,
          -h - r + h * 0.14,
          len * 0.1,
          h * 0.3,
        ),
        _fill..color = const Color(0xFF263544),
      );
    }
    for (final wx in [-len * 0.32, len * 0.32]) {
      _wheel(canvas, Offset(wx, -r), r, wheel);
    }
    canvas.restore();
  }

  void _sideTwoWheeler(
    Canvas canvas,
    double len,
    Color color,
    double wheel,
    bool scooter,
  ) {
    final r = len * 0.17;
    for (final wx in [-len * 0.34, len * 0.34]) {
      _wheel(canvas, Offset(wx, -r), r, wheel, thin: true);
    }
    if (scooter) {
      canvas.drawPath(
        Path()
          ..moveTo(-len * 0.45, -r * 1.2)
          ..quadraticBezierTo(-len * 0.1, -r * 3.0, len * 0.1, -r * 1.2)
          ..lineTo(len * 0.38, -r * 3.0)
          ..lineTo(len * 0.45, -r * 1.1)
          ..close(),
        _fill..color = color,
      );
    } else {
      canvas.drawPath(
        Path()
          ..moveTo(-len * 0.34, -r)
          ..lineTo(0, -r * 2.6)
          ..lineTo(len * 0.34, -r)
          ..moveTo(0, -r * 2.6)
          ..lineTo(len * 0.25, -r * 3.2),
        _stroke
          ..color = color
          ..strokeWidth = r * 0.35,
      );
    }
    // Rider.
    final hip = Offset(-len * 0.05, -r * 2.9);
    canvas.drawLine(
      hip,
      Offset(len * 0.05, -r * 5.2),
      _stroke
        ..color = const Color(0xFF3949AB)
        ..strokeWidth = r * 0.9,
    );
    canvas.drawLine(
      Offset(len * 0.05, -r * 4.8),
      Offset(len * 0.3, -r * 3.4),
      _stroke
        ..color = const Color(0xFF3949AB)
        ..strokeWidth = r * 0.45,
    );
    canvas.drawLine(
      hip,
      Offset(len * 0.15, -r * 1.4),
      _stroke
        ..color = const Color(0xFF424242)
        ..strokeWidth = r * 0.55,
    );
    canvas.drawCircle(
      Offset(len * 0.08, -r * 5.9),
      r * 0.75,
      _fill
        ..color = scooter ? const Color(0xFFD32F2F) : const Color(0xFF5D4037),
    );
  }

  // ------------------------------------------------------- embankment etc.

  void _embankment(Canvas canvas, Size size) {
    final path = Path()..moveTo(-10, size.height);
    for (var sx = -10.0; sx <= size.width + 10; sx += 8) {
      final wx = world.x + (sx - _carX) / _scale;
      path.lineTo(sx, _groundY(wx));
    }
    path
      ..lineTo(size.width + 10, size.height)
      ..close();
    canvas.drawPath(path, _fill..color = const Color(0xFF7CA35B));
    canvas.save();
    canvas.clipPath(path);
    // Kerb stripe right below the near edge.
    final kerb = Path();
    for (var sx = -10.0; sx <= size.width + 10; sx += 8) {
      final wx = world.x + (sx - _carX) / _scale;
      final y = _groundY(wx);
      if (sx < -5) {
        kerb.moveTo(sx, y + 3 * _scale);
      } else {
        kerb.lineTo(sx, y + 3 * _scale);
      }
    }
    canvas.drawPath(
      kerb,
      _stroke
        ..color = const Color(0xFFD8D2C4)
        ..strokeWidth = 5 * _scale,
    );
    // Flowers and rocks.
    for (
      var k = (world.x / 50).floor() - 10;
      k < (world.x / 50).floor() + 30;
      k++
    ) {
      final r = Random(k * 31 + 5);
      final wx = k * 50.0 + r.nextDouble() * 40;
      final sx = _carX + (wx - world.x) * _scale;
      final y = _groundY(wx) + (8 + r.nextDouble() * 30) * _scale;
      if (r.nextDouble() < 0.5) {
        canvas.drawCircle(
          Offset(sx, y),
          2 * _scale,
          _fill
            ..color = [
              Colors.pink.shade200,
              Colors.yellow.shade300,
              Colors.white,
            ][r.nextInt(3)],
        );
      } else {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(sx, y),
            width: 9 * _scale,
            height: 5 * _scale,
          ),
          _fill..color = const Color(0xFF8F8A80),
        );
      }
    }
    canvas.restore();
  }

  void _foreground(Canvas canvas, Size size) {
    const par = 1.35;
    for (var k = -1; k < 4; k++) {
      final u = ((world.x * par / 900).floor() + k) * 900.0;
      final r = Random(u.toInt() * 17 + 9);
      if (r.nextDouble() < 0.4) continue;
      final sx = _layerToScreen(u + r.nextDouble() * 500, par);
      if (sx < -200 || sx > size.width + 200) continue;
      final base = Offset(sx, size.height + 10);
      if (r.nextBool()) {
        _palm(
          canvas,
          base.translate(0, 60 * _scale),
          1.5,
          (r.nextDouble() - 0.5) * 0.3,
        );
      } else {
        for (var b = 0; b < 4; b++) {
          canvas.drawCircle(
            base.translate(
              (b - 1.5) * 20 * _scale,
              -8 * _scale - (b % 2) * 6 * _scale,
            ),
            18 * _scale,
            _fill
              ..color = b.isEven
                  ? const Color(0xFF33691E)
                  : const Color(0xFF558B2F),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant CoastPainter oldDelegate) => true;
}

// ----------------------------------------------------------- side car art

final _sideFill = Paint()..isAntiAlias = true;
final _sideStroke = Paint()
  ..style = PaintingStyle.stroke
  ..isAntiAlias = true;

const _profiles = <CarShape, List<(double, double)>>{
  CarShape.hatch: [
    (-0.50, -0.10),
    (-0.50, -0.30),
    (-0.44, -0.40),
    (0.02, -0.41),
    (0.22, -0.27),
    (0.47, -0.22),
    (0.50, -0.10),
  ],
  CarShape.sedan: [
    (-0.50, -0.10),
    (-0.50, -0.25),
    (-0.30, -0.27),
    (-0.18, -0.37),
    (0.12, -0.37),
    (0.28, -0.25),
    (0.48, -0.21),
    (0.50, -0.10),
  ],
  CarShape.suv: [
    (-0.50, -0.10),
    (-0.50, -0.38),
    (-0.46, -0.45),
    (0.10, -0.45),
    (0.26, -0.30),
    (0.48, -0.26),
    (0.50, -0.12),
  ],
  CarShape.luxury: [
    (-0.50, -0.10),
    (-0.50, -0.24),
    (-0.32, -0.26),
    (-0.16, -0.35),
    (0.14, -0.35),
    (0.30, -0.24),
    (0.49, -0.20),
    (0.50, -0.10),
  ],
  CarShape.sports: [
    (-0.50, -0.10),
    (-0.49, -0.22),
    (-0.22, -0.30),
    (0.02, -0.31),
    (0.22, -0.20),
    (0.49, -0.15),
    (0.50, -0.09),
  ],
  CarShape.supercar: [
    (-0.50, -0.10),
    (-0.50, -0.19),
    (-0.30, -0.22),
    (-0.05, -0.27),
    (0.15, -0.22),
    (0.48, -0.12),
    (0.50, -0.08),
  ],
};

const _windows = <CarShape, List<(double, double)>>{
  CarShape.hatch: [
    (-0.44, -0.30),
    (-0.40, -0.38),
    (0.01, -0.39),
    (0.18, -0.28),
  ],
  CarShape.sedan: [
    (-0.27, -0.26),
    (-0.17, -0.35),
    (0.11, -0.35),
    (0.24, -0.26),
  ],
  CarShape.suv: [(-0.46, -0.32), (-0.44, -0.43), (0.09, -0.43), (0.22, -0.31)],
  CarShape.luxury: [
    (-0.29, -0.25),
    (-0.15, -0.33),
    (0.13, -0.33),
    (0.26, -0.25),
  ],
  CarShape.sports: [
    (-0.20, -0.22),
    (-0.06, -0.29),
    (0.02, -0.29),
    (0.18, -0.21),
  ],
  CarShape.supercar: [(-0.22, -0.20), (-0.05, -0.25), (0.13, -0.21)],
};

void _wheel(
  Canvas canvas,
  Offset c,
  double r,
  double angle, {
  bool thin = false,
}) {
  canvas.drawCircle(c, r, _sideFill..color = const Color(0xFF1B1B1B));
  canvas.drawCircle(
    c,
    r * (thin ? 0.82 : 0.6),
    _sideFill..color = thin ? const Color(0xFF616161) : const Color(0xFFB0BEC5),
  );
  final spokes = thin ? 8 : 5;
  for (var k = 0; k < spokes; k++) {
    final a = angle + k * 2 * pi / spokes;
    canvas.drawLine(
      c,
      c + Offset(cos(a), sin(a)) * r * (thin ? 0.8 : 0.55),
      _sideStroke
        ..color = thin ? const Color(0xFFBDBDBD) : const Color(0xFF607D8B)
        ..strokeWidth = r * (thin ? 0.08 : 0.16),
    );
  }
  if (!thin) {
    canvas.drawCircle(c, r * 0.14, _sideFill..color = const Color(0xFF455A64));
  }
}

/// Side-profile car facing +x with its wheels touching y = 0 at [at].
void paintSideCar(
  Canvas canvas,
  Offset at,
  double len,
  CarShape shape,
  Color color,
  double wheelAngle,
  double tilt,
) {
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.rotate(tilt);
  final r = len * (shape == CarShape.suv ? 0.105 : 0.095);
  // Ground shadow.
  canvas.drawOval(
    Rect.fromCenter(
      center: Offset(0, r * 0.1),
      width: len * 1.05,
      height: r * 0.7,
    ),
    _sideFill..color = Colors.black.withValues(alpha: 0.3),
  );

  final prof = _profiles[shape]!;
  final body = Path()..moveTo(-0.5 * len, -0.06 * len);
  for (final (px, py) in prof) {
    body.lineTo(px * len, py * len);
  }
  body
    ..lineTo(0.5 * len, -0.06 * len)
    ..close();
  canvas.drawPath(body, _sideFill..color = color);
  // Lower body shade.
  canvas.save();
  canvas.clipPath(body);
  canvas.drawRect(
    Rect.fromLTRB(-len, -0.14 * len, len, 0),
    _sideFill..color = Color.lerp(color, Colors.black, 0.25)!,
  );
  canvas.drawRect(
    Rect.fromLTRB(-len, -0.2 * len, len, -0.18 * len),
    _sideFill..color = Colors.white.withValues(alpha: 0.25),
  );
  canvas.restore();
  canvas.drawPath(
    body,
    _sideStroke
      ..color = Color.lerp(color, Colors.black, 0.45)!
      ..strokeWidth = len * 0.012,
  );

  final win = _windows[shape]!;
  final glass = Path()..moveTo(win.first.$1 * len, win.first.$2 * len);
  for (final (wx, wy) in win.skip(1)) {
    glass.lineTo(wx * len, wy * len);
  }
  glass.close();
  canvas.drawPath(glass, _sideFill..color = const Color(0xFF2B3B4E));
  canvas.save();
  canvas.clipPath(glass);
  canvas.drawLine(
    Offset(-0.1 * len, -0.45 * len),
    Offset(0.05 * len, -0.2 * len),
    _sideStroke
      ..color = Colors.white.withValues(alpha: 0.25)
      ..strokeWidth = len * 0.03,
  );
  // B-pillar.
  final midX = (win.first.$1 + win.last.$1) / 2 * len;
  canvas.drawLine(
    Offset(midX, -0.5 * len),
    Offset(midX, -0.1 * len),
    _sideStroke
      ..color = color
      ..strokeWidth = len * 0.018,
  );
  canvas.restore();

  // Door handle, lights.
  canvas.drawLine(
    Offset(-0.05 * len, -0.22 * len),
    Offset(0.0, -0.22 * len),
    _sideStroke
      ..color = Colors.black45
      ..strokeWidth = len * 0.01,
  );
  final front = prof[prof.length - 2];
  canvas.drawOval(
    Rect.fromCenter(
      center: Offset(front.$1 * len - len * 0.02, front.$2 * len + len * 0.03),
      width: len * 0.05,
      height: len * 0.03,
    ),
    _sideFill..color = const Color(0xFFFFF59D),
  );
  canvas.drawRect(
    Rect.fromLTWH(
      -0.5 * len,
      prof[1].$2 * len + len * 0.02,
      len * 0.025,
      len * 0.04,
    ),
    _sideFill..color = const Color(0xFFD32F2F),
  );

  final wb = shape == CarShape.hatch ? 0.31 : 0.33;
  for (final wx in [-wb * len, wb * len]) {
    canvas.drawCircle(
      Offset(wx, -r),
      r * 1.18,
      _sideFill..color = const Color(0xFF151515),
    );
    _wheel(canvas, Offset(wx, -r), r, wheelAngle);
  }
  canvas.restore();
}
