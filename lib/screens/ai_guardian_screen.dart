import 'dart:async';
import 'package:flutter/material.dart';

import '../ai_guardian_service.dart';
import '../ai_risk_engine.dart';
import '../sos_screen.dart';
import '../voice_detection_screen.dart';
import '../movement_detection_screen.dart';
import '../live_location_screen.dart';
import '../services/safety_decision_engine.dart';
import '../services/dempster_shafer_service.dart';
import '../models/safety_evidence.dart';

/// Premium, production-quality AI Guardian Safety Dashboard for SheShield AI.
///
/// Features:
/// - Real-time multi-sensor telemetry & AI Risk Score
/// - Dempster–Shafer Theory (DST) belief-based evidence fusion
/// - Animated circular safety indicator
/// - 4 Visually distinct evidence cards (Voice, Motion, Safe Zone, Route)
/// - Expandable evidence contribution breakdown
/// - Immediate unblocked Manual SOS trigger
/// - Full light & dark theme support
class AIGuardianScreen extends StatefulWidget {
  const AIGuardianScreen({super.key});

  @override
  State<AIGuardianScreen> createState() => _AIGuardianScreenState();
}

class _AIGuardianScreenState extends State<AIGuardianScreen>
    with SingleTickerProviderStateMixin {
  final AIGuardianService _guardianService = AIGuardianService.instance;

  late StreamSubscription<AIGuardianSnapshot> _guardianSub;
  late AIGuardianSnapshot _currentSnapshot;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _currentSnapshot = _guardianService.snapshot;

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(
      begin: 0.95,
      end: 1.05,
    ).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: Curves.easeInOut,
      ),
    );

    _guardianSub = _guardianService.stream.listen((snapshot) {
      if (!mounted) return;
      setState(() {
        _currentSnapshot = snapshot;
      });
    });
  }

  @override
  void dispose() {
    _guardianSub.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  // ===========================================================================
  // THEME & COLOR HELPERS
  // ===========================================================================

  static const Color primaryPurple = Color(0xFF6C3EF4);
  static const Color primaryPurpleLight = Color(0xFF8B5CF6);
  static const Color accentAmber = Color(0xFFF59E0B);
  static const Color accentOrange = Color(0xFFF97316);
  static const Color accentRed = Color(0xFFEF4444);
  static const Color accentGreen = Color(0xFF10B981);

  Color _getAssessmentColor(DstAssessmentLevel level) {
    switch (level) {
      case DstAssessmentLevel.safe:
        return accentGreen;
      case DstAssessmentLevel.attention:
        return accentAmber;
      case DstAssessmentLevel.warning:
        return accentOrange;
      case DstAssessmentLevel.emergency:
        return accentRed;
      case DstAssessmentLevel.inconclusive:
        return primaryPurpleLight;
    }
  }

  IconData _getAssessmentIcon(DstAssessmentLevel level) {
    switch (level) {
      case DstAssessmentLevel.safe:
        return Icons.verified_user_rounded;
      case DstAssessmentLevel.attention:
        return Icons.info_outline_rounded;
      case DstAssessmentLevel.warning:
        return Icons.warning_amber_rounded;
      case DstAssessmentLevel.emergency:
        return Icons.emergency_rounded;
      case DstAssessmentLevel.inconclusive:
        return Icons.psychology_rounded;
    }
  }

  Color _getRiskColor(RiskLevel level) {
    switch (level) {
      case RiskLevel.safe:
        return accentGreen;
      case RiskLevel.attention:
        return accentAmber;
      case RiskLevel.warning:
        return accentOrange;
      case RiskLevel.emergency:
        return accentRed;
    }
  }

  String _formatTime(DateTime dt) {
    final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final minute = dt.minute.toString().padLeft(2, '0');
    final second = dt.second.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? "PM" : "AM";
    return "$hour:$minute:$second $period";
  }

  SafetyEvidence? _findEvidence(
      List<SafetyEvidence> list, EvidenceSource source) {
    for (final e in list) {
      if (e.source == source) return e;
    }
    return null;
  }

  // ===========================================================================
  // MAIN BUILD
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgColor = isDark ? const Color(0xFF0F0D1B) : const Color(0xFFF7F6FC);
    final surfaceColor = isDark ? const Color(0xFF1A1728) : Colors.white;
    final borderColor = isDark ? const Color(0xFF2B263F) : const Color(0xFFECE7F7);
    final textPrimary = isDark ? const Color(0xFFF3F4F6) : const Color(0xFF1A1528);
    final textSecondary = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: _buildAppBar(context, isDark),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: SafetyDecisionEngine.instance,
          builder: (context, _) {
            final dstResult = SafetyDecisionEngine.instance.result;
            final assessmentColor = _getAssessmentColor(dstResult.assessmentLevel);

            return SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Live Monitoring Status & Timestamp Header Card
                  _buildLiveStatusHeader(
                    isDark: isDark,
                    surfaceColor: surfaceColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    assessmentColor: assessmentColor,
                  ),

                  const SizedBox(height: 16),

                  // 2. Large Animated Circular Safety Indicator (DST Assessment)
                  _buildCircularSafetyHero(
                    result: dstResult,
                    assessmentColor: assessmentColor,
                    isDark: isDark,
                    surfaceColor: surfaceColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),

                  const SizedBox(height: 16),

                  // 3. Dempster–Shafer Evidence Fusion Card (Belief, Plausibility, etc.)
                  _buildDempsterShaferCard(
                    result: dstResult,
                    assessmentColor: assessmentColor,
                    isDark: isDark,
                    surfaceColor: surfaceColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),

                  const SizedBox(height: 16),

                  // 4. Four Visually Distinct Evidence Cards
                  _buildFourEvidenceCardsGrid(
                    evidences: dstResult.evidenceSources,
                    isDark: isDark,
                    surfaceColor: surfaceColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),

                  const SizedBox(height: 16),

                  // 5. Expandable Evidence Details & Contribution Breakdown
                  _buildEvidenceDetailsSection(
                    result: dstResult,
                    isDark: isDark,
                    surfaceColor: surfaceColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),

                  const SizedBox(height: 16),

                  // 6. AI Risk Engine Telemetry & Decision Insights
                  _buildRiskEngineTelemetryCard(
                    isDark: isDark,
                    surfaceColor: surfaceColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),

                  const SizedBox(height: 20),

                  // 7. Protection Lifecycle Action Button
                  _buildProtectionActionButton(),

                  const SizedBox(height: 12),

                  // 8. Unconditional Manual Emergency SOS Button
                  _buildManualSosTriggerButton(),

                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  // ===========================================================================
  // 1. APP BAR
  // ===========================================================================

  PreferredSizeWidget _buildAppBar(BuildContext context, bool isDark) {
    return AppBar(
      backgroundColor: isDark ? const Color(0xFF161324) : primaryPurple,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: true,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        tooltip: "Back",
        onPressed: () => Navigator.maybePop(context),
      ),
      title: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.shield_rounded, size: 22, color: Colors.white),
          SizedBox(width: 8),
          Text(
            "AI Guardian",
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
              color: Colors.white,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.tune_rounded),
          tooltip: "Simulate Signals",
          onPressed: _showSimulationBottomSheet,
        ),
        IconButton(
          icon: const Icon(Icons.info_outline_rounded),
          tooltip: "System Architecture",
          onPressed: _showArchitectureDialog,
        ),
      ],
    );
  }

  // ===========================================================================
  // 2. LIVE STATUS HEADER BAR
  // ===========================================================================

  Widget _buildLiveStatusHeader({
    required bool isDark,
    required Color surfaceColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required Color assessmentColor,
  }) {
    final isActive = _currentSnapshot.isProtectionActive;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Live status badge
          Row(
            children: [
              AnimatedBuilder(
                animation: _pulseAnimation,
                builder: (context, child) {
                  return Transform.scale(
                    scale: isActive ? _pulseAnimation.value : 1.0,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isActive ? accentGreen : Colors.grey.shade400,
                        boxShadow: isActive
                            ? [
                                BoxShadow(
                                  color: accentGreen.withValues(alpha: 0.6),
                                  blurRadius: 6,
                                  spreadRadius: 1,
                                ),
                              ]
                            : null,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              Text(
                isActive ? "LIVE MONITORING ACTIVE" : "MONITORING PAUSED",
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: isActive ? primaryPurpleLight : textSecondary,
                ),
              ),
            ],
          ),

          // Last updated timestamp
          Row(
            children: [
              Icon(
                Icons.schedule_rounded,
                size: 13,
                color: textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                "Updated ${_formatTime(_currentSnapshot.lastHeartbeat)}",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 3. LARGE ANIMATED CIRCULAR SAFETY HERO
  // ===========================================================================

  Widget _buildCircularSafetyHero({
    required DSTResult result,
    required Color assessmentColor,
    required bool isDark,
    required Color surfaceColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final level = result.assessmentLevel;
    final isCritical = level == DstAssessmentLevel.emergency ||
        level == DstAssessmentLevel.warning ||
        level == DstAssessmentLevel.attention;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: assessmentColor.withValues(alpha: isCritical ? 0.35 : 0.15),
          width: isCritical ? 1.8 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: assessmentColor.withValues(alpha: isCritical ? 0.15 : 0.05),
            blurRadius: isCritical ? 18 : 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header inside Hero
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "SITUATIONAL ASSESSMENT",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: textSecondary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: assessmentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      level.emoji,
                      style: const TextStyle(fontSize: 13),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      level.label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: assessmentColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Pulsing Circular Indicator
          AnimatedBuilder(
            animation: _pulseAnimation,
            builder: (context, child) {
              return Transform.scale(
                scale: isCritical ? _pulseAnimation.value : 1.0,
                child: child,
              );
            },
            child: Container(
              width: 175,
              height: 175,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    assessmentColor.withValues(alpha: 0.18),
                    assessmentColor.withValues(alpha: 0.05),
                    surfaceColor,
                  ],
                  stops: const [0.0, 0.7, 1.0],
                ),
                border: Border.all(
                  color: assessmentColor.withValues(alpha: 0.45),
                  width: 3.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: assessmentColor.withValues(alpha: 0.25),
                    blurRadius: 20,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _getAssessmentIcon(level),
                      size: 46,
                      color: assessmentColor,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      level.label,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                        color: assessmentColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: assessmentColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        "Bel(E): ${(result.beliefEmergency * 100).toStringAsFixed(1)}%",
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 20),

          // Assessment Description Box
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: assessmentColor.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: assessmentColor.withValues(alpha: 0.22),
              ),
            ),
            child: Text(
              result.explanation.isNotEmpty ? result.explanation : level.description,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w500,
                color: isDark ? const Color(0xFFE5E7EB) : const Color(0xFF374151),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 4. DEMPSTER–SHAFER EVIDENCE FUSION SECTION
  // ===========================================================================

  Widget _buildDempsterShaferCard({
    required DSTResult result,
    required Color assessmentColor,
    required bool isDark,
    required Color surfaceColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: primaryPurple.withValues(alpha: 0.2),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with Conflict K badge
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: primaryPurple.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.psychology_rounded,
                  color: primaryPurpleLight,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "DEMPSTER–SHAFER EVIDENCE FUSION",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: primaryPurpleLight,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Multi-Sensor Epistemic Belief Gauges",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: result.conflictK > 0.4
                      ? accentRed.withValues(alpha: 0.15)
                      : primaryPurple.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: result.conflictK > 0.4
                        ? accentRed.withValues(alpha: 0.3)
                        : primaryPurple.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  "Conflict K = ${(result.conflictK * 100).toStringAsFixed(1)}%",
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: result.conflictK > 0.4 ? accentRed : primaryPurpleLight,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // 1. Belief Bel(E)
          _buildDstGaugeRow(
            label: "Belief Bel(E)",
            value: result.beliefEmergency,
            gaugeColor: accentRed,
            subtitle: "Evidence mass directly supporting Emergency hypothesis",
            isDark: isDark,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
          ),

          const SizedBox(height: 12),

          // 2. Plausibility Pl(E)
          _buildDstGaugeRow(
            label: "Plausibility Pl(E)",
            value: result.plausibilityEmergency,
            gaugeColor: accentAmber,
            subtitle: "Upper plausible boundary (1 - Bel(~E)) not ruled out by evidence",
            isDark: isDark,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
          ),

          const SizedBox(height: 12),

          // 3. Uncertainty m(Theta)
          _buildDstGaugeRow(
            label: "Uncertainty m(Θ)",
            value: result.massTheta,
            gaugeColor: primaryPurple,
            subtitle: "Unassigned mass / sensor ignorance across Frame of Discernment",
            isDark: isDark,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
          ),

          const SizedBox(height: 12),

          // 4. Conflict Metric K
          _buildDstGaugeRow(
            label: "Conflict Metric K",
            value: result.conflictK,
            gaugeColor: result.conflictK > 0.4 ? accentRed : primaryPurpleLight,
            subtitle: "Degree of contradictory evidence across active sensor streams",
            isDark: isDark,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
          ),

          const SizedBox(height: 14),

          // Mathematical Disclaimer
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF221E34)
                  : const Color(0xFFF3F0FC),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 15,
                  color: primaryPurpleLight,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Dempster–Shafer Theory measures accumulated epistemic support across independent sensors. Bel(E) represents evidence belief mass, not a calibrated emergency probability or medical guarantee.",
                    style: TextStyle(
                      fontSize: 10.5,
                      color: isDark ? const Color(0xFFB0ACC0) : const Color(0xFF5E5873),
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDstGaugeRow({
    required String label,
    required double value,
    required Color gaugeColor,
    required String subtitle,
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final clamped = value.clamp(0.0, 1.0);
    final pct = (clamped * 100).toStringAsFixed(1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: gaugeColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                "$pct%",
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: gaugeColor,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: clamped,
            minHeight: 7,
            backgroundColor: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.grey.shade200,
            valueColor: AlwaysStoppedAnimation<Color>(gaugeColor),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 10,
            color: textSecondary,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // 5. FOUR VISUALLY DISTINCT EVIDENCE CARDS
  // ===========================================================================

  Widget _buildFourEvidenceCardsGrid({
    required List<SafetyEvidence> evidences,
    required bool isDark,
    required Color surfaceColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final voiceEvidence = _findEvidence(evidences, EvidenceSource.voice);
    final motionEvidence = _findEvidence(evidences, EvidenceSource.motion);
    final safeZoneEvidence = _findEvidence(evidences, EvidenceSource.safeZone);
    final routeEvidence = _findEvidence(evidences, EvidenceSource.transport);

    final isVoiceWarning =
        _currentSnapshot.voiceState == VoiceSignalState.keywordDetected;
    final isMotionWarning =
        _currentSnapshot.movementState == MovementSignalState.abnormal;
    final isSafeZoneWarning = _currentSnapshot.safeZoneExit;
    final isRouteWarning =
        _currentSnapshot.routeState == RouteSignalState.unusual;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "EVIDENCE SOURCES",
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: textSecondary,
                ),
              ),
              Text(
                "Tap card to open sensor",
                style: TextStyle(
                  fontSize: 10.5,
                  color: textSecondary,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Row 1: Voice + Motion
        Row(
          children: [
            Expanded(
              child: _buildEvidenceCard(
                title: "VOICE DETECTION",
                icon: Icons.record_voice_over_rounded,
                iconColor: isVoiceWarning ? accentRed : primaryPurple,
                status: _currentSnapshot.voiceState.label,
                detail: _currentSnapshot.lastSpokenWords != null
                    ? '"${_currentSnapshot.lastSpokenWords}"'
                    : _currentSnapshot.voiceState.detail,
                availability: _currentSnapshot.isProtectionActive
                    ? "Mic Active"
                    : "Standby",
                timestamp: voiceEvidence != null
                    ? _formatTime(voiceEvidence.timestamp)
                    : _formatTime(_currentSnapshot.lastHeartbeat),
                isWarning: isVoiceWarning,
                isDark: isDark,
                surfaceColor: surfaceColor,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const VoiceDetectionScreen(),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildEvidenceCard(
                title: "MOTION & IMPACT",
                icon: Icons.sensors_rounded,
                iconColor: isMotionWarning ? accentRed : const Color(0xFF0284C7),
                status: _currentSnapshot.movementState.label,
                detail:
                    "${_currentSnapshot.movementIntensity.toStringAsFixed(1)} m/s² accel",
                availability: _currentSnapshot.isProtectionActive
                    ? "Sensor Active"
                    : "Standby",
                timestamp: motionEvidence != null
                    ? _formatTime(motionEvidence.timestamp)
                    : _formatTime(_currentSnapshot.lastHeartbeat),
                isWarning: isMotionWarning,
                isDark: isDark,
                surfaceColor: surfaceColor,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const MovementDetectionScreen(),
                    ),
                  );
                },
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        // Row 2: Safe Zone + Route Status
        Row(
          children: [
            Expanded(
              child: _buildEvidenceCard(
                title: "SAFE ZONE",
                icon: Icons.fmd_good_rounded,
                iconColor: isSafeZoneWarning ? accentOrange : accentGreen,
                status: _currentSnapshot.safeZoneExit
                    ? "Outside Safe Zone"
                    : "Inside Safe Zone",
                detail: _currentSnapshot.safeZoneExit
                    ? "Outside perimeter"
                    : "Within safe radius",
                availability: "Geofencing",
                timestamp: safeZoneEvidence != null
                    ? _formatTime(safeZoneEvidence.timestamp)
                    : _formatTime(_currentSnapshot.lastHeartbeat),
                isWarning: isSafeZoneWarning,
                isDark: isDark,
                surfaceColor: surfaceColor,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const LiveLocationScreen(),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildEvidenceCard(
                title: "ROUTE STATUS",
                icon: Icons.alt_route_rounded,
                iconColor: isRouteWarning ? accentOrange : const Color(0xFF059669),
                status: _currentSnapshot.routeState.label,
                detail:
                    "${_currentSnapshot.currentSpeedKmh.toStringAsFixed(0)} km/h • ${_currentSnapshot.routeState == RouteSignalState.normal ? 'Regular' : 'Checking'}",
                availability: _currentSnapshot.locationState.label,
                timestamp: routeEvidence != null
                    ? _formatTime(routeEvidence.timestamp)
                    : _formatTime(_currentSnapshot.lastHeartbeat),
                isWarning: isRouteWarning,
                isDark: isDark,
                surfaceColor: surfaceColor,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const LiveLocationScreen(),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEvidenceCard({
    required String title,
    required IconData icon,
    required Color iconColor,
    required String status,
    required String detail,
    required String availability,
    required String timestamp,
    required bool isWarning,
    required bool isDark,
    required Color surfaceColor,
    required Color textPrimary,
    required Color textSecondary,
    required VoidCallback onTap,
  }) {
    final cardBorder = isWarning
        ? (isDark ? accentRed.withValues(alpha: 0.5) : accentRed.withValues(alpha: 0.35))
        : (isDark ? const Color(0xFF2E2A44) : const Color(0xFFECE7F7));

    final cardBg = isWarning
        ? (isDark ? const Color(0xFF28131C) : const Color(0xFFFFF1F2))
        : surfaceColor;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: cardBorder,
            width: isWarning ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: isWarning
                  ? accentRed.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Title + Icon
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: isWarning ? accentRed : textSecondary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 16, color: iconColor),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // Status Label
            Text(
              status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isWarning ? accentRed : textPrimary,
              ),
            ),

            const SizedBox(height: 3),

            // Telemetry Reading / Detail
            Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: isWarning
                    ? (isDark ? const Color(0xFFFCA5A5) : const Color(0xFF991B1B))
                    : textSecondary,
              ),
            ),

            const SizedBox(height: 8),

            // Availability & Timestamp Footer
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isWarning ? accentRed : accentGreen,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          availability,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            color: textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  timestamp,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // 6. EXPANDABLE EVIDENCE DETAILS & CONTRIBUTION SECTION
  // ===========================================================================

  Widget _buildEvidenceDetailsSection({
    required DSTResult result,
    required bool isDark,
    required Color surfaceColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final sources = result.evidenceSources;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: false,
            tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            leading: Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: primaryPurple.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.analytics_outlined,
                size: 20,
                color: primaryPurpleLight,
              ),
            ),
            title: Text(
              "Evidence Details & Contributions",
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
                color: textPrimary,
              ),
            ),
            subtitle: Text(
              "${sources.length} active sensor stream${sources.length == 1 ? '' : 's'} fused",
              style: TextStyle(
                fontSize: 11,
                color: textSecondary,
              ),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Divider(),
                    const SizedBox(height: 6),

                    if (sources.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF221F33)
                              : const Color(0xFFF3F0FC),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          "No external sensor anomalies active. The engine is operating at baseline uncertainty (m(Θ) = 1.0).",
                          style: TextStyle(
                            fontSize: 11.5,
                            fontStyle: FontStyle.italic,
                            color: textSecondary,
                          ),
                        ),
                      )
                    else
                      ...sources.map((e) => _buildEvidenceDetailItem(
                            evidence: e,
                            isDark: isDark,
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                          )),

                    const SizedBox(height: 10),

                    // Synthesized mathematical justification
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1E1A30)
                            : const Color(0xFFF7F5FE),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: primaryPurple.withValues(alpha: 0.15),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "DST MATHEMATICAL SYNTHESIS",
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.8,
                              color: primaryPurpleLight,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            result.explanation,
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.35,
                              color: textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEvidenceDetailItem({
    required SafetyEvidence evidence,
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    IconData icon;
    switch (evidence.source) {
      case EvidenceSource.voice:
        icon = Icons.record_voice_over_rounded;
        break;
      case EvidenceSource.motion:
        icon = Icons.sensors_rounded;
        break;
      case EvidenceSource.safeZone:
        icon = Icons.fmd_good_rounded;
        break;
      case EvidenceSource.transport:
        icon = Icons.alt_route_rounded;
        break;
      case EvidenceSource.systemHealth:
        icon = Icons.battery_charging_full_rounded;
        break;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF231F36) : const Color(0xFFF9F8FD),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? const Color(0xFF332E4D) : const Color(0xFFEAE6F5),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: primaryPurpleLight),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    evidence.source.label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                ),
                Text(
                  _formatTime(evidence.timestamp),
                  style: TextStyle(fontSize: 10, color: textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              evidence.detail,
              style: TextStyle(fontSize: 11, color: textSecondary),
            ),
            const SizedBox(height: 6),
            // Mass allocation badges
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _buildMassBadge("m(E)", evidence.massEmergency, accentRed),
                _buildMassBadge("m(~E)", evidence.massNotEmergency, accentGreen),
                _buildMassBadge("m(Θ)", evidence.massTheta, primaryPurple),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    "Rel: ${(evidence.reliability * 100).toStringAsFixed(0)}%",
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMassBadge(String label, double value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        "$label: ${(value * 100).toStringAsFixed(0)}%",
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  // ===========================================================================
  // 7. AI RISK ENGINE TELEMETRY CARD
  // ===========================================================================

  Widget _buildRiskEngineTelemetryCard({
    required bool isDark,
    required Color surfaceColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final int score = _currentSnapshot.riskScore;
    final RiskLevel level = _currentSnapshot.riskLevel;
    final Color riskColor = _getRiskColor(level);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: riskColor.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: riskColor.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.speed_rounded, size: 18, color: riskColor),
                  const SizedBox(width: 8),
                  Text(
                    "AI Risk Engine",
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: riskColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  "Score: $score/100",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: riskColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: score.clamp(0, 100) / 100,
              minHeight: 8,
              backgroundColor: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.grey.shade200,
              valueColor: AlwaysStoppedAnimation<Color>(riskColor),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: riskColor.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              _currentSnapshot.decisionReason,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: textPrimary,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 8. PROTECTION LIFECYCLE ACTION BUTTON
  // ===========================================================================

  Widget _buildProtectionActionButton() {
    final isActive = _currentSnapshot.isProtectionActive;

    return SizedBox(
      height: 54,
      child: ElevatedButton.icon(
        onPressed: () {
          if (isActive) {
            _guardianService.stopProtection();
          } else {
            _guardianService.startProtection();
          }
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: isActive ? accentOrange : primaryPurple,
          foregroundColor: Colors.white,
          elevation: 3,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        icon: Icon(
          isActive ? Icons.stop_circle_rounded : Icons.security_rounded,
          size: 22,
        ),
        label: Text(
          isActive ? "STOP PROTECTION" : "START AI PROTECTION",
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // 9. UNCONDITIONAL MANUAL EMERGENCY SOS BUTTON
  // ===========================================================================

  Widget _buildManualSosTriggerButton() {
    return SizedBox(
      height: 52,
      child: ElevatedButton.icon(
        onPressed: () {
          // Manual SOS has highest priority: immediately triggers emergency
          // alert without gating or delay from DST or any background engine.
          _guardianService.triggerManualSos();

          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const SosScreen(),
            ),
          );
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: accentRed,
          foregroundColor: Colors.white,
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        icon: const Icon(
          Icons.emergency_rounded,
          size: 22,
        ),
        label: const Text(
          "TRIGGER MANUAL SOS",
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // 10. SIMULATION MODAL SHEET
  // ===========================================================================

  void _showSimulationBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final isDarkModal = Theme.of(context).brightness == Brightness.dark;
            final modalBg = isDarkModal ? const Color(0xFF1A1728) : Colors.white;

            return Container(
              color: modalBg,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "Simulate Signals & Verify Decision",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: primaryPurpleLight,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Text(
                    "Inject simulated telemetry signals to test Dempster–Shafer evidence fusion in real time:",
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 14),

                  // Option 1: Safe baseline
                  _buildSimButton(
                    title: "🟢 Reset All Signals to Normal",
                    subtitle: "Safe baseline (m(Theta) = 1.0 or safe evidence)",
                    onTap: () {
                      _guardianService.updateVoiceSignal(
                        state: VoiceSignalState.normal,
                        recognizedWords: null,
                      );
                      _guardianService.updateMovementSignal(
                        state: MovementSignalState.normal,
                        intensity: 1.2,
                      );
                      _guardianService.updateRouteSignal(RouteSignalState.normal);
                      _guardianService.updateSafeZoneSignal(hasExitedSafeZone: false);
                      _guardianService.cancelManualSos();
                      Navigator.pop(ctx);
                    },
                  ),

                  // Option 2: High movement only
                  _buildSimButton(
                    title: "🟡 High Movement Only",
                    subtitle: "Yields ATTENTION state (low emergency belief)",
                    onTap: () {
                      _guardianService.updateMovementSignal(
                        state: MovementSignalState.high,
                        intensity: 15.0,
                      );
                      Navigator.pop(ctx);
                    },
                  ),

                  // Option 3: Voice Keyword + Abnormal Movement
                  _buildSimButton(
                    title: "🟠 Voice Keyword + Abnormal Movement",
                    subtitle: "Fused evidence elevates Bel(E) significantly",
                    onTap: () {
                      _guardianService.updateVoiceSignal(
                        state: VoiceSignalState.keywordDetected,
                        recognizedWords: "help me please",
                      );
                      _guardianService.updateMovementSignal(
                        state: MovementSignalState.abnormal,
                        intensity: 24.5,
                      );
                      Navigator.pop(ctx);
                    },
                  ),

                  // Option 4: Unusual Route + Safe Zone Exit
                  _buildSimButton(
                    title: "🟠 Unusual Route + Safe Zone Exit",
                    subtitle: "Multiple contextual deviation evidence items",
                    onTap: () {
                      _guardianService.updateRouteSignal(
                        RouteSignalState.unusual,
                        reason: "Sudden high speed deviation off established route.",
                      );
                      _guardianService.updateSafeZoneSignal(hasExitedSafeZone: true);
                      Navigator.pop(ctx);
                    },
                  ),

                  // Option 5: Manual SOS
                  _buildSimButton(
                    title: "🔴 Manual SOS Event",
                    subtitle: "Immediate emergency escalation (unconditional)",
                    onTap: () {
                      _guardianService.triggerManualSos(
                        reason: "Simulated SOS button tap.",
                      );
                      Navigator.pop(ctx);
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSimButton({
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: Colors.deepPurple.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.deepPurple.withValues(alpha: 0.12)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.grey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // 11. ARCHITECTURE DIALOG
  // ===========================================================================

  void _showArchitectureDialog() {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(Icons.shield_rounded, color: primaryPurple),
              SizedBox(width: 8),
              Text(
                "AI Guardian Engine",
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
            ],
          ),
          content: const SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "Dempster–Shafer Theory (DST) Architecture:",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                SizedBox(height: 8),
                Text(
                  "• Frame of Discernment: Θ = {EMERGENCY, NOT_EMERGENCY}\n"
                  "• Basic Probability Assignment (BPA): Sensors assign masses m(E), m(~E), and m(Θ) representing ignorance.\n"
                  "• Dempster's Combination Rule: Multi-source orthogonal sum fuses independent sensors into collective belief Bel(E) and plausibility Pl(E).\n"
                  "• Conflict Metric K: Quantifies contradictory sensor readings.\n"
                  "• Manual SOS: Bypasses all models to trigger immediate response.",
                  style: TextStyle(fontSize: 12, height: 1.4),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Close"),
            ),
          ],
        );
      },
    );
  }
}
