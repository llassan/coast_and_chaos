import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'cockpit_world.dart';

/// One projected end of a road segment.
class _End {
  _End(this.cx, this.gy, this.sc, this.zr, this.zw);
  final double cx; // screen x of the road centre line
  final double gy; // screen y of the road surface
  final double sc; // pixels per metre at this depth
  final double zr; // depth from the eye (m)
  final double zw; // world z of this end

  Offset at(double x, [double h = 0]) => Offset(cx + x * sc, gy - h * sc);
}

class _Seg {
  _Seg(this.n, this.a, this.b, this.fog);
  final int n;
  final _End a, b;
  final double fog;
  final List<TrafficVehicle> vehicles = [];
}

/// First-person, over-the-bonnet view of an Indian highway or a jam.
class CockpitPainter extends CustomPainter {
  CockpitPainter(this.world, {required Listenable repaint})
    : super(repaint: repaint);

  final CockpitWorld world;

  static const int kDrawSegments = 150;
  static const double kNear = 0.8;

  static final _fill = Paint()..isAntiAlias = true;
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..isAntiAlias = true;
  final _path = Path();

  late double _w, _h, _horizon, _f;
  late Color _fogColor;
  double _fogK = 0;

  bool get _ghat => world.road == CockpitRoad.ghat;

  Color _fogged(Color c, [double? k]) => Color.lerp(c, _fogColor, k ?? _fogK)!;

  static int _hash(int a, [int b = 0]) {
    var h = a * 374761393 + b * 668265263;
    h = (h ^ (h >> 13)) * 1274126177;
    return (h ^ (h >> 16)) & 0x7fffffff;
  }

  @override
  void paint(Canvas canvas, Size size) {
    _w = size.width;
    _h = size.height;
    _f = (_w / 2) / tan(34 * pi / 180);
    _fogColor = _ghat ? const Color(0xFFCAD5D8) : const Color(0xFFD9CDB6);

    // Road vibration and bumps shake the camera, not the car.
    final rough = world.onShoulder ? 1.6 : 0.35;
    final bob =
        sin(world.time * 23) * rough * (world.speed / 30).clamp(0.0, 1.0) +
        sin(world.time * 41) * world.shake * 4;
    _horizon = _h * 0.40 + bob;

    canvas.save();
    canvas.translate(_w / 2, _h / 2);
    canvas.rotate(
      -world.steerVisual * 0.018 * (world.speed / 25).clamp(0.0, 1.0),
    );
    canvas.translate(-_w / 2, -_h / 2);

    _sky(canvas);
    _hills(canvas);
    final segs = _project();
    _drawWorld(canvas, segs);
    _haze(canvas);
    canvas.restore();

    _bubbles(canvas, segs);
    _bonnet(canvas, bob);
  }

  // ------------------------------------------------------------- projection

  List<_Seg> _project() {
    final base = world.segmentIndex;
    final pct = (world.z - base * kSegLen) / kSegLen;
    final camY = world.elevationAt(world.z) + kEyeHeight;
    double cs(int n) => world.curveAt(n) * kSegLen * kSegLen / 1000;

    var xOff = 0.0;
    var dx = -cs(base) * pct;
    final out = <_Seg>[];
    _End end(double zWorld, double off) {
      final zr = max(kNear, zWorld - world.z);
      final sc = _f / zr;
      return _End(
        _w / 2 + (off - world.x) * sc,
        _horizon - (world.elevationAt(zWorld) - camY) * sc,
        sc,
        zr,
        zWorld,
      );
    }

    final fogDist = _ghat ? 330.0 : 170.0;
    final nearZ = world.z + kNear;
    for (var i = 0; i < kDrawSegments; i++) {
      final n = base + i;
      final z1 = n * kSegLen, z2 = z1 + kSegLen;
      final off1 = xOff, off2 = xOff + dx;
      xOff += dx;
      dx += cs(n);
      if (z2 <= nearZ) continue;
      // Clip the segment to the near plane so the road reaches the bonnet.
      final _End a;
      if (z1 < nearZ) {
        final t = (nearZ - z1) / kSegLen;
        a = end(nearZ, off1 + (off2 - off1) * t);
      } else {
        a = end(z1, off1);
      }
      final b = end(z2, off2);
      final fog = 1 - exp(-max(0.0, z1 - world.z) / fogDist);
      out.add(_Seg(n, a, b, fog.clamp(0.0, 0.97)));
    }
    // Bucket vehicles into the segment they start in.
    final first = out.isEmpty ? base : out.first.n;
    for (final v in world.traffic) {
      final i = (v.z / kSegLen).floor() - first;
      if (i < 0 || i >= out.length) continue;
      if (v.z - world.z < 1.5) continue;
      out[i].vehicles.add(v);
    }
    return out;
  }

  // ------------------------------------------------------------------ sky

  void _sky(Canvas canvas) {
    final rect = Rect.fromLTWH(0, -_h, _w, _horizon + _h + 2);
    canvas.drawRect(
      rect,
      _fill
        ..color = const Color(0xFF000000)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: _ghat
              ? const [Color(0xFF7FB2D6), Color(0xFFB5CFDC), Color(0xFFDCE3E2)]
              : const [Color(0xFF9DB9CC), Color(0xFFC9D3D6), Color(0xFFE6DCC8)],
          stops: const [0.3, 0.75, 1],
        ).createShader(rect),
    );
    _fill.shader = null;
    // Low winter sun with glare, like the clips.
    final sun = Offset(_w * 0.72, _horizon * 0.38);
    canvas.drawCircle(
      sun,
      _h * 0.55,
      _fill
        ..color = const Color(0xFF000000)
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.75),
            const Color(0xFFFFF3D6).withValues(alpha: 0.25),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0, 0.25, 1],
        ).createShader(Rect.fromCircle(center: sun, radius: _h * 0.55)),
    );
    _fill.shader = null;
  }

  void _hills(Canvas canvas) {
    final layers = _ghat
        ? const [
            (0.05, 0.16, Color(0xFFAEBFC4)),
            (0.12, 0.10, Color(0xFF93A79F)),
          ]
        : const [(0.05, 0.07, Color(0xFFC3C2B8))];
    for (final (par, amp, color) in layers) {
      final p = Path()..moveTo(0, _horizon + 2);
      for (var sx = 0.0; sx <= _w + 8; sx += 8) {
        final u = (sx / _w + world.bgOffset * par * 30) * 6;
        final hgt =
            (0.55 +
                0.3 * sin(u * 1.3) +
                0.15 * sin(u * 3.7 + 1) +
                0.08 * sin(u * 9.1)) *
            _h *
            amp;
        p.lineTo(sx, _horizon - hgt);
      }
      p
        ..lineTo(_w, _horizon + 2)
        ..close();
      canvas.drawPath(p, _fill..color = color);
    }
  }

  // ---------------------------------------------------------------- world

  void _quad(
    Canvas canvas,
    _Seg s,
    double x1,
    double x2,
    Color c, {
    double h1 = 0,
    double h2 = 0,
    double ha = -1,
    double hb = -1,
  }) {
    // Horizontal strip (h1 == h2 == 0) or a vertical face when heights given.
    final p1 = s.a.at(x1, h1), p2 = s.a.at(x2, ha < 0 ? h2 : ha);
    final p3 = s.b.at(x2, hb < 0 ? h2 : hb), p4 = s.b.at(x1, h1);
    _path
      ..reset()
      ..moveTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..lineTo(p3.dx, p3.dy)
      ..lineTo(p4.dx, p4.dy)
      ..close();
    canvas.drawPath(_path, _fill..color = _fogged(c));
  }

  void _wall(
    Canvas canvas,
    _Seg s,
    double x,
    double hA,
    double hB,
    Color c, {
    double lean = 0,
  }) {
    final p1 = s.a.at(x, 0), p2 = s.a.at(x + lean, hA);
    final p3 = s.b.at(x + lean, hB), p4 = s.b.at(x, 0);
    _path
      ..reset()
      ..moveTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..lineTo(p3.dx, p3.dy)
      ..lineTo(p4.dx, p4.dy)
      ..close();
    canvas.drawPath(_path, _fill..color = _fogged(c));
  }

  bool _rockAt(int n) => sin(n / 61) + 0.45 * sin(n / 17 + 2) > -0.15;

  void _drawWorld(Canvas canvas, List<_Seg> segs) {
    // Ground below the horizon so gaps never show sky.
    canvas.drawRect(
      Rect.fromLTRB(0, _horizon, _w, _h * 2),
      _fill..color = _ghat ? const Color(0xFF9C9478) : const Color(0xFFB4A485),
    );

    Offset? lastPoleTop, lastPoleTop2;
    for (var i = segs.length - 1; i >= 0; i--) {
      final s = segs[i];
      if (s.b.gy < -_h) continue;
      _fogK = s.fog;
      final n = s.n;
      final stripe = (n ~/ 3).isEven;
      const leftEdge = -kRoadHalf - kShoulder;

      // Terrain on both sides.
      final groundA = _ghat ? const Color(0xFF8F8762) : const Color(0xFFAE9A78);
      final groundB = _ghat ? const Color(0xFF878057) : const Color(0xFFA79373);
      _quad(canvas, s, -80, leftEdge, stripe ? groundA : groundB);
      _quad(canvas, s, kOncomingFar, 90, stripe ? groundA : groundB);

      // Oncoming carriageway and the median.
      _quad(canvas, s, kOncomingNear, kOncomingFar, const Color(0xFF6B6E72));
      if ((n % 4) < 2) {
        _quad(
          canvas,
          s,
          kOncomingNear + kLaneW - 0.06,
          kOncomingNear + kLaneW + 0.06,
          const Color(0xFFDADADA),
        );
      }
      _quad(
        canvas,
        s,
        kRoadHalf,
        kOncomingNear,
        _ghat ? const Color(0xFF8A8466) : const Color(0xFF9C9C96),
      );

      // Shoulder and our lanes.
      _quad(
        canvas,
        s,
        leftEdge,
        -kRoadHalf,
        stripe ? const Color(0xFF8A8780) : const Color(0xFF85827A),
      );
      final asphalt = (_hash(n ~/ 2) % 9 == 0)
          ? const Color(0xFF5E6064) // repaired patch
          : stripe
          ? const Color(0xFF686B70)
          : const Color(0xFF64676C);
      _quad(canvas, s, -kRoadHalf, kRoadHalf, asphalt);
      // Markings.
      _quad(canvas, s, -kRoadHalf, -kRoadHalf + 0.15, const Color(0xFFE8E6DF));
      _quad(canvas, s, kRoadHalf - 0.15, kRoadHalf, const Color(0xFFE3C04A));
      if ((n % 4) < 2) _quad(canvas, s, -0.07, 0.07, const Color(0xFFEDEDED));

      // Median: crash barrier on the ghat, painted concrete divider in town.
      if (_ghat) {
        _wall(canvas, s, kMedianX, 0.82, 0.82, const Color(0xFFB9BEC2));
        _quad(
          canvas,
          s,
          kMedianX,
          kMedianX + 0.02,
          const Color(0xFF8E9398),
          h1: 0.5,
        );
        if (n.isEven) {
          final p = s.a.at(kMedianX, 0);
          _post(canvas, p, s.a.sc, 0.1, 0.8, const Color(0xFF55595D));
        }
        if (_hash(n, 7) % 5 == 0) {
          _shrub(canvas, s.a.at(kMedianX + 0.9), s.a.sc, _hash(n, 8));
        }
      } else {
        _wall(
          canvas,
          s,
          kRoadHalf + 0.25,
          0.55,
          0.55,
          (n % 2 == 0) ? const Color(0xFFE6E2D6) : const Color(0xFF2B2B2B),
        );
      }

      // Left side scenery.
      if (_ghat) {
        if (_rockAt(n)) {
          final hA = 9 + (_hash(n) % 60) / 10,
              hB = 9 + (_hash(n + 1) % 60) / 10;
          final base = (_hash(n ~/ 5) % 3 == 0)
              ? const Color(0xFF7D6E5E)
              : const Color(0xFF6F665C);
          _wall(canvas, s, leftEdge - 0.6, hA, hB, base, lean: -2.2);
          _wall(
            canvas,
            s,
            leftEdge - 0.6,
            hA * 0.45,
            hB * 0.45,
            Color.lerp(base, Colors.black, 0.12)!,
            lean: -1,
          );
          if (_hash(n, 3) % 4 == 0) {
            _shrub(
              canvas,
              s.a.at(leftEdge - 2.8, hA - 0.4),
              s.a.sc,
              _hash(n, 4),
              dry: true,
            );
          }
        } else if (_hash(n, 1) % 3 == 0) {
          _tree(
            canvas,
            s.a.at(leftEdge - 3 - (_hash(n, 2) % 70) / 10),
            s.a.sc,
            _hash(n, 5),
          );
        }
      } else {
        // Roadside shops and buildings.
        final block = n ~/ 4;
        final hb = 4.5 + (_hash(block) % 40) / 10;
        final col = _shopColors[_hash(block, 1) % _shopColors.length];
        _wall(canvas, s, leftEdge - 3.5, hb, hb, col);
        _wall(
          canvas,
          s,
          leftEdge - 3.45,
          3.3,
          3.3,
          _boardColors[_hash(block, 2) % _boardColors.length],
        );
        _wall(
          canvas,
          s,
          leftEdge - 3.4,
          2.5,
          2.5,
          (n % 4 == 0) ? const Color(0xFF4A4A48) : const Color(0xFF5C5B57),
        );
        _quad(canvas, s, leftEdge - 3.5, leftEdge, const Color(0xFFA08E72));
      }

      // Far-side trees / hills beyond the oncoming lanes.
      if (_hash(n, 11) % (_ghat ? 3 : 6) == 0) {
        _tree(
          canvas,
          s.a.at(kOncomingFar + 2.5 + (_hash(n, 12) % 90) / 10),
          s.a.sc,
          _hash(n, 13),
        );
      }

      // Electricity poles with sagging wires.
      final poleEvery = _ghat ? 9 : 6;
      if (n % poleEvery == 0) {
        final px = _ghat ? kOncomingFar + 1.6 : leftEdge - 0.7;
        final top = _pole(canvas, s.a.at(px), s.a.sc);
        if (lastPoleTop != null) {
          _wire(canvas, top, lastPoleTop, s.a.sc);
          if (lastPoleTop2 != null) {
            _wire(canvas, top.translate(0, 0.6 * s.a.sc), lastPoleTop2, s.a.sc);
          }
        }
        lastPoleTop = top;
        lastPoleTop2 = top.translate(0, 0.6 * s.a.sc);
      }

      // Kilometre stone every kilometre.
      if (n % 167 == 0 && n > 0) {
        _kmStone(canvas, s.a.at(leftEdge + 0.4), s.a.sc, n ~/ 167);
      }
      // Billboards.
      if (_hash(n, 21) % (_ghat ? 70 : 28) == 0) {
        final right = _hash(n, 22).isEven && _ghat;
        _billboard(
          canvas,
          s.a.at(right ? kOncomingFar + 3 : leftEdge - 4.5),
          s.a.sc,
          _hash(n, 23),
        );
      }

      // Vehicles and people in this segment, far to near.
      s.vehicles.sort((a, b) => b.z.compareTo(a.z));
      for (final v in s.vehicles) {
        _vehicle(canvas, s, v);
      }
    }
  }

  static const _shopColors = [
    Color(0xFFD8C7A8),
    Color(0xFFC9B8A0),
    Color(0xFFB7C4B5),
    Color(0xFFE0B99A),
    Color(0xFFCFC9BE),
    Color(0xFFA9B8C4),
    Color(0xFFE3D4B0),
  ];
  static const _boardColors = [
    Color(0xFFC62828),
    Color(0xFF1565C0),
    Color(0xFFF9A825),
    Color(0xFF2E7D32),
    Color(0xFF6A1B9A),
    Color(0xFFEF6C00),
    Color(0xFFFAFAFA),
  ];

  // --------------------------------------------------------------- props

  void _post(
    Canvas canvas,
    Offset base,
    double sc,
    double w,
    double h,
    Color c,
  ) {
    canvas.drawRect(
      Rect.fromLTWH(
        base.dx - w * sc / 2,
        base.dy - h * sc,
        max(1, w * sc),
        h * sc,
      ),
      _fill..color = _fogged(c),
    );
  }

  Offset _pole(Canvas canvas, Offset base, double sc) {
    final h = 9.0 * sc;
    _post(canvas, base, sc, 0.2, 9, const Color(0xFF9A968C));
    final top = base.translate(0, -h + 0.4 * sc);
    canvas.drawLine(
      top.translate(-0.9 * sc, 0),
      top.translate(0.9 * sc, 0),
      _stroke
        ..color = _fogged(const Color(0xFF5A5650))
        ..strokeWidth = max(1, 0.12 * sc),
    );
    return top;
  }

  void _wire(Canvas canvas, Offset a, Offset b, double sc) {
    final mid = Offset((a.dx + b.dx) / 2, max(a.dy, b.dy) + 0.6 * sc);
    _path
      ..reset()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(mid.dx, mid.dy, b.dx, b.dy);
    canvas.drawPath(
      _path,
      _stroke
        ..color = _fogged(const Color(0xFF2E2E2E)).withValues(alpha: 0.7)
        ..strokeWidth = 1,
    );
  }

  void _tree(Canvas canvas, Offset base, double sc, int seed) {
    final r = Random(seed);
    final h = (5 + r.nextDouble() * 5) * sc;
    final trunkW = max(1.0, 0.3 * sc);
    canvas.drawLine(
      base,
      base.translate((r.nextDouble() - 0.5) * 0.8 * sc, -h * 0.75),
      _stroke
        ..color = _fogged(const Color(0xFF5B4A3A))
        ..strokeWidth = trunkW,
    );
    // Sparse, dry-season canopy.
    final dry = r.nextDouble() < 0.5;
    for (var k = 0; k < 6; k++) {
      final c = base.translate(
        (r.nextDouble() - 0.5) * 3.5 * sc,
        -h * (0.6 + r.nextDouble() * 0.4),
      );
      final col = dry
          ? [
              const Color(0xFF8C7F55),
              const Color(0xFF7A7248),
              const Color(0xFF9A8A5E),
            ][k % 3]
          : [
              const Color(0xFF55693F),
              const Color(0xFF627848),
              const Color(0xFF4B5E38),
            ][k % 3];
      canvas.drawCircle(
        c,
        (0.9 + r.nextDouble() * 0.9) * sc,
        _fill..color = _fogged(col).withValues(alpha: 0.92),
      );
    }
  }

  void _shrub(
    Canvas canvas,
    Offset base,
    double sc,
    int seed, {
    bool dry = false,
  }) {
    final r = Random(seed);
    for (var k = 0; k < 3; k++) {
      final c = base.translate(
        (r.nextDouble() - 0.5) * 1.2 * sc,
        -0.4 * sc - r.nextDouble() * 0.4 * sc,
      );
      canvas.drawCircle(
        c,
        (0.4 + r.nextDouble() * 0.4) * sc,
        _fill
          ..color = _fogged(
            dry ? const Color(0xFF7E7550) : const Color(0xFF5E7A45),
          ),
      );
    }
  }

  void _kmStone(Canvas canvas, Offset base, double sc, int km) {
    final w = 0.5 * sc, h = 0.75 * sc;
    final body = RRect.fromRectAndCorners(
      Rect.fromLTWH(base.dx - w / 2, base.dy - h, w, h),
      topLeft: Radius.circular(w / 2),
      topRight: Radius.circular(w / 2),
    );
    canvas.drawRRect(body, _fill..color = _fogged(const Color(0xFFF2F0EA)));
    canvas.save();
    canvas.clipRRect(body);
    canvas.drawRect(
      Rect.fromLTWH(base.dx - w / 2, base.dy - h, w, h * 0.35),
      _fill..color = _fogged(const Color(0xFFF2B705)),
    );
    canvas.restore();
    if (sc > 40) {
      _text(
        canvas,
        '$km',
        Offset(base.dx, base.dy - h * 0.45),
        0.16 * sc,
        Colors.black87,
      );
    }
  }

  static const _ads = [
    ('SAHYADRI RESORT', Color(0xFF00695C), Color(0xFFFFF8E1)),
    ('CHAI 10 ₹', Color(0xFFBF360C), Color(0xFFFFFFFF)),
    ('TYRE & SERVICE', Color(0xFF263238), Color(0xFFFFD54F)),
    ('PLOTS FOR SALE', Color(0xFF1A237E), Color(0xFFFFFFFF)),
    ('VADA PAV 2 KM', Color(0xFFF9A825), Color(0xFF3E2723)),
    ('DRIVE SLOW', Color(0xFFFFFFFF), Color(0xFFC62828)),
  ];

  void _billboard(Canvas canvas, Offset base, double sc, int seed) {
    final ad = _ads[seed % _ads.length];
    final w = 7.5 * sc, h = 3.6 * sc, lift = 5.5 * sc;
    for (final dx in [-w * 0.3, w * 0.3]) {
      canvas.drawLine(
        base.translate(dx, 0),
        base.translate(dx, -lift),
        _stroke
          ..color = _fogged(const Color(0xFF5D5D5D))
          ..strokeWidth = max(1, 0.25 * sc),
      );
    }
    final r = Rect.fromLTWH(base.dx - w / 2, base.dy - lift - h, w, h);
    canvas.drawRect(r, _fill..color = _fogged(ad.$2));
    canvas.drawRect(
      r,
      _stroke
        ..color = _fogged(const Color(0xFF3A3A3A))
        ..strokeWidth = max(1, 0.15 * sc),
    );
    if (sc > 6) _text(canvas, ad.$1, r.center, 0.75 * sc, _fogged(ad.$3));
  }

  void _text(Canvas canvas, String t, Offset center, double size, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  // ------------------------------------------------------------- vehicles

  void _vehicle(Canvas canvas, _Seg s, TrafficVehicle v) {
    final t = ((v.z - s.a.zw) / (s.b.zw - s.a.zw)).clamp(0.0, 1.0);
    // Scale from the true depth; centre line and ground interpolate in
    // screen space, which is close enough within one 6 m segment.
    final sc = _f / max(kNear, v.z - world.z);
    // Screen position is linear in 1/z, not in z.
    final za = s.a.zr, zb = s.b.zr;
    final pt = t * zb / ((1 - t) * za + t * zb);
    final u = 1 - pt;
    final cx = s.a.cx * u + s.b.cx * pt;
    final gy = s.a.gy * u + s.b.gy * pt;
    final pos = Offset(cx + v.x * sc, gy);
    if (pos.dx < -400 || pos.dx > _w + 400) return;
    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    canvas.scale(sc);
    if (v.twoWheeler) canvas.rotate(sin(v.life * 1.7 + v.seed) * 0.04);
    switch (v.kind) {
      case TrafficKind.car:
      case TrafficKind.suv:
        _car(v);
      case TrafficKind.tempo:
        _tempo(v);
      case TrafficKind.truck:
        _truck(v, sc);
      case TrafficKind.bus:
        _bus(v);
      case TrafficKind.auto:
        _auto(v);
      case TrafficKind.scooter:
      case TrafficKind.motorbike:
        _twoWheeler(v);
      case TrafficKind.person:
        _person(v);
    }
    _drawOps(canvas);
    final label = _drawOpsDeferredText;
    if (label != null) {
      _drawOpsDeferredText = null;
      _text(
        canvas,
        label,
        const Offset(0, -1.32),
        0.2,
        _fogged(const Color(0xFFB71C1C)),
      );
    }
    canvas.restore();
  }

  // Vehicles are described as ops in metre units, then drawn with fog.
  final List<(Object, Color)> _ops = [];
  void _r(Rect r, Color c, [double radius = 0]) => _ops.add((
    radius > 0 ? RRect.fromRectAndRadius(r, Radius.circular(radius)) : r,
    c,
  ));
  void _p(Path p, Color c) => _ops.add((p, c));
  void _o(Rect r, Color c) => _ops.add((_OvalOp(r), c));

  void _drawOps(Canvas canvas) {
    for (final (shape, c) in _ops) {
      _fill.color = _fogged(c);
      switch (shape) {
        case Rect r:
          canvas.drawRect(r, _fill);
        case RRect r:
          canvas.drawRRect(r, _fill);
        case Path p:
          canvas.drawPath(p, _fill);
        case _OvalOp o:
          canvas.drawOval(o.r, _fill);
      }
    }
    _ops.clear();
  }

  void _shadow(double w) => _o(
    Rect.fromCenter(center: Offset.zero, width: w * 1.15, height: 0.28),
    Colors.black.withValues(alpha: 0.35),
  );

  void _tailLights(TrafficVehicle v, double w, double y, double lw, double lh) {
    final c = v.braking ? const Color(0xFFFF2A2A) : const Color(0xFFA51E1E);
    _r(Rect.fromLTWH(-w / 2 + 0.06, y, lw, lh), c, 0.04);
    _r(Rect.fromLTWH(w / 2 - 0.06 - lw, y, lw, lh), c, 0.04);
    if (v.braking && _fogK < 0.6) {
      _o(
        Rect.fromCenter(
          center: Offset(-w / 2 + 0.06 + lw / 2, y + lh / 2),
          width: lw * 2.4,
          height: lh * 2.2,
        ),
        const Color(0x55FF3030),
      );
      _o(
        Rect.fromCenter(
          center: Offset(w / 2 - 0.06 - lw / 2, y + lh / 2),
          width: lw * 2.4,
          height: lh * 2.2,
        ),
        const Color(0x55FF3030),
      );
    }
  }

  void _plate(double y, {bool commercial = false}) {
    _r(
      Rect.fromLTWH(-0.26, y, 0.52, 0.13),
      commercial ? const Color(0xFFF2C200) : const Color(0xFFF5F5F5),
      0.02,
    );
    _r(Rect.fromLTWH(-0.2, y + 0.05, 0.4, 0.03), const Color(0xFF222222));
  }

  void _wheels(double w, double r, {double inset = 0.06}) {
    _r(
      Rect.fromLTWH(-w / 2 + inset, -r, 0.24, r),
      const Color(0xFF151515),
      0.05,
    );
    _r(
      Rect.fromLTWH(w / 2 - inset - 0.24, -r, 0.24, r),
      const Color(0xFF151515),
      0.05,
    );
  }

  void _car(TrafficVehicle v) {
    final w = v.width, h = v.height;
    final suv = v.kind == TrafficKind.suv;
    if (v.oncoming) return _front(v);
    _shadow(w);
    _wheels(w, 0.36);
    final body = v.color;
    final dark = Color.lerp(body, Colors.black, 0.25)!;
    _r(Rect.fromLTRB(-w / 2, -h * 0.66, w / 2, -0.2), body, 0.14);
    _r(
      Rect.fromLTRB(-w / 2 + 0.02, -0.44, w / 2 - 0.02, -0.18),
      dark,
      0.08,
    ); // bumper
    final roofW = w * (suv ? 0.86 : 0.7);
    final cabin = Path()
      ..moveTo(-w * 0.47, -h * 0.64)
      ..lineTo(-roofW / 2, -h)
      ..lineTo(roofW / 2, -h)
      ..lineTo(w * 0.47, -h * 0.64)
      ..close();
    _p(cabin, body);
    final glass = Path()
      ..moveTo(-w * 0.40, -h * 0.67)
      ..lineTo(-roofW / 2 + 0.07, -h + 0.07)
      ..lineTo(roofW / 2 - 0.07, -h + 0.07)
      ..lineTo(w * 0.40, -h * 0.67)
      ..close();
    _p(glass, const Color(0xFF29323C));
    _r(
      Rect.fromLTRB(-roofW / 2 + 0.12, -h + 0.1, -roofW / 2 + 0.3, -h * 0.7),
      const Color(0x22FFFFFF),
    );
    _tailLights(v, w, -h * 0.6, suv ? 0.18 : 0.34, suv ? 0.36 : 0.13);
    if (v.braking) {
      _r(Rect.fromLTWH(-0.2, -h + 0.02, 0.4, 0.04), const Color(0xFFFF2A2A));
    }
    _plate(-0.6);
  }

  void _front(TrafficVehicle v) {
    final w = v.width, h = v.height;
    _shadow(w);
    _wheels(w, 0.36);
    _r(Rect.fromLTRB(-w / 2, -h * 0.62, w / 2, -0.2), v.color, 0.14);
    _r(
      Rect.fromLTRB(-w * 0.42, -h * 0.98, w * 0.42, -h * 0.6),
      const Color(0xFF3A4652),
      0.1,
    );
    _r(
      Rect.fromLTWH(-w / 2 + 0.08, -h * 0.55, 0.32, 0.14),
      const Color(0xFFFFF7D6),
      0.05,
    );
    _r(
      Rect.fromLTWH(w / 2 - 0.4, -h * 0.55, 0.32, 0.14),
      const Color(0xFFFFF7D6),
      0.05,
    );
    _r(
      Rect.fromLTWH(-0.35, -h * 0.5, 0.7, 0.16),
      const Color(0xFF2A2A2A),
      0.04,
    );
  }

  void _tempo(TrafficVehicle v) {
    if (v.oncoming) return _front(v);
    final w = v.width, h = v.height;
    _shadow(w);
    _wheels(w, 0.38, inset: 0.1);
    _r(Rect.fromLTRB(-w / 2, -h, w / 2, -0.25), v.color, 0.22);
    _r(
      Rect.fromLTRB(-w / 2 + 0.12, -h + 0.25, -0.05, -h * 0.55),
      const Color(0xFF2A333D),
      0.06,
    );
    _r(
      Rect.fromLTRB(0.05, -h + 0.25, w / 2 - 0.12, -h * 0.55),
      const Color(0xFF2A333D),
      0.06,
    );
    _r(Rect.fromLTRB(-0.012, -h + 0.2, 0.012, -0.35), const Color(0xFF9E9E9E));
    _r(
      Rect.fromLTRB(-w / 2, -0.5, w / 2, -0.22),
      const Color(0xFF3A3A3A),
      0.05,
    );
    _r(
      Rect.fromLTRB(-w / 2 + 0.02, -h * 0.42, w / 2 - 0.02, -h * 0.38),
      const Color(0xFF1E88E5),
    );
    _tailLights(v, w, -h * 0.5, 0.12, 0.5);
    _plate(-0.75, commercial: true);
  }

  void _truck(TrafficVehicle v, double sc) {
    if (v.oncoming) return _front(v);
    final w = v.width, h = v.height;
    _shadow(w);
    // Dual rear tyres and chassis.
    _r(
      Rect.fromLTWH(-w / 2 + 0.05, -0.55, 0.5, 0.55),
      const Color(0xFF141414),
      0.08,
    );
    _r(
      Rect.fromLTWH(w / 2 - 0.55, -0.55, 0.5, 0.55),
      const Color(0xFF141414),
      0.08,
    );
    _r(
      Rect.fromLTRB(-w / 2 + 0.6, -0.75, w / 2 - 0.6, -0.55),
      const Color(0xFF1F1F1F),
    );
    // Mud flaps.
    _r(Rect.fromLTWH(-w / 2 + 0.1, -0.7, 0.4, 0.55), const Color(0xFF262626));
    _r(Rect.fromLTWH(w / 2 - 0.5, -0.7, 0.4, 0.55), const Color(0xFF262626));
    // Painted tailgate.
    final gate = Rect.fromLTRB(-w / 2, -1.95, w / 2, -0.75);
    _r(gate, const Color(0xFFF2A007));
    const band = [
      Color(0xFFD32F2F),
      Color(0xFF1E88E5),
      Color(0xFF43A047),
      Color(0xFFFFEB3B),
    ];
    for (var k = 0; k < 8; k++) {
      _r(
        Rect.fromLTWH(-w / 2 + k * w / 8, -1.95, w / 8, 0.14),
        band[(k + v.seed) % 4],
      );
    }
    _r(
      Rect.fromLTRB(-w / 2 + 0.12, -1.7, w / 2 - 0.12, -0.95),
      const Color(0xFFFFF1C1),
    );
    // Tarpaulin-covered load.
    final tarp = Path()
      ..moveTo(-w / 2, -1.95)
      ..lineTo(-w / 2, -h + 0.4)
      ..quadraticBezierTo(0, -h - 0.15, w / 2, -h + 0.4)
      ..lineTo(w / 2, -1.95)
      ..close();
    _p(
      tarp,
      (v.seed % 2 == 0) ? const Color(0xFF2F5D50) : const Color(0xFF1F3F6E),
    );
    for (var k = 1; k < 4; k++) {
      _r(
        Rect.fromLTWH(-w / 2 + k * w / 4 - 0.015, -h + 0.25, 0.03, h - 2.2),
        const Color(0xFFCCB98A),
      );
    }
    _tailLights(v, w, -0.95, 0.18, 0.12);
    _plate(-0.72, commercial: true);
    _drawOpsDeferredText = sc * w > 140 ? 'HORN OK PLEASE' : null;
  }

  String? _drawOpsDeferredText;

  void _bus(TrafficVehicle v) {
    if (v.oncoming) return _front(v);
    final w = v.width, h = v.height;
    _shadow(w);
    _wheels(w, 0.5, inset: 0.12);
    final c = (v.seed % 2 == 0)
        ? const Color(0xFFB71C1C)
        : const Color(0xFF1565C0);
    _r(Rect.fromLTRB(-w / 2, -h, w / 2, -0.3), c, 0.2);
    _r(
      Rect.fromLTRB(-w / 2 + 0.15, -h + 0.25, w / 2 - 0.15, -h * 0.58),
      const Color(0xFF26313B),
      0.08,
    );
    _r(
      Rect.fromLTRB(-w / 2, -h * 0.5, w / 2, -h * 0.44),
      const Color(0xFFF2F2F2),
    );
    _r(
      Rect.fromLTRB(-w * 0.3, -h * 0.32, w * 0.3, -0.45),
      const Color(0xFF3A3A3A),
      0.05,
    );
    _tailLights(v, w, -h * 0.4, 0.16, 0.35);
    _plate(-0.6);
  }

  void _auto(TrafficVehicle v) {
    if (v.oncoming) return _front(v);
    final w = v.width, h = v.height;
    _shadow(w * 0.9);
    _wheels(w * 0.95, 0.3, inset: 0.02);
    _r(
      Rect.fromLTRB(-w / 2 + 0.05, -0.85, w / 2 - 0.05, -0.22),
      const Color(0xFF2E7D32),
      0.12,
    );
    final canopy = Path()
      ..moveTo(-w / 2, -0.82)
      ..lineTo(-w / 2, -h + 0.25)
      ..quadraticBezierTo(-w / 2, -h, -w / 2 + 0.3, -h)
      ..lineTo(w / 2 - 0.3, -h)
      ..quadraticBezierTo(w / 2, -h, w / 2, -h + 0.25)
      ..lineTo(w / 2, -0.82)
      ..close();
    _p(canopy, const Color(0xFF1C1C1C));
    _r(
      Rect.fromLTRB(-w * 0.3, -h + 0.18, w * 0.3, -h * 0.68),
      const Color(0xFF3B3B3B),
      0.06,
    );
    _r(Rect.fromLTRB(-w / 2, -0.9, w / 2, -0.82), const Color(0xFFF9D71C));
    _tailLights(v, w, -0.6, 0.12, 0.1);
    _plate(-0.45, commercial: true);
  }

  void _twoWheeler(TrafficVehicle v) {
    final bike = v.kind == TrafficKind.motorbike;
    _shadow(0.6);
    // Rear tyre.
    _r(Rect.fromLTWH(-0.07, -0.58, 0.14, 0.58), const Color(0xFF151515), 0.07);
    // Body / seat.
    _r(
      Rect.fromLTRB(-0.24, -0.95, 0.24, -0.45),
      bike ? const Color(0xFF222222) : v.color,
      0.14,
    );
    _r(
      Rect.fromLTWH(-0.1, -0.9, 0.2, 0.07),
      v.braking ? const Color(0xFFFF2A2A) : const Color(0xFFB71C1C),
      0.03,
    );
    _plate(-0.72);
    // Rider from behind: legs either side, torso, head.
    _r(Rect.fromLTWH(-0.33, -0.95, 0.14, 0.45), const Color(0xFF37474F), 0.05);
    _r(Rect.fromLTWH(0.19, -0.95, 0.14, 0.45), const Color(0xFF37474F), 0.05);
    _r(Rect.fromLTRB(-0.27, -1.5, 0.27, -0.9), v.accent, 0.12);
    _r(Rect.fromLTWH(-0.36, -1.42, 0.1, 0.36), v.accent, 0.05);
    _r(Rect.fromLTWH(0.26, -1.42, 0.1, 0.36), v.accent, 0.05);
    final scarf = v.seed % 3 == 0;
    if (scarf) {
      final p = Path()
        ..moveTo(-0.16, -1.48)
        ..quadraticBezierTo(0, -1.85, 0.16, -1.48)
        ..lineTo(0.2, -1.2)
        ..lineTo(-0.05, -1.35)
        ..close();
      _p(p, Color.lerp(v.accent, Colors.white, 0.35)!);
    } else {
      _o(
        Rect.fromCenter(
          center: const Offset(0, -1.62),
          width: 0.3,
          height: 0.32,
        ),
        (v.seed % 2 == 0) ? const Color(0xFF212121) : const Color(0xFF3F51B5),
      );
    }
    // Pillion sometimes, sitting closer to us.
    if (v.seed % 4 == 1) {
      _r(
        Rect.fromLTRB(-0.28, -1.32, 0.28, -0.85),
        Color.lerp(v.accent, Colors.black, 0.3)!,
        0.12,
      );
      _o(
        Rect.fromCenter(
          center: const Offset(0.02, -1.44),
          width: 0.24,
          height: 0.26,
        ),
        const Color(0xFF2B1B10),
      );
    }
  }

  void _person(TrafficVehicle v) {
    final sway = sin(v.life * 2 + v.seed) * 0.03;
    _shadow(0.4);
    _r(Rect.fromLTWH(-0.15, -0.85, 0.12, 0.85), const Color(0xFF3E4A59), 0.04);
    _r(Rect.fromLTWH(0.03, -0.85, 0.12, 0.85), const Color(0xFF3E4A59), 0.04);
    _r(Rect.fromLTRB(-0.22 + sway, -1.45, 0.22 + sway, -0.8), v.color, 0.1);
    _o(
      Rect.fromCenter(center: Offset(sway, -1.56), width: 0.22, height: 0.24),
      const Color(0xFF3B2A1E),
    );
  }

  // ---------------------------------------------------------------- haze

  void _haze(Canvas canvas) {
    // Per-object fog does the depth haze; the jam just gets a dusty tint.
    if (!_ghat) {
      canvas.drawRect(
        Rect.fromLTWH(0, -_h, _w, _h * 3),
        _fill..color = const Color(0xFFD8C39C).withValues(alpha: 0.07),
      );
    }
  }

  // --------------------------------------------------------------- bubbles

  void _bubbles(Canvas canvas, List<_Seg> segs) {
    final placed = <Rect>[];
    for (final b in world.bubbles) {
      final v = b.vehicle;
      if (segs.isEmpty) return;
      final i = (v.z / kSegLen).floor() - segs.first.n;
      if (i < 0 || i >= segs.length || v.z - world.z < 2) continue;
      final s = segs[i];
      final at = s.a.at(v.x, v.height + 0.4);
      final alpha = (b.ttl / 0.4).clamp(0.0, 1.0);
      final tp = TextPainter(
        text: TextSpan(
          text: b.text,
          style: TextStyle(
            color: const Color(0xFF1A1A1A).withValues(alpha: alpha),
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      var r = Rect.fromCenter(
        center: at.translate(0, -14),
        width: tp.width + 14,
        height: tp.height + 8,
      );
      // Stack bubbles that would overlap instead of drawing them on top.
      for (var k = 0; k < 4 && placed.any((o) => o.overlaps(r)); k++) {
        r = r.translate(0, -(r.height + 4));
      }
      placed.add(r);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(10)),
        _fill..color = Colors.white.withValues(alpha: 0.92 * alpha),
      );
      tp.paint(canvas, Offset(r.left + 7, r.top + 4));
    }
  }

  // ---------------------------------------------------------------- bonnet

  void _bonnet(Canvas canvas, double bob) {
    final color = world.spec.color;
    final top = _h * 0.775 + bob * 0.3;
    final edge = _h * 0.83 + bob * 0.3;
    final bonnet = Path()
      ..moveTo(-10, edge)
      ..quadraticBezierTo(_w / 2, top - (edge - top), _w + 10, edge)
      ..lineTo(_w + 10, _h + 10)
      ..lineTo(-10, _h + 10)
      ..close();
    final rect = Rect.fromLTRB(0, top, _w, _h);
    canvas.drawPath(
      bonnet,
      _fill
        ..color = const Color(0xFF000000)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(color, const Color(0xFFDCE6EA), 0.55)!,
            Color.lerp(color, Colors.white, 0.12)!,
            color,
            Color.lerp(color, Colors.black, 0.3)!,
          ],
          stops: const [0, 0.12, 0.45, 1],
        ).createShader(rect),
    );
    _fill.shader = null;
    // Sky and tree reflections sliding over the paint.
    canvas.save();
    canvas.clipPath(bonnet);
    final slide = (world.z * 3) % (_w * 1.6);
    for (var k = 0; k < 3; k++) {
      final x = _w * 1.3 - slide + k * _w * 0.55;
      _path
        ..reset()
        ..moveTo(x, top)
        ..lineTo(x + _w * 0.12, top)
        ..lineTo(x - _w * 0.1, _h)
        ..lineTo(x - _w * 0.25, _h)
        ..close();
      canvas.drawPath(
        _path,
        _fill..color = Colors.white.withValues(alpha: 0.06),
      );
    }
    // Centre crease and washer jets.
    canvas.drawLine(
      Offset(_w / 2 - _w * 0.12, top + (edge - top) * 0.35),
      Offset(_w / 2 - _w * 0.2, _h),
      _stroke
        ..color = Color.lerp(color, Colors.black, 0.18)!.withValues(alpha: 0.6)
        ..strokeWidth = 2,
    );
    canvas.drawLine(
      Offset(_w / 2 + _w * 0.12, top + (edge - top) * 0.35),
      Offset(_w / 2 + _w * 0.2, _h),
      _stroke
        ..color = Colors.white.withValues(alpha: 0.18)
        ..strokeWidth = 2,
    );
    for (final dx in [-0.09, 0.09]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(_w / 2 + dx * _w, _h * 0.9),
          width: 14,
          height: 6,
        ),
        _fill..color = const Color(0xFF1E1E1E),
      );
    }
    canvas.restore();

    // Wipers resting at the base of the windscreen, then the dash top.
    final dashTop = _h * 0.95;
    for (final (x0, x1) in [(0.05, 0.47), (0.5, 0.9)]) {
      canvas.drawLine(
        Offset(_w * x0, dashTop - 6),
        Offset(_w * x1, dashTop - 16),
        _stroke
          ..color = const Color(0xFF151515)
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      );
    }
    _stroke.strokeCap = StrokeCap.butt;
    final dash = Path()
      ..moveTo(-10, dashTop + 4)
      ..quadraticBezierTo(_w / 2, dashTop - 10, _w + 10, dashTop + 4)
      ..lineTo(_w + 10, _h + 10)
      ..lineTo(-10, _h + 10)
      ..close();
    canvas.drawPath(dash, _fill..color = const Color(0xFF222326));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(_w / 2, dashTop + 10),
          width: _w * 0.22,
          height: 5,
        ),
        const Radius.circular(3),
      ),
      _fill..color = const Color(0xFF0E0E0F),
    );

    for (final r in world.hornRings) {
      final t = r / 0.7;
      canvas.drawCircle(
        Offset(_w / 2, top),
        20 + t * 120,
        _stroke
          ..color = Colors.white.withValues(alpha: 0.5 * (1 - t))
          ..strokeWidth = 3,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CockpitPainter oldDelegate) => true;
}

class _OvalOp {
  const _OvalOp(this.r);
  final Rect r;
}
