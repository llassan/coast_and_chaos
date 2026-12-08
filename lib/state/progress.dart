import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game/cars.dart';

/// Small persisted profile: chosen car, distance driven, premium interest.
class Progress extends ChangeNotifier {
  Progress._(this._prefs);

  static Future<Progress> load() async {
    final prefs = await SharedPreferences.getInstance();
    return Progress._(prefs);
  }

  final SharedPreferences _prefs;

  String get selectedCarId => _prefs.getString('car') ?? kCars.first.id;
  CarSpec get selectedCar {
    final c = carById(selectedCarId);
    return c.premium ? kCars.first : c;
  }

  set selectedCarId(String id) {
    _prefs.setString('car', id);
    notifyListeners();
  }

  double get cityKm => _prefs.getDouble('cityKm') ?? 0;
  double get coastKm => _prefs.getDouble('coastKm') ?? 0;
  double get highwayKm => _prefs.getDouble('highwayKm') ?? 0;

  void addDistance({
    double cityKm = 0,
    double coastKm = 0,
    double highwayKm = 0,
  }) {
    if (highwayKm > 0) {
      _prefs.setDouble('highwayKm', this.highwayKm + highwayKm);
    }
    if (cityKm > 0) _prefs.setDouble('cityKm', this.cityKm + cityKm);
    if (coastKm > 0) _prefs.setDouble('coastKm', this.coastKm + coastKm);
    notifyListeners();
  }

  /// Engine and horn sounds.
  bool get soundOn => _prefs.getBool('soundOn') ?? true;
  set soundOn(bool v) => _prefs.setBool('soundOn', v);

  /// Steer by tilting the phone (on by default).
  bool get tiltSteering => _prefs.getBool('tiltSteering') ?? true;
  set tiltSteering(bool v) => _prefs.setBool('tiltSteering', v);

  bool get controlsHintSeen => _prefs.getBool('hintSeen') ?? false;
  set controlsHintSeen(bool v) => _prefs.setBool('hintSeen', v);

  /// Premium items the player said they'd pay for. Local only for the MVP;
  /// wire to analytics before launch to actually validate demand.
  Set<String> get premiumInterest =>
      (_prefs.getStringList('interest') ?? const []).toSet();

  void markInterest(String id) {
    final s = premiumInterest..add(id);
    _prefs.setStringList('interest', s.toList());
    notifyListeners();
  }
}

class ProgressScope extends InheritedNotifier<Progress> {
  const ProgressScope({
    super.key,
    required Progress progress,
    required super.child,
  }) : super(notifier: progress);

  static Progress of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ProgressScope>()!.notifier!;
}
