import 'package:material_ui/material_ui.dart';

import '../game/cars.dart';
import '../game/cockpit/cockpit_world.dart';
import '../game/coast/coast_painter.dart';
import '../state/progress.dart';
import '../widgets/premium_sheet.dart';
import 'drive_screen.dart';
import 'garage_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _drive(BuildContext context, LocationSpec loc) {
    if (loc.premium) {
      showPremiumSheet(context, itemId: 'loc_${loc.id}', itemName: loc.name);
      return;
    }
    final car = ProgressScope.of(context).selectedCar;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DriveScreen(
          car: car,
          initialView: loc.view,
          road: loc.id == 'jam' || loc.view == DriveView.topDown
              ? CockpitRoad.jam
              : CockpitRoad.ghat,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final progress = ProgressScope.of(context);
    final car = progress.selectedCar;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF14202E), Color(0xFF0E141B)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Left column: title, car, stats.
                SizedBox(
                  width: 250,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: 'Coast',
                                style: TextStyle(color: Color(0xFF4DD0E1)),
                              ),
                              TextSpan(
                                text: ' & ',
                                style: TextStyle(color: Colors.white54),
                              ),
                              TextSpan(
                                text: 'Chaos',
                                style: TextStyle(color: Color(0xFFFFA726)),
                              ),
                            ],
                          ),
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                          ),
                          maxLines: 1,
                        ),
                      ),
                      const Text(
                        'Drive the city. Breathe on the coast.',
                        style: TextStyle(color: Colors.white60, fontSize: 13),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const GarageScreen(),
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                height: 70,
                                width: double.infinity,
                                child: CustomPaint(
                                  painter: SideCarPreview(car),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      car.name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.garage_rounded,
                                    color: Colors.white70,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 4),
                                  const Text(
                                    'Garage',
                                    style: TextStyle(color: Colors.white70),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'City ${progress.cityKm.toStringAsFixed(1)}  ·  Coast ${progress.coastKm.toStringAsFixed(1)}  ·  Highway ${progress.highwayKm.toStringAsFixed(1)} km',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                // Right: locations grid.
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Where to?',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, c) {
                            final tileW = (c.maxWidth - 12 * 3) / 4;
                            final tileH = (c.maxHeight - 12) / 2;
                            return Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: [
                                for (final loc in kLocations)
                                  SizedBox(
                                    width: tileW,
                                    height: tileH,
                                    child: _LocationTile(
                                      loc: loc,
                                      onTap: () => _drive(context, loc),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LocationTile extends StatelessWidget {
  const _LocationTile({required this.loc, required this.onTap});
  final LocationSpec loc;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: loc.premium ? '${loc.name}, premium, locked' : 'Drive ${loc.name}',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: loc.premium
                  ? loc.colors
                        .map((c) => Color.lerp(c, Colors.black, 0.45)!)
                        .toList()
                  : loc.colors,
            ),
          ),
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    switch (loc.view) {
                      DriveView.topDown => Icons.grid_view_rounded,
                      DriveView.side => Icons.landscape_rounded,
                      DriveView.cockpit => Icons.airline_seat_recline_normal,
                    },
                    color: Colors.white70,
                    size: 16,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    flex: loc.premium ? 1 : 10,
                    child: Text(
                      loc.premium
                          ? ''
                          : switch (loc.view) {
                              DriveView.topDown => 'Top-down',
                              DriveView.side => 'Side view',
                              DriveView.cockpit => 'Driver',
                            },
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (loc.premium)
                    const Flexible(
                      flex: 3,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: PremiumBadge(small: true),
                      ),
                    ),
                ],
              ),
              const Spacer(),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  loc.name,
                  maxLines: 1,
                  style: TextStyle(
                    color: loc.premium ? Colors.white70 : Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                loc.blurb,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(
                    alpha: loc.premium ? 0.5 : 0.85,
                  ),
                  fontSize: 11,
                ),
              ),
              if (!loc.premium) ...[
                const SizedBox(height: 6),
                const Row(
                  children: [
                    Icon(Icons.play_circle_fill, color: Colors.white, size: 18),
                    SizedBox(width: 4),
                    Text(
                      'DRIVE',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class SideCarPreview extends CustomPainter {
  SideCarPreview(this.car, {this.dim = false});
  final CarSpec car;
  final bool dim;

  @override
  void paint(Canvas canvas, Size size) {
    final len = size.width * 0.8;
    final h = len * 0.5;
    final scale = h > size.height ? size.height / h : 1.0;
    paintSideCar(
      canvas,
      Offset(size.width / 2, size.height - 2),
      len * scale,
      car.shape,
      dim ? Color.lerp(car.color, Colors.black, 0.55)! : car.color,
      0.3,
      0,
    );
  }

  @override
  bool shouldRepaint(covariant SideCarPreview old) =>
      old.car != car || old.dim != dim;
}
