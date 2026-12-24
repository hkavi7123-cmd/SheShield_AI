package com.hariharan.sheshieldai

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        if (action == Intent.ACTION_BOOT_COMPLETED ||
            action == Intent.ACTION_MY_PACKAGE_REPLACED ||
            action == "android.intent.action.QUICKBOOT_POWERON"
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val resumeOnBoot = prefs.getBoolean(KEY_RESUME_ON_BOOT, true)
            val wasProtectionActive = prefs.getBoolean(KEY_PROTECTION_ENABLED, false)

            Log.d(TAG, "Boot event received: action=$action, resumeOnBoot=$resumeOnBoot, wasActive=$wasProtectionActive")

            if (resumeOnBoot && wasProtectionActive) {
                try {
                    BackgroundGuardianService.start(context)
                    Log.i(TAG, "BackgroundGuardianService automatically resumed after reboot.")
                } catch (e: Exception) {
                    // Android 14/15 or OEM power managers may block FGS start from BOOT_COMPLETED
                    Log.w(TAG, "BackgroundGuardianService start blocked on boot: ${e.message}", e)
                    showResumePromptNotification(context)
                }
            }
        }
    }

    private fun showResumePromptNotification(context: Context) {
        try {
            val notificationManager = context.getSystemService(NotificationManager::class.java) ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    RESUME_CHANNEL_ID,
                    "Background Guardian Status",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "Prompts to resume background protection after device reboot."
                }
                notificationManager.createNotificationChannel(channel)
            }

            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                RESUME_REQUEST_CODE,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, RESUME_CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }

            val notification = builder
                .setSmallIcon(android.R.drawable.ic_menu_mylocation)
                .setContentTitle("SheShield AI Protection Paused")
                .setContentText("Device restarted. Tap to resume background shake SOS protection.")
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)
                .build()

            notificationManager.notify(RESUME_NOTIFICATION_ID, notification)
        } catch (e: Exception) {
            Log.w(TAG, "Could not show boot resume notification: ${e.message}")
        }
    }

    companion object {
        private const val TAG = "SheShieldBoot"
        private const val RESUME_CHANNEL_ID = "background_guardian_boot_resume"
        private const val RESUME_NOTIFICATION_ID = 7310
        private const val RESUME_REQUEST_CODE = 7311
        const val PREFS_NAME = "sheshield_native_prefs"
        const val KEY_RESUME_ON_BOOT = "resume_on_boot"
        const val KEY_PROTECTION_ENABLED = "is_protection_enabled"
        const val KEY_SHAKE_THRESHOLD = "shake_threshold"
        const val KEY_SHAKE_COOLDOWN_MS = "shake_cooldown_ms"
    }
}
