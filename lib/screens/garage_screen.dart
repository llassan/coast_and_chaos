import 'package:material_ui/material_ui.dart';

import '../game/cars.dart';
import '../state/progress.dart';
import '../widgets/premium_sheet.dart';
import 'home_screen.dart';

class GarageScreen extends StatefulWidget {
  const GarageScreen({super.key});

  @override
  State<GarageScreen> createState() => _GarageScreenState();
}

class _GarageScreenState extends State<GarageScreen> {
  late CarSpec focused = ProgressScope.of(context).selectedCar;

  @override
  Widget build(BuildContext context) {
    final progress = ProgressScope.of(context);
    final selected = progress.selectedCar;
    return Scaffold(
      backgroundColor: const Color(0xFF0E141B),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 20, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Car list.
              SizedBox(
                width: 230,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Back',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(
                            Icons.arrow_back,
                            color: Colors.white,
                          ),
                        ),
                        const Text(
                          'Garage',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    Expanded(
                      child: ListView(
                        children: [
                          for (final c in kCars)
                            _CarRow(
                              car: c,
                              focused: c.id == focused.id,
                              selected: c.id == selected.id,
                              onTap: () => setState(() => focused = c),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              // Detail.
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF263445), Color(0xFF151C25)],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            focused.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(width: 10),
                          if (focused.premium) const PremiumBadge(),
                          const Spacer(),
                          Text(
                            focused.tier.name.toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white38,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.5,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        focused.tagline,
                        style: const TextStyle(color: Colors.white60),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: CustomPaint(
                            size: Size.infinite,
                            painter: SideCarPreview(
                              focused,
                              dim: focused.premium,
                            ),
                          ),
                        ),
                      ),
                      _stat(
                        'Top speed',
                        focused.maxKmh / 210,
                        '${focused.maxKmh.round()} km/h',
                      ),
                      _stat('Acceleration', focused.accel / 170, ''),
                      _stat('Handling', focused.handling / 1.35, ''),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: focused.premium
                                    ? const Color(0xFFFFB300)
                                    : const Color(0xFFFF8F00),
                                foregroundColor: focused.premium
                                    ? Colors.black
                                    : Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                              ),
                              onPressed: focused.id == selected.id
                                  ? null
                                  : () {
                                      if (focused.premium) {
                                        showPremiumSheet(
                                          context,
                                          itemId: 'car_${focused.id}',
                                          itemName: focused.name,
                                        );
                                      } else {
                                        progress.selectedCarId = focused.id;
                                      }
                                    },
                              icon: Icon(
                                focused.premium
                                    ? Icons.lock
                                    : focused.id == selected.id
                                    ? Icons.check
                                    : Icons.directions_car,
                              ),
                              label: Text(
                                focused.premium
                                    ? 'Unlock with Premium'
                                    : focused.id == selected.id
                                    ? 'Driving this'
                                    : 'Drive this car',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                                horizontal: 14,
                              ),
                            ),
                            onPressed: () => showPremiumSheet(
                              context,
                              itemId: 'customize',
                              itemName: 'Paint, wheels & accessories',
                            ),
                            icon: const Icon(Icons.format_paint, size: 18),
                            label: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('Customize'),
                                SizedBox(width: 6),
                                Icon(
                                  Icons.lock,
                                  size: 14,
                                  color: Color(0xFFFFC107),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String label, double v, String value) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: v.clamp(0.0, 1.0),
              minHeight: 7,
              backgroundColor: Colors.white12,
              valueColor: AlwaysStoppedAnimation(
                focused.premium
                    ? const Color(0xFFFFC107)
                    : const Color(0xFF4DD0E1),
              ),
            ),
          ),
        ),
        SizedBox(
          width: 70,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ),
      ],
    ),
  );
}

class _CarRow extends StatelessWidget {
  const _CarRow({
    required this.car,
    required this.focused,
    required this.selected,
    required this.onTap,
  });
  final CarSpec car;
  final bool focused, selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: focused
            ? Colors.white.withValues(alpha: 0.12)
            : Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 70,
                  height: 34,
                  child: CustomPaint(
                    painter: SideCarPreview(car, dim: car.premium),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    car.name,
                    style: TextStyle(
                      color: car.premium ? Colors.white60 : Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (car.premium)
                  const Icon(Icons.lock, color: Color(0xFFFFC107), size: 16)
                else if (selected)
                  const Icon(
                    Icons.check_circle,
                    color: Color(0xFF66BB6A),
                    size: 18,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
