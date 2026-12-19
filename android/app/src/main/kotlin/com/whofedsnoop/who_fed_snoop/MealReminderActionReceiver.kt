package com.whofedsnoop.who_fed_snoop

import android.Manifest
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.util.Log
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FirebaseFirestore
import java.util.Date
import java.util.concurrent.Executors

/**
 * Handles the 1-tap Android lock-screen `[I Fed {petName}]` notification button:
 * delegates Firestore writes (with offline `WriteBatch` fallback) to
 * [MealReminderQuickFeedWriter], cancels the reminder, refreshes pinned Home
 * Widgets, and posts a quiet confirmation without unlocking or starting Flutter.
 */
class MealReminderActionReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_QUICK_FEED_FROM_REMINDER) {
            return
        }

        val appContext = context.applicationContext
        val state = MealReminderPrefsStore.read(appContext)
        val householdId = intent.getStringExtra(MealReminderScheduler.EXTRA_HOUSEHOLD_ID)
            ?.trim()?.ifEmpty { state.householdId } ?: state.householdId
        val windowId =
            intent.getStringExtra(MealReminderScheduler.EXTRA_WINDOW_ID)?.trim().orEmpty()
        val windowDate =
            intent.getStringExtra(MealReminderScheduler.EXTRA_WINDOW_DATE)?.trim().orEmpty()
        if (windowId.isEmpty() || windowDate.isEmpty()) {
            return
        }

        val periodWire = intent.getStringExtra(MealReminderScheduler.EXTRA_MEAL_PERIOD)
            ?.trim()?.ifEmpty { windowId } ?: windowId
        val windowLabel = intent.getStringExtra(MealReminderScheduler.EXTRA_WINDOW_LABEL)
            ?.trim()?.ifEmpty { "Meal" } ?: "Meal"
        val windowEmoji = intent.getStringExtra(MealReminderScheduler.EXTRA_WINDOW_EMOJI)
            ?.trim()?.ifEmpty { "🐾" } ?: "🐾"

        MealReminderScheduler.cancelWindowNotification(appContext, windowId)

        val pendingResult = goAsync()
        actionExecutor.execute {
            try {
                handleQuickFeedAsync(
                    context = appContext,
                    state = state,
                    householdId = householdId,
                    windowId = windowId,
                    windowDate = windowDate,
                    periodWire = periodWire,
                    windowLabel = windowLabel,
                    windowEmoji = windowEmoji
                )
            } catch (t: Throwable) {
                Log.w(TAG, "Quick feed from reminder failed", t)
            } finally {
                pendingResult.finish()
            }
        }
    }

    private fun handleQuickFeedAsync(
        context: Context,
        state: MealReminderState,
        householdId: String,
        windowId: String,
        windowDate: String,
        periodWire: String,
        windowLabel: String,
        windowEmoji: String
    ) {
        if (!WidgetFirestoreSync.ensureFirebaseAndConfigure(context, state.useEmulator)) {
            postFallbackOpenAppNotification(context, householdId, windowId, windowLabel)
            return
        }

        val currentUser = FirebaseAuth.getInstance().currentUser
        if (currentUser == null) {
            postFallbackOpenAppNotification(context, householdId, windowId, windowLabel)
            return
        }

        val firestore = FirebaseFirestore.getInstance()
        val nowMs = System.currentTimeMillis()
        val feedingId = "${windowDate}_$windowId"
        val fallbackName = state.memberName.trim().ifEmpty { "Someone" }.take(50)

        val outcome = MealReminderQuickFeedWriter.logRegularMeal(
            firestore = firestore,
            householdId = householdId,
            feedingId = feedingId,
            periodWire = periodWire.take(32),
            windowId = windowId.take(32),
            windowLabel = windowLabel.take(24),
            windowEmoji = windowEmoji.take(8),
            windowDate = windowDate.take(30),
            uid = currentUser.uid,
            fallbackName = fallbackName,
            nowDate = Date(nowMs)
        )

        if (outcome is QuickFeedResult.Failed) {
            postFallbackOpenAppNotification(context, householdId, windowId, windowLabel)
            return
        }

        MealReminderScheduler.markWindowFedLocally(context, feedingId, windowId)

        val displayActor = when (outcome) {
            is QuickFeedResult.Logged -> outcome.fedByName
            is QuickFeedResult.AlreadyFed -> outcome.fedByName
            is QuickFeedResult.QueuedOffline -> outcome.fedByName
            QuickFeedResult.Failed -> fallbackName
        }

        if (WidgetAlarmScheduler.hasActiveWidgets(context)) {
            val synced = if (outcome !is QuickFeedResult.QueuedOffline) {
                try {
                    WidgetFirestoreSync.syncNow(context) == WidgetFirestoreSync.SyncOutcome.UPDATED
                } catch (_: Throwable) {
                    false
                }
            } else {
                false
            }
            if (!synced) {
                updateCachedWidgetLocally(
                    context = context,
                    householdId = householdId,
                    windowId = windowId,
                    windowDate = windowDate,
                    windowLabel = windowLabel,
                    fedByName = displayActor,
                    nowMs = nowMs
                )
            }
        }

        val confirmationText = when (outcome) {
            is QuickFeedResult.Logged ->
                "✅ $displayActor fed ${state.petName} $windowLabel!"
            is QuickFeedResult.AlreadyFed ->
                "✅ $windowLabel was already logged (${outcome.fedByName})."
            is QuickFeedResult.QueuedOffline ->
                "✅ Saved ${state.petName}'s $windowLabel offline — will sync when connected."
            QuickFeedResult.Failed -> return
        }
        postQuietStatusNotification(
            context = context,
            notificationId = MealReminderPlanner.notificationId(windowId) + CONFIRM_ID_OFFSET,
            householdId = householdId,
            title = "${state.petName} is fed!",
            body = confirmationText,
            timeoutMs = 4_000L
        )
    }

    private fun updateCachedWidgetLocally(
        context: Context,
        householdId: String,
        windowId: String,
        windowDate: String,
        windowLabel: String,
        fedByName: String,
        nowMs: Long
    ) {
        val cached = WidgetPrefsStore.read(context)
        if (cached.householdId != householdId) return
        val resolved = MealWindowResolver.resolveFromCachedSnapshot(cached, nowMs)
        if (resolved.windowId != windowId || resolved.windowDate != windowDate) return

        val treatSuffix = if (resolved.todayTreatCount > 0) {
            " • 🦴 ${resolved.todayTreatCount}/${resolved.dailyTreatLimit} treats"
        } else {
            ""
        }
        WidgetPrefsStore.write(
            context,
            cached.copy(
                headline = "✅ $fedByName fed ${resolved.petName} $windowLabel",
                subheadline = "Logged at ${MealWindowResolver.formatClockTime(nowMs)}$treatSuffix",
                isFed = true,
                mealPeriod = windowLabel,
                windowId = windowId,
                windowDate = windowDate,
                nextTransitionEpochMs = resolved.nextTransitionEpochMs,
                nextWindowLabel = resolved.nextWindowLabel,
                nextWindowEmoji = resolved.nextWindowEmoji,
                todayTreatCount = resolved.todayTreatCount,
                lastSyncEpochMs = nowMs
            )
        )
        WhoFedSnoopWidgetProvider.renderAllWidgetsFromPrefs(context)
    }

    private fun postFallbackOpenAppNotification(
        context: Context,
        householdId: String,
        windowId: String,
        windowLabel: String
    ) {
        postQuietStatusNotification(
            context = context,
            notificationId = MealReminderPlanner.notificationId(windowId),
            householdId = householdId,
            title = "Open Who Fed Snoop? to finish",
            body = "Tap to open the app and log $windowLabel.",
            timeoutMs = null
        )
    }

    private fun postQuietStatusNotification(
        context: Context,
        notificationId: Int,
        householdId: String,
        title: String,
        body: String,
        timeoutMs: Long?
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }

        NotificationChannelHelper.ensureChannels(context)
        val manager = context.getSystemService(NotificationManager::class.java) ?: return

        val openIntent = Intent(context, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            data = Uri.parse("https://whofedsnoop.com/h/$householdId")
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val contentPendingIntent = PendingIntent.getActivity(
            context,
            notificationId,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, NotificationChannelHelper.CHANNEL_TREATS_QUIET)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }

        builder
            .setSmallIcon(R.drawable.ic_stat_snoop)
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(contentPendingIntent)
            .setAutoCancel(true)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && timeoutMs != null) {
            builder.setTimeoutAfter(timeoutMs)
        }

        manager.notify(notificationId, builder.build())
    }

    companion object {
        private const val TAG = "MealReminderActionRx"
        const val ACTION_QUICK_FEED_FROM_REMINDER =
            "com.whofedsnoop.who_fed_snoop.ACTION_QUICK_FEED_FROM_REMINDER"
        private const val CONFIRM_ID_OFFSET = 20_000

        private val actionExecutor = Executors.newSingleThreadExecutor { runnable ->
            Thread(runnable, "wfs-reminder-action").apply { isDaemon = true }
        }
    }
}
