import 'package:flutter/foundation.dart';

import 'ai_risk_engine.dart';

enum SmartSosLevel {
  monitoring,
  warning,
  prepare,
  emergency,
}

class SmartSosResult {
  final SmartSosLevel level;
  final int riskScore;
  final String title;
  final String message;
  final bool shouldEscalate;
  final DateTime evaluatedAt;

  const SmartSosResult({
    required this.level,
    required this.riskScore,
    required this.title,
    required this.message,
    required this.shouldEscalate,
    required this.evaluatedAt,
  });
}

class SmartSosService extends ChangeNotifier {
  static final SmartSosService instance =
  SmartSosService._internal();

  SmartSosService._internal();

  SmartSosResult _result = SmartSosResult(
    level: SmartSosLevel.monitoring,
    riskScore: 0,
    title: "MONITORING",
    message: "SheShield AI is monitoring your safety.",
    shouldEscalate: false,
    evaluatedAt: DateTime.now(),
  );

  String? _activeIncidentId;
  bool _isAlertDispatchedForIncident = false;

  SmartSosResult get result => _result;

  SmartSosLevel get level => _result.level;

  bool get shouldEscalate => _result.shouldEscalate;

  String? get activeIncidentId => _activeIncidentId;

  bool get isAlertDispatchedForIncident => _isAlertDispatchedForIncident;

  /// Direct emergency escalation from AI Guardian, Dempster-Shafer engine,
  /// or multi-sensor correlation.
  SmartSosResult escalateToEmergency({
    required String reason,
    int riskScore = 95,
  }) {
    _activeIncidentId ??= 'inc_${DateTime.now().millisecondsSinceEpoch}';

    // Prevent duplicate escalation if alert already dispatched for current incident
    if (_isAlertDispatchedForIncident) {
      debugPrint("Smart SOS → Alert already dispatched for incident $_activeIncidentId. Suppressing duplicate escalation.");
      return _result;
    }

    _result = SmartSosResult(
      level: SmartSosLevel.emergency,
      riskScore: riskScore,
      title: "EMERGENCY",
      message: reason,
      shouldEscalate: true,
      evaluatedAt: DateTime.now(),
    );

    notifyListeners();

    debugPrint("Smart SOS → Emergency escalation triggered: $reason (Incident: $_activeIncidentId)");
    return _result;
  }

  /// Marks the current emergency alert as dispatched to prevent duplicate automatic alerts.
  void markAlertDispatched({String? incidentId}) {
    if (incidentId != null && _activeIncidentId != null && incidentId != _activeIncidentId) {
      return;
    }
    _isAlertDispatchedForIncident = true;
    notifyListeners();
    debugPrint("Smart SOS → Alert marked as dispatched for incident $_activeIncidentId.");
  }

  /// Evaluate the current AI risk and decide
  /// whether SOS escalation is required.
  SmartSosResult evaluate(AIRiskResult risk) {
    SmartSosLevel level;
    String title;
    String message;
    bool escalate = false;

    switch (risk.level) {
      case RiskLevel.safe:
        level = SmartSosLevel.monitoring;
        title = "MONITORING";
        message =
        "Your safety signals are currently normal.";
        escalate = false;
        break;

      case RiskLevel.attention:
        level = SmartSosLevel.warning;
        title = "WARNING";
        message =
        "An unusual safety signal was detected. Stay alert.";
        escalate = false;
        break;

      case RiskLevel.warning:
        level = SmartSosLevel.prepare;
        title = "PREPARE";
        message =
        "Multiple unusual signals detected. Prepare for emergency protection.";
        escalate = false;
        break;

      case RiskLevel.emergency:
        level = SmartSosLevel.emergency;
        title = "EMERGENCY";
        message =
        "High-risk signals detected. SOS escalation is required.";
        _activeIncidentId ??= 'inc_${DateTime.now().millisecondsSinceEpoch}';
        // Prevent duplicate automatic escalation if alert already dispatched
        escalate = !_isAlertDispatchedForIncident;
        break;
    }

    _result = SmartSosResult(
      level: level,
      riskScore: risk.score,
      title: title,
      message: message,
      shouldEscalate: escalate,
      evaluatedAt: DateTime.now(),
    );

    notifyListeners();

    debugPrint(
      "Smart SOS → "
          "Score: ${risk.score} | "
          "Level: ${level.name} | "
          "Escalate: $escalate",
    );

    return _result;
  }

  void reset() {
    _activeIncidentId = null;
    _isAlertDispatchedForIncident = false;

    _result = SmartSosResult(
      level: SmartSosLevel.monitoring,
      riskScore: 0,
      title: "MONITORING",
      message: "SheShield AI is monitoring your safety.",
      shouldEscalate: false,
      evaluatedAt: DateTime.now(),
    );

    notifyListeners();

    debugPrint("Smart SOS → Reset");
  }
}