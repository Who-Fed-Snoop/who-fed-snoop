package com.whofedsnoop.who_fed_snoop

import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent

/**
 * Listens for incoming FCM data broadcasts (`com.google.android.c2dm.intent.RECEIVE`)
 * while the app is backgrounded or killed and triggers an immediate single-doc
 * [WidgetFirestoreSync] refresh so the Home Screen Widget reflects partner meals,
 * Undo retractions, and Treat Jar updates within ~1-2 seconds.
 */
class FcmWidgetSyncReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val widgetSyncFlag = intent.getStringExtra(EXTRA_WIDGET_SYNC)
        val incomingHouseholdId = intent.getStringExtra(EXTRA_HOUSEHOLD_ID)
        val kind = intent.getStringExtra(EXTRA_KIND)
        val windowId = intent.getStringExtra(EXTRA_WINDOW_ID)
        val windowDate = intent.getStringExtra(EXTRA_WINDOW_DATE)
        val isExtraMeal = intent.getStringExtra(EXTRA_IS_EXTRA_MEAL)

        // Update local missed-meal reminders unconditionally (0 reads, even with 0 widgets).
        MealReminderScheduler.handleFcmMealEvent(
            context = context,
            kind = kind,
            incomingHouseholdId = incomingHouseholdId,
            windowId = windowId,
            windowDate = windowDate,
            isExtraMeal = isExtraMeal
        )

        val manager = AppWidgetManager.getInstance(context)
        val widgetIds = manager.getAppWidgetIds(
            ComponentName(context, WhoFedSnoopWidgetProvider::class.java)
        )
        val cached = WidgetPrefsStore.read(context)

        if (shouldTriggerWidgetSync(
                widgetSyncFlag = widgetSyncFlag,
                incomingHouseholdId = incomingHouseholdId,
                cachedHouseholdId = cached.householdId,
                activeWidgetCount = widgetIds.size
            )
        ) {
            WidgetFirestoreSync.syncAsync(context, goAsync())
        }
    }

    companion object {
        const val EXTRA_WIDGET_SYNC = "widgetSync"
        const val EXTRA_HOUSEHOLD_ID = "householdId"
        const val EXTRA_KIND = "kind"
        const val EXTRA_WINDOW_ID = "windowId"
        const val EXTRA_WINDOW_DATE = "windowDate"
        const val EXTRA_IS_EXTRA_MEAL = "isExtraMeal"

        internal fun shouldTriggerWidgetSync(
            widgetSyncFlag: String?,
            incomingHouseholdId: String?,
            cachedHouseholdId: String,
            activeWidgetCount: Int
        ): Boolean {
            if (activeWidgetCount <= 0) {
                return false
            }
            if (!"true".equals(widgetSyncFlag?.trim(), ignoreCase = true)) {
                return false
            }
            val normalizedIncoming = incomingHouseholdId?.trim().orEmpty()
            return normalizedIncoming.isEmpty() || normalizedIncoming == cachedHouseholdId
        }
    }
}
