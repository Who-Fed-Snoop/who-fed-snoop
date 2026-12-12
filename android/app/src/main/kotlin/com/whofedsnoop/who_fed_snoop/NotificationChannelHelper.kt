package com.whofedsnoop.who_fed_snoop

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build

/**
 * Ensures the app's Android notification channels exist idempotently on API 26+:
 * - [CHANNEL_FEEDINGS_HIGH]: Instant partner meal & 10s Undo alerts (high importance).
 * - [CHANNEL_TREATS_QUIET]: Optional calm treat updates (low importance, no buzz).
 */
object NotificationChannelHelper {
    const val CHANNEL_FEEDINGS_HIGH = "snoop_feedings_high"
    const val CHANNEL_TREATS_QUIET = "snoop_treats_quiet"

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return
        }
        val manager = context.getSystemService(NotificationManager::class.java) ?: return

        val feedingChannel = NotificationChannel(
            CHANNEL_FEEDINGS_HIGH,
            "Partner Meal Alerts",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Instant alerts when your partner feeds Snoop or taps 10s Undo."
        }

        val treatChannel = NotificationChannel(
            CHANNEL_TREATS_QUIET,
            "Treat Jar Updates (Quiet)",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Calm, non-buzzing updates when your partner logs a treat."
        }

        manager.createNotificationChannels(listOf(feedingChannel, treatChannel))
    }
}
