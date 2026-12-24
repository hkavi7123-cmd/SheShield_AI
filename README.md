# SheShield AI — AI-Powered Women's Safety Application

> **Production-grade mobile safety system featuring multi-sensor Dempster–Shafer Theory (DST) evidence fusion, autonomous risk assessment, offline emergency fallback, and immediate SOS escalation.**

---

## 1. Project Overview & Problem Statement

### 1.1 Problem Statement
Conventional personal safety applications suffer from critical failure modes during real-world emergency situations:
1. **Manual Trigger Dependency**: Most apps require the victim to unlock their phone, navigate to an app, and press a button—an impossible sequence during physical assault, sudden immobilization, or coercion.
2. **High False-Alarm Rates**: Simple threshold triggers (e.g., single accelerometer shakes) cause high false-positive rates, leading users to disable the app.
3. **Connectivity Vulnerability**: Cloud-only emergency triggers fail completely in underground transit, basements, or areas with poor cellular data coverage.
4. **Premature Delivery Confirmation**: Traditional apps often report alerts as "sent" when only an external SMS composer was opened, leaving victims with a false sense of security.

### 1.2 Solution: SheShield AI
SheShield AI is a Flutter-based women's safety platform built with a multi-layered defense architecture:
- **Dempster–Shafer Mathematical Evidence Fusion**: Combines independent acoustic, motion, geospatial, and route signals to compute mathematical belief ($Bel$), plausibility ($Pl$), and epistemic uncertainty ($m(\Theta)$) before determining risk levels.
- **Immediate Manual SOS**: Manual emergency triggers remain unconditional, instantaneous, and completely independent of AI processing.
- **Incident Deduplication & Verified Handoff**: Prevents alert flooding by locking active incidents and strictly distinguishes between direct telephony acceptance and manual composer launch.
- **Local Evidence Preservation**: Foreground audio/video recording saved to an isolated local application sandbox with embedded playback.
- **Offline Emergency Mode**: Automatically falls back to cellular telephony SMS when network connectivity is lost.

---

## 2. Objectives & Scope

### 2.1 Core Objectives
- Provide continuous, battery-aware situational monitoring without compromising critical safety thresholds.
- Implement mathematically sound sensor fusion using Dempster–Shafer Evidence Theory over the frame of discernment $\Theta = \{\text{EMERGENCY}, \text{NOT\_EMERGENCY}\}$.
- Deliver immediate, reliable emergency escalation via verified telephony SMS and direct 112 emergency calling.
- Maintain a local, offline-first incident timeline synchronized with Cloud Firestore upon network reconnection.
- Respect Android privacy and security standards with visible recording indicators and explicit user consent.

### 2.2 Scope
- **Target OS**: Android (API level 21 through 36; Android 5.0 to Android 15+).
- **Primary Form Factor**: Mobile smartphone.
- **Hardware Integration**: Accelerometer, GPS/GNSS, Microphone, Camera, Flashlight Torch, Battery Subsystem, Cellular Telephony Stack.

---

## 3. Technology Stack

| Component | Technology | Version | Purpose |
|---|---|---|---|
| **Core Framework** | Flutter | 3.44.8 | Cross-platform UI and runtime |
| **Language** | Dart | ^3.12.2 | Reactive application logic |
| **Design System** | Material 3 | - | Light & Dark theme design palette |
| **Native Android** | Kotlin / Java | JVM 17 / Java 17 | Background foreground service (`BackgroundGuardianService.kt`) |
| **Android SDK** | compileSdk / targetSdk | 36 / 36 (minSdk 21) | Android 15+ compliance |
| **Authentication** | `firebase_auth` | ^5.7.0 | User identity and password recovery |
| **Cloud Database** | `cloud_firestore` | ^5.6.12 | Timeline sync & live location sharing |
| **Core Firebase** | `firebase_core` | ^3.15.2 | Platform initialization |
| **Sensors** | `sensors_plus` | ^6.1.2 | Accelerometer telemetry |
| **Voice Detection** | `speech_to_text` | ^7.4.0 | Acoustic distress keyword analysis |
| **Geospatial** | `geolocator` | ^13.0.4 | High-accuracy GPS positioning |
| **Reverse Geocoding** | `geocoding` | ^3.0.0 | Latitude/Longitude to street address |
| **Mapping** | `google_maps_flutter` | ^2.18.0 | Interactive spatial safe points and routes |
| **Audio Recording** | `record` | ^7.1.2 | Local hardware microphone capture |
| **Video Playback** | `video_player` | ^2.14.1 | Local emergency video replay |
| **Audio Playback** | `audioplayers` | ^6.8.1 | Local emergency audio note replay |
| **Local Storage** | `shared_preferences` | ^2.5.5 | Settings, registry, and offline queues |
| **Filesystem** | `path_provider`, `path` | ^2.1.6, ^1.9.1 | Application sandbox file management |
| **Telephony & URL** | `url_launcher` | ^6.3.2 | SMS and phone call handoff (112) |
| **Hardware Permissions** | `permission_handler` | ^11.4.0 | Runtime permission lifecycle |
| **Connectivity & Power**| `connectivity_plus`, `battery_plus` | ^6.1.5, ^6.2.3 | Network state & battery optimization |

---

## 4. System Architecture

```
+---------------------------------------------------------------------------------+
|                               PRESENTATION LAYER                                |
|  - Home Dashboard (Hero 2x2: Shake, AI Guardian, Background, Safe Zone)         |
|  - AI Guardian Dashboard (DST Bel/Pl/m(Theta)/K Gauges & Telemetry Feed)        |
|  - SOS Emergency Screen (Manual trigger, Countdown, Delivery Verification)      |
|  - Emergency Escape Mode (Alarm Siren, Flashlight Strobe, Fake Call, 112)       |
|  - Recording History & Embedded Media Players (Video & Audio)                   |
|  - Safe Zone Management, Live Location Sharing, Safety Timeline, Settings       |
+---------------------------------------------------------------------------------+
                                       |
                                       v
+---------------------------------------------------------------------------------+
|                             DECISION ENGINE LAYER                               |
|  +-----------------------------+         +-----------------------------------+  |
|  |    SafetyDecisionEngine     |         |       DempsterShaferService       |  |
|  | - 60s Evidence Cache Window | ------> | - Focal Elements {E}, {~E}, Theta |  |
|  | - Evidence Validity Filter  |         | - Conflict K & Safe Normalization |  |
|  +-----------------------------+         +-----------------------------------+  |
|                 |                                          |                    |
|                 v                                          v                    |
|  +-----------------------------+         +-----------------------------------+  |
|  |       AIRiskEngine          |         |          SmartSosService          |  |
|  | - Multi-Signal Heuristics   | ------> | - Incident ID Generation          |  |
|  | - Score: 0 to 100           |         | - Alert Deduplication Locks       |  |
|  +-----------------------------+         +-----------------------------------+  |
+---------------------------------------------------------------------------------+
                                       |
                                       v
+---------------------------------------------------------------------------------+
|                          SERVICE & COORDINATION LAYER                           |
|  - AIGuardianService: Central sensor telemetry coordinator                      |
|  - LocationStreamCoordinator: Single-subscriber GPS stream multiplexer          |
|  - BackgroundGuardianService: Platform MethodChannel/EventChannel coordinator   |
|  - BatteryService: Dynamic resource throttling (preserves critical rules)       |
|  - LiveLocationSharingService: Firestore session lifecycle                      |
|  - SafeZoneMonitor & SafeZoneService: Proximity & geofence monitor              |
|  - RecordingStorageService: Private sandbox file & registry manager             |
|  - SafetyHistoryService: Offline queue with Firestore auto-synchronization      |
+---------------------------------------------------------------------------------+
                                       |
                                       v
+---------------------------------------------------------------------------------+
|                           DATA & NATIVE ANDROID LAYER                           |
|  - Android Foreground Service: BackgroundGuardianService.kt                     |
|  - Native Telephony & URL Intents: android.intent.action.VIEW (sms, tel, geo)   |
|  - Android Documents Sandbox: appDocDir/sheshield_recordings/{videos,audio}     |
|  - Cloud Firestore: users/{uid}/safety_events, live_sessions/{sessionId}        |
|  - Local Storage: SharedPreferences (sheshield_recordings_registry, contacts)   |
+---------------------------------------------------------------------------------+
```

---

## 5. Application Workflow

### 5.1 Application Entry & Authentication
```mermaid
flowchart TD
    Start([App Launch]) --> Splash[SplashScreen]
    Splash --> AuthCheck{Firebase User Logged In?}
    AuthCheck -- Yes --> Home[HomeScreen Dashboard]
    AuthCheck -- No --> Login[LoginScreen]
    Login --> Signup[SignupScreen / Account Creation]
    Login --> Reset[Forgot Password Recovery]
    Login -- Success --> Home
    Signup -- Success --> Home
```

### 5.2 Sensor Fusion to Emergency Escalation Flow
```mermaid
flowchart TD
    Sensors[Incoming Sensor Telemetry: Voice, Accelerometer, GPS, Safe Zone] --> Engine[AIGuardianService]
    Engine --> DST[SafetyDecisionEngine: Dempster-Shafer Combination]
    DST --> Eval{Assessment == EMERGENCY?}
    Eval -- Yes --> SmartSOS[SmartSosService.escalateToEmergency]
    SmartSOS --> Guard{Alert Dispatched for Incident?}
    Guard -- No --> TriggerSOS[SosScreen / Automatic Emergency Dispatch]
    TriggerSOS --> SMS[Send Emergency SMS to Configured Contacts]
    SMS --> Verify{Telephony Stack Accepted?}
    Verify -- Yes --> Dispatched[isSent = true: Telephony Accepted]
    Verify -- No --> Composer[isSent = false: SMS Composer Opened]
    Dispatched --> Escape[EmergencyEscapeScreen]
    Composer --> Escape
    Eval -- No --> Monitoring[GuardianState.safe / attention / potentialEmergency]
```

---

## 6. AI Guardian & Dempster–Shafer Evidence Theory

### 6.1 Mathematical Formulation
SheShield AI utilizes Dempster–Shafer Theory (DST) over the binary frame of discernment:
$$\Theta = \{\text{EMERGENCY}, \text{NOT\_EMERGENCY}\}$$

Focal elements in $2^\Theta$:
1. $\{E\}$: Evidence directly supporting acute emergency.
2. $\{\sim E\}$: Evidence directly supporting normal/safe conditions.
3. $\Theta = \{E, \sim E\}$: Epistemic ignorance or sensor uncertainty $m(\Theta)$.

Every evidence source satisfies:
$$m(E) + m(\sim E) + m(\Theta) = 1.0, \quad m(E), m(\sim E), m(\Theta) \in [0, 1]$$

### 6.2 Conflict Coefficient $K$ and Combination Rule
When combining two independent evidence sources $e_1$ and $e_2$:
$$K = m_1(E) \cdot m_2(\sim E) + m_1(\sim E) \cdot m_2(E)$$

- **Total Conflict Handling ($K \ge 1.0 - \epsilon$)**: If sensor inputs are completely contradictory (e.g., $m_1(E)=1.0$ and $m_2(\sim E)=1.0$), normalization $\frac{1}{1 - K}$ is bypassed to prevent division by zero. The assessment is safely classified as `DstAssessmentLevel.inconclusive` with $m(\Theta) = 1.0$.
- **Dempster's Rule of Combination**:
  $$m_{12}(E) = \frac{m_1(E)m_2(E) + m_1(E)m_2(\Theta) + m_1(\Theta)m_2(E)}{1 - K}$$
  $$m_{12}(\sim E) = \frac{m_1(\sim E)m_2(\sim E) + m_1(\sim E)m_2(\Theta) + m_1(\Theta)m_2(\sim E)}{1 - K}$$
  $$m_{12}(\Theta) = \frac{m_1(\Theta)m_2(\Theta)}{1 - K}$$

### 6.3 Belief and Plausibility
- **Belief ($Bel$)**: Lower bound on probability:
  $$Bel(E) = m(E), \quad Bel(\sim E) = m(\sim E)$$
- **Plausibility ($Pl$)**: Upper bound on probability:
  $$Pl(E) = m(E) + m(\Theta) = 1 - m(\sim E)$$
  $$Pl(\sim E) = m(\sim E) + m(\Theta) = 1 - m(E)$$

### 6.4 Classification Decision Rules
Derived in `DempsterShaferService._determineAssessmentLevel()`:
- **EMERGENCY**: $Bel(E) \ge 0.65 \land Pl(E) \ge 0.80 \land K \le 0.40$
- **WARNING**: $Bel(E) \ge 0.45 \land Pl(E) \ge 0.65$
- **ATTENTION**: $Bel(E) \ge 0.25$
- **SAFE**: $Bel(\sim E) \ge 0.60$
- **INCONCLUSIVE**: $K > 0.60 \lor m(\Theta) > 0.60$

### 6.5 Evidence Aging Window
In [`SafetyDecisionEngine`](file:///C:/Users/ASUS/Documents/sheshieldai/lib/services/safety_decision_engine.dart), evidence older than **60 seconds** is automatically rejected and purged to prevent transient spikes from indefinitely sustaining high emergency belief.

---

## 7. Voice and Motion Detection

### 7.1 Acoustic Voice Distress Detection ([`lib/voice_detection_screen.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/lib/voice_detection_screen.dart))
- Uses `speech_to_text` hardware speech recognition.
- Actively listens for emergency distress keywords:
  - `"help"`, `"sos"`, `"save me"`, `"danger"`, `"emergency"`, `"please help"`, `"police"`, `"attack"`.
- Upon keyword match, generates structured DST evidence:
  $$m(E) = 0.75, \quad m(\sim E) = 0.05, \quad m(\Theta) = 0.20$$
- Includes a 12-second persistence window to correlate with movement anomalies.

### 7.2 Accelerometer Motion Detection ([`lib/movement_detection_screen.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/lib/movement_detection_screen.dart), [`lib/shake_detector_service.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/lib/shake_detector_service.dart))
- Reads real-time linear acceleration:
  $$M = \sqrt{x^2 + y^2 + z^2}$$
- **Motion States**:
  - `normal`: $M < 3.0 \text{ m/s}^2$
  - `light`: $3.0 \le M < 14.0 \text{ m/s}^2$
  - `high`: $14.0 \le M < 18.5 \text{ m/s}^2$
  - `abnormal`: $M \ge 18.5 \text{ m/s}^2$
- **Shake Shield**: Background spike detector requiring 2 consecutive spikes exceeding threshold ($20.0 \text{ m/s}^2$) within a 3500ms cooldown window to eliminate false positives from phone handling.

---

## 8. Emergency SOS, Deduplication & Location Sharing

### 8.1 Immediate Manual SOS vs. Smart SOS
- **Manual SOS**: Available immediately from the Home Dashboard or SOS Screen. Does **not** query or wait for AI analysis. Triggers an immediate 5-second countdown with instant bypass to emergency dispatch.
- **Smart SOS**: Activated automatically when DST evidence fusion confirms `DstAssessmentLevel.emergency`.

### 8.2 Incident Deduplication Guard
- In [`SmartSosService`](file:///C:/Users/ASUS/Documents/sheshieldai/lib/smart_sos_service.dart), every emergency escalation generates a unique timestamped incident ID (`inc_<timestamp>`).
- Once an alert is dispatched, `isAlertDispatchedForIncident` is locked to `true`.
- Ongoing sensor evaluations will **not** trigger redundant SMS blasts for the same emergency.
- Explicit cancellation via `cancelManualSos()` or `SmartSosService.instance.reset()` clears the lock for subsequent incidents.

### 8.3 Delivery Verification Protocol ([`lib/sos_screen.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/lib/sos_screen.dart))
- Emergency alerts use `NearbyHelpService.sendEmergencySmsDetailed()`:
  - `SmsHandoffResult.requestAccepted`: Direct telephony handoff accepted by the OS. Reported as: *"Alert request accepted by telephony stack for N contact(s). Carrier delivery pending."* (`isSent = true`).
  - `SmsHandoffResult.composerOpened`: External SMS app launched. Reported as: *"SMS composer opened for N contact(s). Must be sent manually; delivery is not confirmed."* (`isSent = false`).
  - `SmsHandoffResult.permissionDenied` / `unavailable`: Handled gracefully with explicit user error messaging.

### 8.4 Live Location Sharing ([`lib/live_location_sharing_service.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/lib/live_location_sharing_service.dart))
- Publishes real-time GPS coordinates, speed, and reverse-geocoded address to Cloud Firestore (`live_sessions/{sessionId}`).
- Built-in `cleanupStaleSessions()` cleans abandoned sessions older than 2 hours.

---

## 9. Background Monitoring & Android Architecture

### 9.1 Native Android Foreground Service ([`BackgroundGuardianService.kt`](file:///C:/Users/ASUS/Documents/sheshieldai/android/app/src/main/kotlin/com/hariharan/sheshieldai/BackgroundGuardianService.kt))
- Compliant with Android 14+ (API 34+) requirements:
  - Declares `android.permission.FOREGROUND_SERVICE_LOCATION`.
  - Service launches with `ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION`.
  - Registered with `android:exported="false"` to prevent unauthorized external intent spoofing.
- Provides a persistent system notification (`SheShield AI Guardian Active`) with an ongoing status flag and an explicit `"Stop"` button powered by `PendingIntent.FLAG_IMMUTABLE`.

### 9.2 Android OS Background Camera Restrictions
- **OS Enforcement**: Starting from Android 9 (API 28) and strictly enforced in Android 14+, the Android security subsystem disables camera hardware access when an application transitions to the background.
- **SheShield AI Privacy Standard**: In strict accordance with Google Play Developer Policies and Android OS constraints, video recording is **never** attempted invisibly in the background. Video capture is hosted exclusively within [`EmergencyShieldScreen`](file:///C:/Users/ASUS/Documents/sheshieldai/lib/emergency_shield_screen.dart) with a visible real-time camera preview, user-controlled toggle, and prominent recording indicators.

### 9.3 Battery-Aware Safety Mode ([`lib/battery_service.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/lib/battery_service.dart))
- Monitors battery percentage and charging state via `battery_plus`.
- Throttles non-critical UI refresh timers when battery is low.
- **Safety Guarantee**: Battery optimization strictly **never** alters or disables AI Risk Engine weights, DST thresholds, Smart SOS rules, emergency SMS handoff, or live location sharing.

---

## 10. Audio/Video Recording, Storage & Playback

### 10.1 Private Local Sandbox ([`lib/services/recording_storage_service.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/lib/services/recording_storage_service.dart))
- Storage path: `appDocDir/sheshield_recordings/videos/` and `appDocDir/sheshield_recordings/audio/`.
- Isolated from Android public external storage; accessible strictly by SheShield AI.
- Filename schema:
  - Video: `rec_video_YYYYMMDD_HHmmss.mp4`
  - Audio: `rec_audio_YYYYMMDD_HHmmss.m4a`

### 10.2 Metadata Registry
- Persisted in `SharedPreferences` under key `sheshield_recordings_registry`.
- Maintains recording type, duration, trigger reason, timestamp, file size, and absolute path.
- Automatically validates file existence on launch and prunes orphaned metadata.

### 10.3 Embedded Playback & Management
- **Video Replay ([`lib/screens/video_player_screen.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/lib/screens/video_player_screen.dart))**: Uses `video_player` with play/pause, time scrubbing, full-screen orientation handling, and graceful missing-file error recovery.
- **Audio Replay ([`lib/widgets/audio_player_sheet.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/lib/widgets/audio_player_sheet.dart))**: Modal bottom sheet with `audioplayers`, visual playback progress, seekbar, and audio duration tracking.
- **User Confirmation**: File deletion requires explicit confirmation in an alert dialog before removing both media bytes and registry entries.

---

## 11. Firebase Integration & Security

### 11.1 Firebase Configuration
- Configured via [`lib/firebase_options.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/lib/firebase_options.dart) and `android/app/google-services.json`.
- Package Name: `com.hariharan.sheshieldai`.

### 11.2 Cloud Firestore Data Schema
1. **Safety Timeline Events**:
   - Path: `users/{userId}/safety_events/{eventId}`
   - Fields: `userId`, `eventType`, `title`, `description`, `riskScore`, `riskLevel`, `detectedSignals`, `timestamp`, `serverTimestamp`.
2. **Live Sharing Sessions**:
   - Path: `live_sessions/{sessionId}`
   - Fields: `userId`, `userName`, `userPhone`, `latitude`, `longitude`, `address`, `speedKmh`, `status`, `startedAt`, `lastUpdatedAt`, `emergencyContacts`.
3. **Guardian Heartbeat Sessions**:
   - Path: `guardian_sessions/{userId}`
   - Fields: `state`, `riskScore`, `riskLevel`, `lastHeartbeat`, `currentAddress`.

### 11.3 Security & Offline Resilience
- **Offline Event Queue**: When network is unavailable, timeline events are stored locally in `SharedPreferences` (`safety_timeline_pending_<uid>`). Upon network recovery, [`SafetyHistoryService`](file:///C:/Users/ASUS/Documents/sheshieldai/lib/safety_history_service.dart) flushes pending events in batches.
- **Credential Hygiene**: Zero API keys, passwords, or bearer tokens are hardcoded into the Dart codebase.
- **Safe Auth Accessor**: Implements `_currentUserIdSafely` to prevent unhandled exceptions during offline initialization or headless automated testing.

---

## 12. Testing Performed & Actual Results

### 12.1 Static Code Analysis
```bash
flutter analyze
```
- **Result**: `No issues found! (ran in 5.0s)`
- **Issues Found**: 0 errors, 0 warnings, 0 lints across all project files.

### 12.2 Automated Test Suite
```bash
flutter test
```
- **Result**: **All 39 tests passed!**

| Test Suite File | Tests | Coverage Areas |
|---|---|---|
| [`test/smart_emergency_response_test.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/test/smart_emergency_response_test.dart) | 4 | DST emergency escalation, incident deduplication locks, manual SOS triggers/cancellations, SafetyHistoryService event recording |
| [`test/dempster_shafer_test.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/test/dempster_shafer_test.dart) | 4 | DST mathematical fusion, total conflict $K \ge 1.0$ division-by-zero protection, sequential combination rule, stale evidence rejection |
| [`test/recording_storage_test.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/test/recording_storage_test.dart) | 3 | Sandbox directory creation, unique file naming, JSON registry persistence, deletion workflows |
| [`test/ai_guardian_screen_test.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/test/ai_guardian_screen_test.dart) | 18 | Light/Dark theme rendering, DST gauges, circular status indicator, telemetry updates |
| [`test/recording_history_screen_test.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/test/recording_history_screen_test.dart) | 5 | Empty state UI, card rendering, delete dialog confirmation, error fallback on missing files |
| [`test/home_screen_test.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/test/home_screen_test.dart) | 2 | Hero 2x2 cards, quick actions grid, emergency SOS button layout |
| [`test/screens_ui_test.dart`](file:///C:/Users/ASUS/Documents/sheshieldai/test/screens_ui_test.dart) | 3 | Onboarding slides, login validation, signup profile fields |

### 12.3 Android Build Verification
```bash
flutter build apk --debug
```
- **Result**: `√ Built build\app\outputs\flutter-apk\app-debug.apk` (Exit code: 0).

---

## 13. Known Limitations & Future Enhancements

### 13.1 Known Architectural Limitations
1. **Google Maps API Key**: `AndroidManifest.xml` contains placeholder `"YOUR_GOOGLE_MAPS_API_KEY_HERE"`. While the app does not crash due to fallback list views and coordinate badges, Google Map tiles will not render on Android without a provisioned Google Cloud Maps API key.
2. **Background Camera Capture**: Restricted by Android 9+ / 14+ OS security design. Video recording requires the user to be on the `EmergencyShieldScreen`.
3. **SMS Carrier Latency**: Direct SMS delivery depends on cellular carrier networks and device SIM balance; direct telephony handoff status confirms acceptance by the device radio stack, not guaranteed recipient delivery.

### 13.2 Future Enhancements
- **WearOS Companion**: Real-time heart rate spike monitoring and wrist-mounted panic trigger.
- **BLE Panic Hardware**: Bluetooth Low Energy physical panic button integration (keychain / smart jewelry).
- **Offline Mesh Relaying**: Device-to-device local alerting via Wi-Fi Direct or Bluetooth mesh when all cellular and internet connections are absent.

---

## 14. Installation & Build Instructions

### 14.1 Prerequisites
- **Flutter SDK**: `3.44.8` or compatible 3.x channel
- **Dart SDK**: `^3.12.2`
- **JDK**: Java Development Kit 17
- **Android SDK**: Build tools 36.0.0, Platform API 36
- **Physical Device / Emulator**: Android 5.0+ (API 21+) with Google Play Services

### 14.2 Step-by-Step Setup

1. **Clone & Enter Project**:
   ```bash
   cd C:\Users\ASUS\Documents\sheshieldai
   ```

2. **Install Dependencies**:
   ```bash
   flutter pub get
   ```

3. **Verify Static Code Health**:
   ```bash
   flutter analyze
   ```

4. **Execute Automated Test Suite**:
   ```bash
   flutter test
   ```

5. **Configure Google Maps API Key** *(Optional for map tile rendering)*:
   In `android/app/src/main/AndroidManifest.xml`, replace:
   ```xml
   <meta-data
       android:name="com.google.android.geo.API_KEY"
       android:value="YOUR_ACTUAL_GOOGLE_MAPS_API_KEY"/>
   ```

6. **Build Debug APK**:
   ```bash
   flutter build apk --debug
   ```
   *Output binary location: `build/app/outputs/flutter-apk/app-debug.apk`*

7. **Run on Connected Device**:
   ```bash
   flutter run
   ```

---

*Documentation compiled and verified against SheShield AI codebase.*
