package com.hariharan.sheshieldai

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.telephony.SmsManager
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.sheshieldai/sms"
    private val BACKGROUND_GUARDIAN_CHANNEL = "com.sheshieldai/background_guardian"
    private val BACKGROUND_GUARDIAN_EVENTS = "com.sheshieldai/background_guardian/events"

    private var guardianEventSink: EventChannel.EventSink? = null
    private var receiverRegistered = false
    private var launchShakeTriggered = false
    private var launchConfirmNow = false
    private var launchShakeMagnitude = 20.0f
    private var launchShakeTimestamp = 0L

    private val guardianBroadcastReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                BackgroundGuardianService.ACTION_STATE_CHANGED -> {
                    guardianEventSink?.success(
                        mapOf(
                            "event" to "state_changed",
                            "running" to intent.getBooleanExtra(
                                BackgroundGuardianService.EXTRA_RUNNING,
                                false,
                            ),
                            "stoppedByUser" to intent.getBooleanExtra(
                                BackgroundGuardianService.EXTRA_STOPPED_BY_USER,
                                false,
                            ),
                            "error" to intent.getStringExtra(BackgroundGuardianService.EXTRA_ERROR),
                        ),
                    )
                }
                BackgroundGuardianService.ACTION_SHAKE_DETECTED -> {
                    val magnitude = intent.getFloatExtra(BackgroundGuardianService.EXTRA_MAGNITUDE, 0f)
                    val timestamp = intent.getLongExtra(BackgroundGuardianService.EXTRA_TIMESTAMP, System.currentTimeMillis())
                    guardianEventSink?.success(
                        mapOf(
                            "event" to "shake_detected",
                            "magnitude" to magnitude.toDouble(),
                            "timestamp" to timestamp,
                        ),
                    )
                }
                BackgroundGuardianService.ACTION_EMERGENCY_CONFIRMED -> {
                    guardianEventSink?.success(
                        mapOf(
                            "event" to "emergency_confirmed",
                            "source" to "notification_action",
                        ),
                    )
                }
                BackgroundGuardianService.ACTION_EMERGENCY_CANCELLED -> {
                    guardianEventSink?.success(
                        mapOf(
                            "event" to "emergency_cancelled",
                            "source" to "notification_action",
                        ),
                    )
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        configureLockScreenFlags()
        checkIntentForShakeTrigger(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        checkIntentForShakeTrigger(intent)
    }

    override fun onResume() {
        super.onResume()
        BackgroundGuardianService.isAppForeground = true
    }

    override fun onPause() {
        BackgroundGuardianService.isAppForeground = false
        super.onPause()
    }

    private fun configureLockScreenFlags() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD or
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
            )
        }
    }

    private fun checkIntentForShakeTrigger(intent: Intent?) {
        if (intent == null) return

        if (intent.getBooleanExtra(EXTRA_CONFIRM_NOW, false)) {
            if (guardianEventSink != null) {
                guardianEventSink?.success(
                    mapOf(
                        "event" to "emergency_confirmed",
                        "fromIntent" to true,
                    ),
                )
            } else {
                launchConfirmNow = true
            }
        } else if (intent.getBooleanExtra(EXTRA_SHAKE_TRIGGERED, false)) {
            val magnitude = intent.getFloatExtra(BackgroundGuardianService.EXTRA_MAGNITUDE, 20.0f)
            val timestamp = intent.getLongExtra(BackgroundGuardianService.EXTRA_TIMESTAMP, System.currentTimeMillis())
            if (guardianEventSink != null) {
                guardianEventSink?.success(
                    mapOf(
                        "event" to "shake_detected",
                        "fromIntent" to true,
                        "magnitude" to magnitude.toDouble(),
                        "timestamp" to timestamp,
                    ),
                )
            } else {
                launchShakeTriggered = true
                launchShakeMagnitude = magnitude
                launchShakeTimestamp = timestamp
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 1. Direct SMS Dispatch Channel
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "sendDirectSms") {
                val phone = call.argument<String>("phone")
                val message = call.argument<String>("message")

                if (phone.isNullOrBlank() || message.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Phone number and message must not be empty", null)
                    return@setMethodCallHandler
                }

                try {
                    val smsManager: SmsManager = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        applicationContext.getSystemService(SmsManager::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        SmsManager.getDefault()
                    }

                    val parts = smsManager.divideMessage(message)
                    if (parts.size > 1) {
                        smsManager.sendMultipartTextMessage(phone, null, parts, null, null)
                    } else {
                        smsManager.sendTextMessage(phone, null, message, null, null)
                    }
                    result.success(true)
                } catch (e: Exception) {
                    result.error("SMS_FAILED", e.localizedMessage ?: "Unknown error sending SMS", null)
                }
            } else {
                result.notImplemented()
            }
        }

        // 2. Background Guardian & Native Shake Detection Method Channel
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BACKGROUND_GUARDIAN_CHANNEL,
        ).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "start" -> {
                        BackgroundGuardianService.start(applicationContext)
                        result.success(true)
                    }
                    "stop" -> {
                        BackgroundGuardianService.stop(applicationContext)
                        result.success(true)
                    }
                    "isRunning" -> {
                        result.success(BackgroundGuardianService.isRunning)
                    }
                    "updateConfig" -> {
                        val threshold = (call.argument<Double>("threshold") ?: 20.0).toFloat()
                        val cooldownMs = (call.argument<Int>("cooldownMs") ?: 3500).toLong()
                        val resumeOnBoot = call.argument<Boolean>("resumeOnBoot") ?: true
                        BackgroundGuardianService.updateConfiguration(
                            applicationContext,
                            threshold,
                            cooldownMs,
                            resumeOnBoot,
                        )
                        result.success(true)
                    }
                    "isBatteryOptimizationIgnored" -> {
                        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
                        val isIgnored = powerManager.isIgnoringBatteryOptimizations(packageName)
                        result.success(isIgnored)
                    }
                    "requestIgnoreBatteryOptimization" -> {
                        try {
                            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                data = Uri.parse("package:$packageName")
                                flags = Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            // Fallback to general battery settings
                            val fallbackIntent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
                                flags = Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            startActivity(fallbackIntent)
                            result.success(true)
                        }
                    }
                    "getLaunchShakeTrigger" -> {
                        val triggered = launchShakeTriggered
                        launchShakeTriggered = false
                        result.success(triggered)
                    }
                    "getLaunchShakeDetails" -> {
                        val payload = mapOf(
                            "triggered" to launchShakeTriggered,
                            "confirmNow" to launchConfirmNow,
                            "magnitude" to launchShakeMagnitude.toDouble(),
                            "timestamp" to (if (launchShakeTimestamp > 0L) launchShakeTimestamp else System.currentTimeMillis()),
                        )
                        launchShakeTriggered = false
                        launchConfirmNow = false
                        result.success(payload)
                    }
                    "canUseFullScreenIntent" -> {
                        val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                            val nm = getSystemService(NotificationManager::class.java)
                            nm.canUseFullScreenIntent()
                        } else {
                            true
                        }
                        result.success(allowed)
                    }
                    "dismissEmergencyNotification" -> {
                        BackgroundGuardianService.dismissEmergencyAlert(applicationContext)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error(
                    "BACKGROUND_GUARDIAN_ERROR",
                    error.localizedMessage ?: "Could not control Background Guardian",
                    null,
                )
            }
        }

        // 3. Event Channel for continuous native events
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BACKGROUND_GUARDIAN_EVENTS,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                guardianEventSink = events
                guardianEventSink?.success(
                    mapOf(
                        "event" to "state_changed",
                        "running" to BackgroundGuardianService.isRunning,
                    ),
                )
            }

            override fun onCancel(arguments: Any?) {
                guardianEventSink = null
            }
        })

        // 4. Hook native callbacks
        BackgroundGuardianService.onNativeShakeDetected = { magnitude, timestamp ->
            runOnUiThread {
                guardianEventSink?.success(
                    mapOf(
                        "event" to "shake_detected",
                        "magnitude" to magnitude.toDouble(),
                        "timestamp" to timestamp,
                    ),
                )
            }
        }

        BackgroundGuardianService.onEmergencyConfirmed = {
            runOnUiThread {
                guardianEventSink?.success(
                    mapOf(
                        "event" to "emergency_confirmed",
                        "source" to "notification_action",
                    ),
                )
            }
        }

        BackgroundGuardianService.onEmergencyCancelled = {
            runOnUiThread {
                guardianEventSink?.success(
                    mapOf(
                        "event" to "emergency_cancelled",
                        "source" to "notification_action",
                    ),
                )
            }
        }

        // 5. Register BroadcastReceiver for native service events
        if (!receiverRegistered) {
            val filter = IntentFilter().apply {
                addAction(BackgroundGuardianService.ACTION_STATE_CHANGED)
                addAction(BackgroundGuardianService.ACTION_SHAKE_DETECTED)
                addAction(BackgroundGuardianService.ACTION_EMERGENCY_CONFIRMED)
                addAction(BackgroundGuardianService.ACTION_EMERGENCY_CANCELLED)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(guardianBroadcastReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("DEPRECATION")
                registerReceiver(guardianBroadcastReceiver, filter)
            }
            receiverRegistered = true
        }
    }

    override fun onDestroy() {
        BackgroundGuardianService.isAppForeground = false
        if (receiverRegistered) {
            unregisterReceiver(guardianBroadcastReceiver)
            receiverRegistered = false
        }
        BackgroundGuardianService.onNativeShakeDetected = null
        BackgroundGuardianService.onEmergencyConfirmed = null
        BackgroundGuardianService.onEmergencyCancelled = null
        guardianEventSink = null
        super.onDestroy()
    }

    companion object {
        const val EXTRA_SHAKE_TRIGGERED = "extra_shake_triggered"
        const val EXTRA_EMERGENCY_CONFIRMATION = "extra_emergency_confirmation"
        const val EXTRA_CONFIRM_NOW = "extra_confirm_now"
    }
}
