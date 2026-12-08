import 'package:coast_chaos/main.dart';
import 'package:coast_chaos/screens/drive_screen.dart';
import 'package:coast_chaos/state/progress.dart';
import 'package:material_ui/material_ui.dart' show Icons, Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<Progress> setup(WidgetTester tester) async {
    tester.view.physicalSize = const Size(2400, 1080);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'hintSeen': true});
    return Progress.load();
  }

  testWidgets('home lists locations and opens garage', (tester) async {
    final progress = await setup(tester);
    await tester.pumpWidget(CoastChaosApp(progress: progress));
    expect(find.text('City Rush'), findsOneWidget);
    expect(find.text('Coastal Breeze'), findsOneWidget);
    await tester.tap(find.text('Garage'));
    await tester.pumpAndSettle();
    expect(find.text('Drive this car'), findsNothing); // Bolt already selected
    await tester.tap(find.text('Cruise'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Drive this car'));
    await tester.pumpAndSettle();
    expect(progress.selectedCarId, 'cruise');
    await tester.tap(find.text('Aero X'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unlock with Premium'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I want this'));
    await tester.pumpAndSettle();
    expect(progress.premiumInterest, contains('car_aero'));
  });

  testWidgets('coast drive passes a landmark and switches perspective', (
    tester,
  ) async {
    final progress = await setup(tester);
    await tester.pumpWidget(CoastChaosApp(progress: progress));
    await tester.tap(find.text('Coastal Breeze'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(DriveScreen), findsOneWidget);
    final gas = find.text('GAS');
    final g = await tester.startGesture(tester.getCenter(gas));
    var sawLandmark = false;
    for (var i = 0; i < 60 * 120 && !sawLandmark; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (i % 20 == 0) {
        sawLandmark = find.byIcon(Icons.place).evaluate().isNotEmpty;
      }
    }
    await g.up();
    expect(tester.takeException(), isNull);
    expect(sawLandmark, isTrue, reason: 'landmark toast shown');
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Top-down'));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
  });

  testWidgets('ghat highway opens in driver view and switches', (tester) async {
    final progress = await setup(tester);
    await tester.pumpWidget(CoastChaosApp(progress: progress));
    await tester.tap(find.text('Ghat Highway'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(DriveScreen), findsOneWidget);
    final g = await tester.startGesture(tester.getCenter(find.text('GAS')));
    for (var i = 0; i < 60 * 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    expect(tester.takeException(), isNull);
    expect(find.textContaining(RegExp(r'^D\d')), findsOneWidget);
    await tester.tap(find.text('Side'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.tap(find.text('Driver'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.takeException(), isNull);
  });
}
