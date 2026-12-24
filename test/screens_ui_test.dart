import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheshieldai/onboarding_screen.dart';
import 'package:sheshieldai/login_screen.dart';
import 'package:sheshieldai/signup_screen.dart';
import 'package:sheshieldai/voice_detection_screen.dart';

void main() {
  group('SheShield AI Redesigned Screens UI Tests', () {
    testWidgets('OnboardingScreen renders slides and page progression cleanly',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: OnboardingScreen(),
        ),
      );
      await tester.pump();

      expect(find.text('SheShield AI'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      expect(find.text('Your AI Safety Shield'), findsOneWidget);
      expect(find.text('Next Step'), findsOneWidget);

      // Tap Next Step
      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();

      expect(find.text('Smart Danger Detection'), findsOneWidget);
    });

    testWidgets('LoginScreen renders modern input fields and branding cleanly',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: LoginScreen(),
        ),
      );
      await tester.pump();

      expect(find.text('Welcome Back'), findsOneWidget);
      expect(find.text('EMAIL ADDRESS'), findsOneWidget);
      expect(find.text('PASSWORD'), findsOneWidget);
      expect(find.text('Sign In to SheShield'), findsOneWidget);
      expect(find.text('Create Account'), findsOneWidget);
    });

    testWidgets('SignupScreen renders all required profile fields cleanly',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SignupScreen(),
        ),
      );
      await tester.pump();

      expect(find.text('Create Account'), findsOneWidget);
      expect(find.text('Join SheShield AI'), findsOneWidget);
      expect(find.text('FULL NAME'), findsOneWidget);
      expect(find.text('EMAIL ADDRESS'), findsOneWidget);
      expect(find.text('PHONE NUMBER'), findsOneWidget);
      expect(find.text('Create My Account'), findsOneWidget);
    });

    testWidgets('VoiceDetectionScreen renders acoustic monitor and emergency keyword chips',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: VoiceDetectionScreen(),
        ),
      );
      await tester.pump();

      expect(find.text('Voice Distress Detection'), findsOneWidget);
      expect(find.text('SUPPORTED EMERGENCY KEYWORDS'), findsOneWidget);
      expect(find.text('"Help"'), findsOneWidget);
      expect(find.text('"Save Me"'), findsOneWidget);
      expect(find.text('"SOS"'), findsOneWidget);
      expect(find.text('Start Voice Detection'), findsOneWidget);
      expect(find.text('Trigger Manual SOS Now'), findsOneWidget);
    });
  });
}
