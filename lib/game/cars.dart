import 'dart:ui';

/// Body silhouettes the painters know how to draw.
enum CarShape { hatch, sedan, suv, luxury, sports, supercar }

enum CarTier { basic, luxury, sports, supercar }

class CarSpec {
  const CarSpec({
    required this.id,
    required this.name,
    required this.tagline,
    required this.shape,
    required this.tier,
    required this.color,
    required this.maxKmh,
    required this.accel,
    required this.handling,
    this.premium = false,
  });

  final String id;
  final String name;
  final String tagline;
  final CarShape shape;
  final CarTier tier;
  final Color color;

  /// Top speed in km/h.
  final double maxKmh;

  /// Acceleration, world units / s².
  final double accel;

  /// Steering responsiveness multiplier (1 = average).
  final double handling;

  final bool premium;

  /// World units per second (1 unit = 0.1 m).
  double get maxSpeed => maxKmh / 0.36;

  double get length => switch (shape) {
    CarShape.hatch => 40,
    CarShape.sedan => 46,
    CarShape.suv => 47,
    CarShape.luxury => 50,
    CarShape.sports => 46,
    CarShape.supercar => 46,
  };

  double get width => switch (shape) {
    CarShape.suv => 21,
    CarShape.luxury => 21,
    CarShape.supercar => 22,
    _ => 19,
  };
}

const kCars = <CarSpec>[
  CarSpec(
    id: 'bolt',
    name: 'Bolt',
    tagline: 'Zippy hatchback, fits through any gap',
    shape: CarShape.hatch,
    tier: CarTier.basic,
    color: Color(0xFFE53935),
    maxKmh: 75,
    accel: 95,
    handling: 1.15,
  ),
  CarSpec(
    id: 'cruise',
    name: 'Cruise',
    tagline: 'Comfy family sedan',
    shape: CarShape.sedan,
    tier: CarTier.basic,
    color: Color(0xFFF5F5F0),
    maxKmh: 90,
    accel: 85,
    handling: 1.0,
  ),
  CarSpec(
    id: 'trail',
    name: 'Trail',
    tagline: 'Compact SUV, sits up high',
    shape: CarShape.suv,
    tier: CarTier.basic,
    color: Color(0xFF1E5AA8),
    maxKmh: 85,
    accel: 80,
    handling: 0.9,
  ),
  CarSpec(
    id: 'regent',
    name: 'Regent',
    tagline: 'Luxury saloon, whisper quiet',
    shape: CarShape.luxury,
    tier: CarTier.luxury,
    color: Color(0xFF1C1C22),
    maxKmh: 140,
    accel: 110,
    handling: 1.0,
    premium: true,
  ),
  CarSpec(
    id: 'vento',
    name: 'Vento GT',
    tagline: 'Sports coupe for the coast road',
    shape: CarShape.sports,
    tier: CarTier.sports,
    color: Color(0xFFFFB300),
    maxKmh: 170,
    accel: 140,
    handling: 1.25,
    premium: true,
  ),
  CarSpec(
    id: 'aero',
    name: 'Aero X',
    tagline: 'Supercar. Very low. Very loud.',
    shape: CarShape.supercar,
    tier: CarTier.supercar,
    color: Color(0xFF00BFA5),
    maxKmh: 210,
    accel: 170,
    handling: 1.35,
    premium: true,
  ),
];

CarSpec carById(String id) =>
    kCars.firstWhere((c) => c.id == id, orElse: () => kCars.first);

/// Driving perspectives / locations.
enum DriveView { topDown, side, cockpit }

class LocationSpec {
  const LocationSpec({
    required this.id,
    required this.name,
    required this.blurb,
    required this.view,
    required this.colors,
    this.premium = false,
  });
  final String id;
  final String name;
  final String blurb;
  final DriveView view;
  final List<Color> colors;
  final bool premium;
}

const kLocations = <LocationSpec>[
  LocationSpec(
    id: 'city',
    name: 'City Rush',
    blurb: 'Autos, scooters, cows and chaos. Top-down.',
    view: DriveView.topDown,
    colors: [Color(0xFFFF8F00), Color(0xFFD84315)],
  ),
  LocationSpec(
    id: 'coast',
    name: 'Coastal Breeze',
    blurb: 'Palm trees, sea air, nowhere to be. Side view.',
    view: DriveView.side,
    colors: [Color(0xFF26C6DA), Color(0xFF00838F)],
  ),
  LocationSpec(
    id: 'ghat_hwy',
    name: 'Ghat Highway',
    blurb: 'Rock cuttings, trucks and hazy hills. Driver view.',
    view: DriveView.cockpit,
    colors: [Color(0xFFBCAAA4), Color(0xFF6D4C41)],
  ),
  LocationSpec(
    id: 'jam',
    name: 'Rush Hour Jam',
    blurb: 'Bumper to bumper, scooters everywhere. Driver view.',
    view: DriveView.cockpit,
    colors: [Color(0xFFFFB74D), Color(0xFF8D6E63)],
  ),
  LocationSpec(
    id: 'island',
    name: 'Island Loop',
    blurb: 'Bridges between tiny islands.',
    view: DriveView.side,
    colors: [Color(0xFF66BB6A), Color(0xFF00695C)],
    premium: true,
  ),
  LocationSpec(
    id: 'night',
    name: 'Night City',
    blurb: 'Neon signs and empty flyovers.',
    view: DriveView.topDown,
    colors: [Color(0xFF5E35B1), Color(0xFF1A237E)],
    premium: true,
  ),
  LocationSpec(
    id: 'monsoon',
    name: 'Monsoon Rain',
    blurb: 'Wipers on. Puddles everywhere.',
    view: DriveView.topDown,
    colors: [Color(0xFF78909C), Color(0xFF37474F)],
    premium: true,
  ),
  LocationSpec(
    id: 'ghat',
    name: 'Konkan Hairpins',
    blurb: 'Hairpin bends above the sea.',
    view: DriveView.side,
    colors: [Color(0xFF8D6E63), Color(0xFF4E342E)],
    premium: true,
  ),
];

/// Live control state, written by the on-screen pad and read by worlds.
class DriveInput {
  bool left = false;
  bool right = false;
  bool gas = false;
  bool brake = false;
  bool horn = false;

  /// Presses latched until a world consumes them, so a tap shorter than a
  /// frame still counts.
  bool leftTapped = false;
  bool rightTapped = false;
  bool hornTapped = false;

  /// Analog steering from tilting the phone, -1..1 (used when enabled).
  double tilt = 0;
  bool tiltEnabled = false;

  /// Held keys/buttons win over tilt, so the keyboard still works.
  double get steer => left || right
      ? (right ? 1.0 : 0.0) - (left ? 1.0 : 0.0)
      : (tiltEnabled ? tilt : 0.0);

  void clear() {
    left = right = gas = brake = horn = false;
    leftTapped = rightTapped = hornTapped = false;
  }
}
