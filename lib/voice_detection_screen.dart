import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'screens/emergency_confirmation_screen.dart';
import 'sos_screen.dart';
import 'ai_guardian_service.dart';

/// Premium, production-quality Voice Detection Screen for SheShield AI.
///
/// Features:
/// - Real-time acoustic keyword monitoring for emergency distress triggers
/// - Direct integration with AIGuardianService (VoiceSignalState)
/// - Ripple pulse mic animation during active listening
/// - Interactive keyword reference chips
/// - Emergency override button
/// - Full Light and Dark theme adaptation
class VoiceDetectionScreen extends StatefulWidget {
  const VoiceDetectionScreen({super.key});

  @override
  State<VoiceDetectionScreen> createState() => _VoiceDetectionScreenState();
}

class _VoiceDetectionScreenState extends State<VoiceDetectionScreen>
    with SingleTickerProviderStateMixin {
  final stt.SpeechToText _speech = stt.SpeechToText();

  bool _isListening = false;
  String _spokenText = "Tap 'Start Detection' or speak clearly into the microphone.";

  late AnimationController _rippleController;
  late Animation<double> _rippleAnimation;

  static const Color primaryPurple = Color(0xFF6C3EF4);
  static const Color primaryPurpleDark = Color(0xFF4F27C8);
  static const Color accentRed = Color(0xFFEF4444);

  final List<String> _triggerKeywords = const [
    "Help",
    "Help Me",
    "Save Me",
    "SOS",
    "Emergency",
    "Please Help",
  ];

  @override
  void initState() {
    super.initState();
    _rippleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _rippleAnimation = Tween<double>(begin: 1.0, end: 1.25).animate(
      CurvedAnimation(parent: _rippleController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _speech.stop();
    _rippleController.dispose();
    super.dispose();
  }

  Future<void> startListening() async {
    bool available = false;
    try {
      available = await _speech.initialize(
        onStatus: (status) {
          debugPrint("Speech Status : $status");
          if (status == "done" || status == "notListening") {
            if (mounted && _isListening) {
              _rippleController.stop();
              setState(() => _isListening = false);
            }
          }
        },
        onError: (error) {
          debugPrint("Speech Error : ${error.errorMsg}");
          if (mounted) {
            _rippleController.stop();
            setState(() {
              _isListening = false;
              _spokenText = "Speech Error: ${error.errorMsg}";
            });
          }
        },
      );
    } catch (e) {
      available = false;
    }

    if (!available) {
      if (mounted) {
        setState(() {
          _spokenText = "Microphone or Speech Recognition unavailable. Check permissions.";
        });
      }
      return;
    }

    setState(() {
      _isListening = true;
      _spokenText = "Listening... Say 'Help', 'Save Me', or 'SOS'";
    });

    _rippleController.repeat(reverse: true);

    AIGuardianService.instance.updateVoiceSignal(
      state: VoiceSignalState.listening,
    );

    await _speech.listen(
      listenOptions: stt.SpeechListenOptions(
        listenFor: const Duration(seconds: 45),
        pauseFor: const Duration(seconds: 6),
        partialResults: true,
        cancelOnError: false,
      ),
      onResult: (result) {
        if (!mounted) return;

        setState(() {
          _spokenText = result.recognizedWords.isNotEmpty
              ? result.recognizedWords
              : "Listening...";
        });

        String text = result.recognizedWords.toLowerCase();

        if (text.contains("help") ||
            text.contains("help me") ||
            text.contains("save me") ||
            text.contains("sos") ||
            text.contains("emergency") ||
            text.contains("please help")) {
          // Notify AI Guardian of verified keyword
          AIGuardianService.instance.updateVoiceSignal(
            state: VoiceSignalState.keywordDetected,
            recognizedWords: result.recognizedWords,
          );

          _speech.stop();
          _rippleController.stop();

          setState(() => _isListening = false);

          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => EmergencyConfirmationScreen(
                triggerReason: "Distress Keyword Detected: '${result.recognizedWords}'",
                riskScore: 90,
                detectionSource: "Voice Distress Monitor",
              ),
            ),
          );
        } else {
          AIGuardianService.instance.updateVoiceSignal(
            state: VoiceSignalState.normal,
            recognizedWords: result.recognizedWords,
          );
        }
      },
    );
  }

  Future<void> stopListening() async {
    await _speech.stop();
    _rippleController.stop();

    AIGuardianService.instance.updateVoiceSignal(
      state: VoiceSignalState.normal,
    );

    if (mounted) {
      setState(() {
        _isListening = false;
        _spokenText = "Voice listening stopped. Ready to detect.";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0F0E17) : const Color(0xFFF7F6FC);
    final cardBg = isDark ? const Color(0xFF1B192A) : Colors.white;
    final borderColor = isDark ? const Color(0xFF2B263E) : const Color(0xFFE9E5F5);
    final textPrimary = isDark ? const Color(0xFFF3F4F6) : const Color(0xFF1E1B2E);
    final textSecondary = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: textPrimary, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          "Voice Distress Detection",
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: textPrimary,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Status Badge
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: _isListening
                        ? accentRed.withValues(alpha: 0.12)
                        : primaryPurple.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _isListening
                          ? accentRed.withValues(alpha: 0.3)
                          : primaryPurple.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _isListening ? accentRed : primaryPurple,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _isListening ? "ACTIVE ACOUSTIC LISTENING" : "STANDBY READY",
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: _isListening ? accentRed : primaryPurple,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 28),

              // Animated Mic Sphere
              Center(
                child: AnimatedBuilder(
                  animation: _rippleAnimation,
                  builder: (context, child) {
                    final scale = _isListening ? _rippleAnimation.value : 1.0;
                    return Transform.scale(
                      scale: scale,
                      child: Container(
                        width: 140,
                        height: 140,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _isListening
                              ? accentRed.withValues(alpha: 0.1)
                              : primaryPurple.withValues(alpha: 0.08),
                          boxShadow: [
                            BoxShadow(
                              color: _isListening
                                  ? accentRed.withValues(alpha: 0.25)
                                  : primaryPurple.withValues(alpha: 0.15),
                              blurRadius: 30,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: _isListening
                                  ? [const Color(0xFFFF5252), const Color(0xFFD32F2F)]
                                  : [primaryPurple, primaryPurpleDark],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: Icon(
                            _isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
                            color: Colors.white,
                            size: 60,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 32),

              // Transcript Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: _isListening ? accentRed.withValues(alpha: 0.4) : borderColor,
                    width: _isListening ? 1.5 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "LIVE AUDIO TRANSCRIPTION",
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                            color: textSecondary,
                          ),
                        ),
                        Icon(
                          Icons.graphic_eq_rounded,
                          size: 18,
                          color: _isListening ? accentRed : textSecondary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _spokenText,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.45,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Distress Keywords Chips
              Text(
                "SUPPORTED EMERGENCY KEYWORDS",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                  color: textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _triggerKeywords.map((kw) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.flash_on_rounded, size: 13, color: accentRed),
                        const SizedBox(width: 5),
                        Text(
                          "\"$kw\"",
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),

              const SizedBox(height: 28),

              // Action Buttons
              SizedBox(
                height: 52,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: _isListening
                          ? [const Color(0xFFEF4444), const Color(0xFFDC2626)]
                          : [primaryPurple, primaryPurpleDark],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: (_isListening ? accentRed : primaryPurple).withValues(alpha: 0.35),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: () {
                      if (_isListening) {
                        stopListening();
                      } else {
                        startListening();
                      }
                    },
                    icon: Icon(
                      _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                      color: Colors.white,
                    ),
                    label: Text(
                      _isListening ? "Stop Voice Listening" : "Start Voice Detection",
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Direct Manual SOS Trigger
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: accentRed.withValues(alpha: 0.5)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SosScreen()),
                  );
                },
                icon: const Icon(Icons.emergency_rounded, color: accentRed),
                label: const Text(
                  "Trigger Manual SOS Now",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: accentRed,
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Android OS Voice Privacy Disclosure Card
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1B192A) : const Color(0xFFF3F0FF),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: primaryPurple.withValues(alpha: 0.2)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline_rounded, color: primaryPurple, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Android Microphone Privacy Policy",
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "Android OS restricts ambient background microphone access when the phone screen is locked or asleep. Voice detection operates while the screen is awake or during active navigation. When the phone screen is locked, use Shake-to-SOS for reliable background protection.",
                            style: TextStyle(
                              fontSize: 11.5,
                              color: textSecondary,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}