package com.hariharan.sheshieldai

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
import androidx.core.content.ContextCompat
import kotlin.math.abs
import kotlin.math.sqrt

class BackgroundGuardianService : Service(), SensorEventListener {
    private var stoppedByUser = false
    private var sensorManager: SensorManager? = null
    private var accelerometer: Sensor? = null
    private var isSensorsRegistered = false
    private var wakeLock: PowerManager.WakeLock? = null

    // Shake detection algorithm variables (zero-allocation ring buffer)
    private var lastShakeTimestamp = 0L
    private var lastCountedSpikeTimestamp = 0L
    private var sawValleySinceLastSpike = true
    private val spikeBuffer = LongArray(MAX_SPIKE_BUFFER)
    private var spikeHead = 0
    private var spikeCount = 0

    @Volatile
    private var shakeThreshold = DEFAULT_THRESHOLD_MPS2

    @Volatile
    private var shakeCooldownMs = DEFAULT_COOLDOWN_MS

    private val minSpikes = 3
    private val spikeWindowMs = 1500L

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        activeInstance = this
        loadPreferences()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stoppedByUser = true
                isEmergencyAlertActive = false
                stopSensors()
                releaseWakeLock()
                stopSosVibration()
                dismissEmergencyAlert(this)
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf(startId)
                return START_NOT_STICKY
            }
            ACTION_CONFIRM_SOS -> {
                handleConfirmSosAction()
                return START_STICKY
            }
            ACTION_CANCEL_SOS -> {
                handleCancelSosAction()
                return START_STICKY
            }
            ACTION_UPDATE_CONFIG -> {
                loadPreferences()
                return START_STICKY
            }
        }

        // Prevent duplicate sensor/wakelock initialization if already running
        if (isRunning && isSensorsRegistered) {
            loadPreferences()
            return START_STICKY
        }

        return try {
            loadPreferences()
            createNotificationChannels()
            val notification = buildOngoingNotification()
            startForegroundWithCompatibleType(notification)

            acquireWakeLock()
            startSensors()

            stoppedByUser = false
            isRunning = true
            saveProtectionState(true)
            publishState(running = true)
            START_STICKY
        } catch (error: Exception) {
            Log.e(TAG, "Error starting BackgroundGuardianService: ${error.message}", error)
            isRunning = false
            saveProtectionState(false)
            publishState(running = false, error = error.message)
            stopSelf(startId)
            START_NOT_STICKY
        }
    }

    private fun startForegroundWithCompatibleType(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val hasLocationPerm = hasAnyLocationPermission()
            if (hasLocationPerm) {
                try {
                    startForeground(
                        NOTIFICATION_ID,
                        notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE or
                            ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION,
                    )
                    return
                } catch (secError: SecurityException) {
                    // Android 14/15 blocks location FGS from background without ACCESS_BACKGROUND_LOCATION.
                    // Fall back cleanly to specialUse so accelerometer shake protection stays active.
                    Log.w(TAG, "Location FGS type restricted in current state; falling back to specialUse: ${secError.message}")
                }
            }
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
            )
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            if (hasAnyLocationPermission()) {
                try {
                    startForeground(
                        NOTIFICATION_ID,
                        notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION,
                    )
                    return
                } catch (secError: SecurityException) {
                    Log.w(TAG, "Location FGS type restricted; starting standard foreground service: ${secError.message}")
                }
            }
            startForeground(NOTIFICATION_ID, notification)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun hasAnyLocationPermission(): Boolean {
        val fine = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED
        val coarse = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED
        return fine || coarse
    }

    override fun onDestroy() {
        if (activeInstance === this) {
            activeInstance = null
        }
        isEmergencyAlertActive = false
        stopSensors()
        releaseWakeLock()
        stopSosVibration()
        isRunning = false
        saveProtectionState(false)
        publishState(running = false, stoppedByUser = stoppedByUser)
        super.onDestroy()
    }

    private fun loadPreferences() {
        val prefs = getSharedPreferences(BootReceiver.PREFS_NAME, Context.MODE_PRIVATE)
        shakeThreshold = prefs.getFloat(BootReceiver.KEY_SHAKE_THRESHOLD, DEFAULT_THRESHOLD_MPS2)
            .coerceIn(10.0f, 40.0f)
        shakeCooldownMs = prefs.getLong(BootReceiver.KEY_SHAKE_COOLDOWN_MS, DEFAULT_COOLDOWN_MS)
            .coerceAtLeast(3500L)
    }

    private fun saveProtectionState(enabled: Boolean) {
        val prefs = getSharedPreferences(BootReceiver.PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putBoolean(BootReceiver.KEY_PROTECTION_ENABLED, enabled).apply()
    }

    private fun acquireWakeLock() {
        if (wakeLock == null) {
            val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = powerManager.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "SheShieldAI:BackgroundGuardianWakeLock",
            ).apply {
                setReferenceCounted(false)
            }
        }
        if (wakeLock?.isHeld == false) {
            wakeLock?.acquire()
            Log.d(TAG, "Partial wake lock acquired for continuous accelerometer sensing.")
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
                Log.d(TAG, "Wake lock released.")
            }
        } catch (e: Exception) {
            Log.w(TAG, "Error releasing wake lock: ${e.message}")
        }
    }

    private fun startSensors() {
        if (isSensorsRegistered) return
        sensorManager = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        if (sensorManager == null) {
            Log.w(TAG, "SensorManager unavailable.")
            return
        }

        accelerometer = sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        if (accelerometer != null) {
            // 40,000 us (~25Hz) balances reliable shake detection with low battery drain
            val registered = sensorManager?.registerListener(
                this,
                accelerometer,
                40_000,
            ) ?: false
            isSensorsRegistered = registered
            Log.i(TAG, "Native accelerometer listener registered=$registered threshold=$shakeThreshold m/s^2")
        } else {
            Log.w(TAG, "Accelerometer hardware sensor unavailable on this device.")
        }
    }

    private fun stopSensors() {
        if (isSensorsRegistered) {
            sensorManager?.unregisterListener(this)
            isSensorsRegistered = false
        }
        sensorManager = null
        accelerometer = null
        clearSpikeBuffer()
    }

    private fun clearSpikeBuffer() {
        spikeHead = 0
        spikeCount = 0
        lastCountedSpikeTimestamp = 0L
        sawValleySinceLastSpike = true
    }

    private fun recordSpikeAndCount(now: Long): Int {
        spikeBuffer[spikeHead] = now
        spikeHead = (spikeHead + 1) % MAX_SPIKE_BUFFER
        if (spikeCount < MAX_SPIKE_BUFFER) {
            spikeCount++
        }

        val cutoff = now - spikeWindowMs
        var validCount = 0
        for (i in 0 until spikeCount) {
            val idx = (spikeHead - 1 - i + MAX_SPIKE_BUFFER) % MAX_SPIKE_BUFFER
            if (spikeBuffer[idx] >= cutoff) {
                validCount++
            }
        }
        return validCount
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (event == null || event.sensor.type != Sensor.TYPE_ACCELEROMETER) return

        val x = event.values[0]
        val y = event.values[1]
        val z = event.values[2]

        val totalAcceleration = sqrt((x * x + y * y + z * z).toDouble()).toFloat()
        // Net magnitude subtracting 1G earth gravity (9.80665 m/s^2)
        val netMagnitude = abs(totalAcceleration - 9.80665f)

        val now = System.currentTimeMillis()
        if (now - lastShakeTimestamp < shakeCooldownMs) {
            return
        }

        val currentThreshold = shakeThreshold
        // Track acceleration valleys between oscillating shake peaks to filter single impacts
        if (netMagnitude < currentThreshold * 0.65f) {
            sawValleySinceLastSpike = true
            return
        }

        if (netMagnitude >= currentThreshold) {
            val elapsedSinceLastSpike = now - lastCountedSpikeTimestamp
            if (elapsedSinceLastSpike >= MIN_SPIKE_INTERVAL_MS &&
                (sawValleySinceLastSpike || elapsedSinceLastSpike >= 240L)
            ) {
                lastCountedSpikeTimestamp = now
                sawValleySinceLastSpike = false
                val recentSpikes = recordSpikeAndCount(now)

                // Require multi-spike shake pattern (no single-sample drop false positives)
                if (recentSpikes >= minSpikes) {
                    lastShakeTimestamp = now
                    clearSpikeBuffer()
                    handleShakeDetected(netMagnitude, now)
                }
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
        // No-op for safety accelerometer
    }

    private fun handleShakeDetected(magnitude: Float, timestamp: Long) {
        if (isEmergencyAlertActive) {
            Log.d(TAG, "Emergency alert already active; suppressing duplicate shake trigger.")
            return
        }
        Log.w(TAG, "Emergency shake detected! Net Magnitude: $magnitude m/s^2")

        // 1. Immediate SOS Haptic Feedback (SOS in Morse: ... --- ...)
        triggerSosVibration()

        // 2. If app is backgrounded or screen-locked, raise high-priority notification + full-screen intent
        if (!isAppForeground) {
            isEmergencyAlertActive = true
            showEmergencyAlertNotification(magnitude, timestamp)
        }

        // 3. Broadcast to receivers
        val shakeIntent = Intent(ACTION_SHAKE_DETECTED).apply {
            setPackage(packageName)
            putExtra(EXTRA_MAGNITUDE, magnitude)
            putExtra(EXTRA_TIMESTAMP, timestamp)
        }
        sendBroadcast(shakeIntent)

        // 4. Notify live MainActivity / Flutter engine listener
        onNativeShakeDetected?.invoke(magnitude, timestamp)
    }

    private fun handleConfirmSosAction() {
        Log.i(TAG, "User confirmed SOS from notification action.")
        isEmergencyAlertActive = false
        dismissEmergencyAlert(this)
        stopSosVibration()

        // Broadcast confirmation
        sendBroadcast(Intent(ACTION_EMERGENCY_CONFIRMED).apply { setPackage(packageName) })
        onEmergencyConfirmed?.invoke()

        // Launch MainActivity to complete dispatch
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_NEW_TASK
            putExtra(MainActivity.EXTRA_CONFIRM_NOW, true)
        }
        startActivity(launchIntent)
    }

    private fun handleCancelSosAction() {
        Log.i(TAG, "User cancelled emergency from notification action.")
        isEmergencyAlertActive = false
        dismissEmergencyAlert(this)
        stopSosVibration()

        // Broadcast cancellation
        sendBroadcast(Intent(ACTION_EMERGENCY_CANCELLED).apply { setPackage(packageName) })
        onEmergencyCancelled?.invoke()
    }

    private fun triggerSosVibration() {
        try {
            val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vibratorManager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                vibratorManager.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                // ... --- ... (SOS)
                val timings = longArrayOf(0, 150, 100, 150, 100, 150, 200, 400, 100, 400, 100, 400, 200, 150, 100, 150, 100, 150)
                val amplitudes = intArrayOf(0, 255, 0, 255, 0, 255, 0, 255, 0, 255, 0, 255, 0, 255, 0, 255, 0, 255)
                vibrator.vibrate(VibrationEffect.createWaveform(timings, amplitudes, -1))
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(longArrayOf(0, 150, 100, 150, 100, 150, 200, 400, 100, 400, 100, 400, 200, 150, 100, 150, 100, 150), -1)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error triggering SOS vibration: ${e.message}")
        }
    }

    private fun stopSosVibration() {
        try {
            val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vibratorManager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                vibratorManager.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            }
            vibrator.cancel()
        } catch (e: Exception) {
            Log.w(TAG, "Error stopping SOS vibration: ${e.message}")
        }
    }

    private fun showEmergencyAlertNotification(magnitude: Float, timestamp: Long) {
        val openAppIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_NEW_TASK
            putExtra(MainActivity.EXTRA_SHAKE_TRIGGERED, true)
            putExtra(MainActivity.EXTRA_EMERGENCY_CONFIRMATION, true)
            putExtra(EXTRA_MAGNITUDE, magnitude)
            putExtra(EXTRA_TIMESTAMP, timestamp)
        }
        val openAppPendingIntent = PendingIntent.getActivity(
            this,
            EMERGENCY_REQUEST_CODE,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        // Action 1: Confirm SOS directly from lock-screen notification
        val confirmIntent = Intent(this, BackgroundGuardianService::class.java).apply {
            action = ACTION_CONFIRM_SOS
        }
        val confirmPendingIntent = PendingIntent.getService(
            this,
            CONFIRM_REQUEST_CODE,
            confirmIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        // Action 2: Cancel / I'm Safe directly from lock-screen notification
        val cancelIntent = Intent(this, BackgroundGuardianService::class.java).apply {
            action = ACTION_CANCEL_SOS
        }
        val cancelPendingIntent = PendingIntent.getService(
            this,
            CANCEL_REQUEST_CODE,
            cancelIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, EMERGENCY_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        val emergencyNotification = builder
            .setSmallIcon(android.R.drawable.ic_dialog_alert)
            .setContentTitle("🚨 EMERGENCY DETECTED — CONFIRM SOS")
            .setContentText("Phone shake detected (${magnitude.toInt()} m/s²). Confirm SOS or cancel if false alarm.")
            .setCategory(Notification.CATEGORY_ALARM)
            .setPriority(Notification.PRIORITY_MAX)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setOngoing(false)
            .setContentIntent(openAppPendingIntent)
            .setFullScreenIntent(openAppPendingIntent, true)
            .addAction(
                android.R.drawable.ic_dialog_alert,
                "🚨 SEND SOS NOW",
                confirmPendingIntent,
            )
            .addAction(
                android.R.drawable.ic_menu_close_clear_cancel,
                "✅ I'M SAFE (CANCEL)",
                cancelPendingIntent,
            )
            .build()

        val notificationManager = getSystemService(NotificationManager::class.java)
        notificationManager.notify(EMERGENCY_NOTIFICATION_ID, emergencyNotification)
    }

    private fun buildOngoingNotification(): Notification {
        val openAppIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openAppPendingIntent = PendingIntent.getActivity(
            this,
            OPEN_APP_REQUEST_CODE,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val stopIntent = Intent(this, BackgroundGuardianService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPendingIntent = PendingIntent.getService(
            this,
            STOP_REQUEST_CODE,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        return builder
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setContentTitle("SheShield AI Protection Active")
            .setContentText("Shake SOS monitoring is active. Tap Stop to disable.")
            .setCategory(Notification.CATEGORY_SERVICE)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(openAppPendingIntent)
            .addAction(
                android.R.drawable.ic_menu_close_clear_cancel,
                "Stop",
                stopPendingIntent,
            )
            .build()
    }

    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val notificationManager = getSystemService(NotificationManager::class.java)

        // 1. Ongoing background guardian channel (low noise)
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Background Guardian",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "Shows when SheShield AI safety monitoring is active."
            setShowBadge(false)
        }
        notificationManager.createNotificationChannel(channel)

        // 2. High-priority emergency alerts channel
        val emergencyChannel = NotificationChannel(
            EMERGENCY_CHANNEL_ID,
            "Emergency SOS Alerts",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "High-priority notifications for emergency shake and SOS triggers."
            enableVibration(true)
            setShowBadge(true)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        notificationManager.createNotificationChannel(emergencyChannel)
    }

    private fun publishState(
        running: Boolean,
        stoppedByUser: Boolean = false,
        error: String? = null,
    ) {
        sendBroadcast(
            Intent(ACTION_STATE_CHANGED)
                .setPackage(packageName)
                .putExtra(EXTRA_RUNNING, running)
                .putExtra(EXTRA_STOPPED_BY_USER, stoppedByUser)
                .putExtra(EXTRA_ERROR, error),
        )
    }

    companion object {
        private const val TAG = "SheShieldGuardian"
        const val ACTION_STATE_CHANGED = "com.hariharan.sheshieldai.BACKGROUND_GUARDIAN_STATE"
        const val ACTION_SHAKE_DETECTED = "com.hariharan.sheshieldai.SHAKE_DETECTED"
        const val ACTION_CONFIRM_SOS = "com.hariharan.sheshieldai.CONFIRM_SOS"
        const val ACTION_CANCEL_SOS = "com.hariharan.sheshieldai.CANCEL_SOS"
        const val ACTION_EMERGENCY_CONFIRMED = "com.hariharan.sheshieldai.EMERGENCY_CONFIRMED"
        const val ACTION_EMERGENCY_CANCELLED = "com.hariharan.sheshieldai.EMERGENCY_CANCELLED"

        const val EXTRA_RUNNING = "running"
        const val EXTRA_STOPPED_BY_USER = "stopped_by_user"
        const val EXTRA_ERROR = "error"
        const val EXTRA_MAGNITUDE = "magnitude"
        const val EXTRA_TIMESTAMP = "timestamp"

        private const val ACTION_STOP = "com.hariharan.sheshieldai.BACKGROUND_GUARDIAN_STOP"
        private const val ACTION_UPDATE_CONFIG = "com.hariharan.sheshieldai.BACKGROUND_GUARDIAN_UPDATE_CONFIG"
        private const val CHANNEL_ID = "background_guardian_active"
        private const val EMERGENCY_CHANNEL_ID = "emergency_sos_alerts"
        private const val NOTIFICATION_ID = 7301
        private const val EMERGENCY_NOTIFICATION_ID = 7399
        private const val OPEN_APP_REQUEST_CODE = 7302
        private const val STOP_REQUEST_CODE = 7303
        private const val EMERGENCY_REQUEST_CODE = 7304
        private const val CONFIRM_REQUEST_CODE = 7305
        private const val CANCEL_REQUEST_CODE = 7306
        private const val MAX_SPIKE_BUFFER = 8
        private const val MIN_SPIKE_INTERVAL_MS = 140L
        private const val DEFAULT_THRESHOLD_MPS2 = 20.0f
        private const val DEFAULT_COOLDOWN_MS = 3500L

        @Volatile
        private var activeInstance: BackgroundGuardianService? = null

        @Volatile
        var isRunning: Boolean = false
            private set

        @Volatile
        var isAppForeground: Boolean = false

        @Volatile
        var isEmergencyAlertActive: Boolean = false

        var onNativeShakeDetected: ((magnitude: Float, timestamp: Long) -> Unit)? = null
        var onEmergencyConfirmed: (() -> Unit)? = null
        var onEmergencyCancelled: (() -> Unit)? = null

        fun dismissEmergencyAlert(context: Context) {
            isEmergencyAlertActive = false
            try {
                val notificationManager = context.getSystemService(NotificationManager::class.java)
                notificationManager.cancel(EMERGENCY_NOTIFICATION_ID)
            } catch (e: Exception) {
                Log.w(TAG, "Error dismissing emergency alert: ${e.message}")
            }
        }

        fun updateConfiguration(
            context: Context,
            threshold: Float,
            cooldownMs: Long,
            resumeOnBoot: Boolean,
        ) {
            val prefs = context.getSharedPreferences(BootReceiver.PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit()
                .putFloat(BootReceiver.KEY_SHAKE_THRESHOLD, threshold)
                .putLong(BootReceiver.KEY_SHAKE_COOLDOWN_MS, cooldownMs)
                .putBoolean(BootReceiver.KEY_RESUME_ON_BOOT, resumeOnBoot)
                .apply()
            activeInstance?.loadPreferences()
        }

        fun start(context: Context) {
            if (isRunning) {
                activeInstance?.loadPreferences()
                return
            }
            val intent = Intent(context, BackgroundGuardianService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            if (!isRunning) {
                context.stopService(Intent(context, BackgroundGuardianService::class.java))
                return
            }
            val stopIntent = Intent(context, BackgroundGuardianService::class.java).apply {
                action = ACTION_STOP
            }
            try {
                context.startService(stopIntent)
            } catch (_: Exception) {
                context.stopService(Intent(context, BackgroundGuardianService::class.java))
            }
        }
    }
}
