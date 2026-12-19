package com.whofedsnoop.who_fed_snoop

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.whofedsnoop.who_fed_snoop/platform"
        const val ACTION_WIDGET_FEED = "com.whofedsnoop.who_fed_snoop.ACTION_WIDGET_FEED"
        const val EXTRA_WIDGET_HOUSEHOLD_ID = "com.whofedsnoop.who_fed_snoop.EXTRA_HOUSEHOLD_ID"
    }

    private var methodChannel: MethodChannel? = null
    private var initialDeepLink: String? = null
    private var initialWidgetFeedHouseholdId: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        NotificationChannelHelper.ensureChannels(applicationContext)
    }

    /**
     * Extracts explicit Home Screen Widget Feed [ACTION_WIDGET_FEED] intents and clears
     * the action + extra immediately so configuration changes never double-log a meal.
     */
    private fun consumeWidgetFeedIntent(targetIntent: Intent?): String? {
        if (targetIntent?.action != ACTION_WIDGET_FEED) {
            return null
        }
        val explicitId = targetIntent.getStringExtra(EXTRA_WIDGET_HOUSEHOLD_ID)?.trim()
        val resolvedId = if (!explicitId.isNullOrEmpty()) {
            explicitId
        } else {
            WidgetPrefsStore.read(applicationContext).householdId
        }
        targetIntent.action = null
        targetIntent.removeExtra(EXTRA_WIDGET_HOUSEHOLD_ID)
        setIntent(targetIntent)
        return resolvedId
    }

    /**
     * Extracts any incoming deep-link / NFC URI (`/t`, `/h`, `/join`, `/s`) and clears
     * `intent.data` immediately so configuration changes or engine recreations
     * never re-fire a one-shot action like `/t`.
     */
    private fun consumeDeepLinkIntent(targetIntent: Intent?): String? {
        val dataString = targetIntent?.dataString
        if (!dataString.isNullOrEmpty()) {
            targetIntent.data = null
            setIntent(targetIntent)
            return dataString
        }
        return null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val launchedWidgetHouseholdId = consumeWidgetFeedIntent(intent)
        if (!launchedWidgetHouseholdId.isNullOrEmpty()) {
            initialWidgetFeedHouseholdId = launchedWidgetHouseholdId
        }
        val launchedLink = consumeDeepLinkIntent(intent)
        if (!launchedLink.isNullOrEmpty()) {
            initialDeepLink = launchedLink
        }

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "updateHomeWidget" -> {
                    val existing = WidgetPrefsStore.read(applicationContext)
                    val nextTransitionEpochMs =
                        (call.argument<Number>("nextTransitionEpochMs"))?.toLong() ?: 0L
                    val snapshot = WidgetDisplaySnapshot(
                        petName = call.argument<String>("petName") ?: "Snoop",
                        headline = call.argument<String>("headline") ?: "",
                        subheadline = call.argument<String>("subheadline") ?: "",
                        isFed = call.argument<Boolean>("isFed") ?: false,
                        mealPeriod = call.argument<String>("mealPeriod") ?: "Breakfast",
                        windowEmoji = call.argument<String>("windowEmoji") ?: "🐾",
                        windowId = call.argument<String>("windowId") ?: existing.windowId,
                        windowDate = call.argument<String>("windowDate") ?: existing.windowDate,
                        nextTransitionEpochMs = nextTransitionEpochMs,
                        nextWindowLabel = call.argument<String>("nextWindowLabel") ?: "",
                        nextWindowEmoji = call.argument<String>("nextWindowEmoji") ?: "🐾",
                        householdId = call.argument<String>("householdId")
                            ?: WidgetPrefsStore.DEFAULT_HOUSEHOLD_ID,
                        scheduleJson = call.argument<String>("scheduleJson")
                            ?: existing.scheduleJson,
                        useEmulator = call.argument<Boolean>("useEmulator") ?: false,
                        dailyTreatLimit = (call.argument<Number>("dailyTreatLimit"))?.toInt()
                            ?: existing.dailyTreatLimit,
                        todayTreatCount = (call.argument<Number>("todayTreatCount"))?.toInt()
                            ?: 0,
                        treatLogicalDate = call.argument<String>("treatLogicalDate")
                            ?: existing.treatLogicalDate,
                        lastSyncEpochMs = System.currentTimeMillis()
                    )

                    WidgetPrefsStore.write(applicationContext, snapshot)
                    WhoFedSnoopWidgetProvider.updateAllWidgets(applicationContext)
                    result.success(true)
                }
                "syncMealReminders" -> {
                    val existing = MealReminderPrefsStore.read(applicationContext)
                    val rawKeys = call.argument<List<*>>("fedWindowKeys").orEmpty()
                    val fedKeys = rawKeys.mapNotNull { it as? String }.toSet()
                    val reminderState = MealReminderState(
                        householdId = call.argument<String>("householdId") ?: existing.householdId,
                        petName = call.argument<String>("petName") ?: existing.petName,
                        memberName = call.argument<String>("memberName") ?: existing.memberName,
                        scheduleJson = call.argument<String>("scheduleJson") ?: existing.scheduleJson,
                        fedWindowKeys = fedKeys,
                        scheduledWindowIds = existing.scheduledWindowIds,
                        remindersEnabledOnDevice =
                            call.argument<Boolean>("remindersEnabledOnDevice") ?: true,
                        useEmulator = call.argument<Boolean>("useEmulator") ?: false
                    )
                    MealReminderScheduler.syncFromFlutter(applicationContext, reminderState)
                    result.success(true)
                }
                "getInitialDeepLink" -> {
                    val link = initialDeepLink
                    initialDeepLink = null
                    result.success(link)
                }
                "getInitialWidgetFeedHouseholdId" -> {
                    val householdId = initialWidgetFeedHouseholdId
                    initialWidgetFeedHouseholdId = null
                    result.success(householdId)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val widgetHouseholdId = consumeWidgetFeedIntent(intent)
        if (!widgetHouseholdId.isNullOrEmpty()) {
            val channel = methodChannel
            if (channel != null) {
                channel.invokeMethod("onWidgetFeed", widgetHouseholdId)
            } else {
                initialWidgetFeedHouseholdId = widgetHouseholdId
            }
            return
        }

        val dataString = consumeDeepLinkIntent(intent)
        if (!dataString.isNullOrEmpty()) {
            val channel = methodChannel
            if (channel != null) {
                channel.invokeMethod("onDeepLink", dataString)
            } else {
                initialDeepLink = dataString
            }
        } else {
            setIntent(intent)
        }
    }
}
