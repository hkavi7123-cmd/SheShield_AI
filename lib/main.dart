import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';

import 'firebase_options.dart';
import 'splash_screen.dart';
import 'services/settings_service.dart';
import 'connectivity_service.dart';
import 'offline_status_widget.dart';
import 'safety_history_service.dart';
import 'battery_service.dart';
import 'background_guardian_service.dart';
import 'services/recording_storage_service.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Initialize central Settings & Preferences Service
  await SettingsService.instance.init();
  await ConnectivityService.instance.initialize();
  await SafetyHistoryService.instance.initialize();
  await BatteryService.instance.initialize();
  await RecordingStorageService.instance.initialize();
  BackgroundGuardianService.instance.initialize();

  runApp(const SheShieldAI());
}

class SheShieldAI extends StatelessWidget {
  const SheShieldAI({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: SettingsService.instance,
      builder: (context, _) {
        return MaterialApp(
          navigatorKey: appNavigatorKey,
          debugShowCheckedModeBanner: false,
          title: "SheShield AI",
          themeMode: SettingsService.instance.themeMode,
          theme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: const Color(0xFF6C3EF4),
            scaffoldBackgroundColor: const Color(0xFFF7F6FC),
            brightness: Brightness.light,
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: const Color(0xFF6C3EF4),
            scaffoldBackgroundColor: const Color(0xFF0F0E17),
            brightness: Brightness.dark,
          ),
          home: const SplashScreen(),
          builder: (context, child) => Column(
            children: [
              const OfflineStatusWidget(),
              Expanded(child: child ?? const SizedBox.shrink()),
            ],
          ),
        );
      },
    );
  }
}
