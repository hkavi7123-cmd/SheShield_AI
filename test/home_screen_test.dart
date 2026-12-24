import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheshieldai/home_screen.dart';
import 'package:sheshieldai/services/safety_decision_engine.dart';

void main() {
  group('HomeScreen Dashboard & 5-Tab Navigation Tests', () {
    setUp(() {
      SafetyDecisionEngine.instance.clearAll();
    });

    testWidgets('Renders redesigned Home tab with SOS, Safety Status, grouped sections, and 5-tab NavigationBar',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: HomeScreen(),
        ),
      );
      await tester.pump();

      // App Bar & Quick SOS
      expect(find.text('SheShield AI'), findsOneWidget);
      expect(find.text('SOS'), findsOneWidget);

      // Live Safety Status & Prominent SOS
      expect(find.textContaining('Hello,'), findsOneWidget);
      expect(find.text('TRIGGER EMERGENCY SOS'), findsOneWidget);

      // Grouped Dashboard Sections on Home
      expect(find.text('Protection Center'), findsOneWidget);
      expect(find.text('Location & Navigation'), findsOneWidget);
      expect(find.text('Emergency Assistance'), findsOneWidget);

      // Core Cards inside Grouped Sections
      expect(find.text('Shake Shield'), findsOneWidget);
      expect(find.text('Background Guardian'), findsOneWidget);
      expect(find.text('AI Guardian'), findsOneWidget);
      expect(find.text('Live Location'), findsOneWidget);
      expect(find.text('Safe Zone'), findsOneWidget);
      expect(find.text('Safe Route'), findsOneWidget);
      expect(find.text('Contacts'), findsOneWidget);
      expect(find.text('Nearby Police'), findsOneWidget);
      expect(find.text('Escape Mode'), findsOneWidget);

      // 5 Bottom Navigation Bar Destinations
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Protection'), findsOneWidget);
      expect(find.text('Location'), findsOneWidget);
      expect(find.text('Assistance'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
    });

    testWidgets('Switches cleanly across all 5 tabs and displays dedicated modules',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: HomeScreen(),
        ),
      );
      await tester.pump();

      // 1. Protection Tab
      await tester.tap(find.text('Protection'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Core Protection Shields'), findsOneWidget);
      expect(find.text('Intelligent Sensor Suite'), findsOneWidget);
      expect(find.text('Voice Detection'), findsOneWidget);
      expect(find.text('Motion Spikes'), findsOneWidget);

      // 2. Location Tab
      await tester.tap(find.text('Location'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Location & Route Tools'), findsOneWidget);
      expect(find.text('Live Location & GPS Radar'), findsOneWidget);
      expect(find.text('Safe Zone Geofencing'), findsOneWidget);
      expect(find.text('Safe Route & Transit Shield'), findsOneWidget);
      expect(find.text('Live Location Sharing'), findsOneWidget);

      // 3. Assistance Tab
      await tester.tap(find.text('Assistance'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Rapid Response Tools'), findsOneWidget);
      expect(find.text('Emergency Contacts'), findsOneWidget);
      expect(find.text('Nearby Police Stations'), findsOneWidget);
      expect(find.text('Emergency Escape Mode'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pump();
      expect(find.text('Helplines'), findsOneWidget);
      expect(find.text('Recordings'), findsOneWidget);

      // 4. Profile Tab
      await tester.tap(find.text('Profile'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Account & Tools'), findsOneWidget);
      expect(find.text('App Settings & Preferences'), findsOneWidget);
      expect(find.text('Log Out'), findsOneWidget);
    });

    testWidgets('Renders Home Dashboard cleanly in Dark Mode without overflows',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const HomeScreen(),
        ),
      );
      await tester.pump();

      expect(find.text('SheShield AI'), findsOneWidget);
      expect(find.text('Protection Center'), findsOneWidget);
      expect(find.text('Location & Navigation'), findsOneWidget);
      expect(find.text('Emergency Assistance'), findsOneWidget);
    });

    testWidgets('Supports compact Android screen sizes (360x640) and navigates to SOS and Contacts',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: HomeScreen(),
        ),
      );
      await tester.pump();

      // Verify compact viewport renders cleanly and can navigate to Emergency Contacts
      await tester.ensureVisible(find.text('Contacts'));
      await tester.tap(find.text('Contacts'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Emergency Contacts'), findsOneWidget);

      // Navigate back and verify SOS button opens SosScreen
      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('SOS'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('SOS Emergency'), findsOneWidget);
    });
  });
}
