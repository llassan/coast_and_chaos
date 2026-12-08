import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'state/progress.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final progress = await Progress.load();
  runApp(CoastChaosApp(progress: progress));
}

class CoastChaosApp extends StatelessWidget {
  const CoastChaosApp({super.key, required this.progress});
  final Progress progress;

  @override
  Widget build(BuildContext context) {
    return ProgressScope(
      progress: progress,
      child: MaterialApp(
        title: 'Coast & Chaos',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFFFF8F00),
            brightness: Brightness.dark,
          ),
          scaffoldBackgroundColor: const Color(0xFF0E141B),
        ),
        home: const HomeScreen(),
      ),
    );
  }
}
