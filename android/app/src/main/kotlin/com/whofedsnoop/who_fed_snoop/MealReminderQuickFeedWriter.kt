package com.whofedsnoop.who_fed_snoop

import android.util.Log
import com.google.android.gms.tasks.Tasks
import com.google.firebase.Timestamp
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.FirebaseFirestoreException
import java.util.Date
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

internal sealed interface QuickFeedResult {
    data class Logged(val fedByName: String) : QuickFeedResult
    data class AlreadyFed(val fedByName: String) : QuickFeedResult
    data class QueuedOffline(val fedByName: String) : QuickFeedResult
    data object Failed : QuickFeedResult
}

/**
 * Performs the atomic Firestore transaction + offline `WriteBatch` fallback
 * for lock-screen quick-feed notification actions.
 */
internal object MealReminderQuickFeedWriter {
    private const val TAG = "MealReminderQuickFeed"
    private const val FIRESTORE_TIMEOUT_SECONDS = 7L
    private const val OFFLINE_BATCH_WAIT_MS = 500L
    private const val FORTY_EIGHT_HOURS_MS = 48L * 60L * 60L * 1000L

    fun logRegularMeal(
        firestore: FirebaseFirestore,
        householdId: String,
        feedingId: String,
        periodWire: String,
        windowId: String,
        windowLabel: String,
        windowEmoji: String,
        windowDate: String,
        uid: String,
        fallbackName: String,
        nowDate: Date
    ): QuickFeedResult {
        val householdRef = firestore.collection("households").document(householdId)
        val feedingRef = householdRef.collection("feedings").document(feedingId)

        fun buildPayload(actorName: String): Map<String, Any> = mapOf(
            "id" to feedingId,
            "mealPeriod" to periodWire,
            "windowId" to windowId,
            "windowLabel" to windowLabel,
            "windowEmoji" to windowEmoji,
            "windowDate" to windowDate,
            "fedByUid" to uid,
            "fedByName" to actorName.trim().ifEmpty { "Someone" }.take(50),
            "fedAt" to Timestamp(nowDate),
            "isExtraMeal" to false
        )

        return try {
            Tasks.await(
                firestore.runTransaction { transaction ->
                    val householdSnap = transaction.get(householdRef)
                    val data = householdSnap.data ?: return@runTransaction QuickFeedResult.Failed
                    val members =
                        data["members"] as? Map<*, *> ?: return@runTransaction QuickFeedResult.Failed
                    val memberMap =
                        members[uid] as? Map<*, *> ?: return@runTransaction QuickFeedResult.Failed

                    val feedingSnap = transaction.get(feedingRef)
                    if (feedingSnap.exists()) {
                        val existingName =
                            (feedingSnap.getString("fedByName"))?.trim()?.ifEmpty { "your partner" }
                                ?: "your partner"
                        return@runTransaction QuickFeedResult.AlreadyFed(existingName)
                    }

                    val memberName =
                        (memberMap["name"] as? String)?.trim()?.ifEmpty { fallbackName }
                            ?: fallbackName
                    val payload = buildPayload(memberName)
                    transaction.set(feedingRef, payload)

                    val existingTodayMeals = data["todayMeals"] as? Map<*, *>
                    val updatedTodayMealsSize = existingTodayMeals?.size ?: 0
                    if (updatedTodayMealsSize >= 26 && existingTodayMeals != null) {
                        val cutoffMs = nowDate.time - FORTY_EIGHT_HOURS_MS
                        val pruned = buildPrunedTodayMealsMap(
                            existingTodayMeals = existingTodayMeals,
                            newId = feedingId,
                            newPayload = payload,
                            cutoffMs = cutoffMs,
                            fallbackNowMs = nowDate.time
                        )
                        transaction.update(
                            householdRef,
                            mapOf("lastFeeding" to payload, "todayMeals" to pruned)
                        )
                    } else {
                        transaction.update(
                            householdRef,
                            mapOf("lastFeeding" to payload, "todayMeals.$feedingId" to payload)
                        )
                    }
                    QuickFeedResult.Logged(memberName)
                },
                FIRESTORE_TIMEOUT_SECONDS,
                TimeUnit.SECONDS
            )
        } catch (t: Throwable) {
            if (!isOfflineError(t)) {
                Log.w(TAG, "Quick-feed transaction failed permanently", t)
                return QuickFeedResult.Failed
            }
            val payload = buildPayload(fallbackName)
            val batch = firestore.batch()
            batch.set(feedingRef, payload)
            batch.update(
                householdRef,
                mapOf("lastFeeding" to payload, "todayMeals.$feedingId" to payload)
            )
            val commitTask = batch.commit()
            try {
                Tasks.await(commitTask, OFFLINE_BATCH_WAIT_MS, TimeUnit.MILLISECONDS)
            } catch (_: TimeoutException) {
                // Expected offline: local Firestore persistence queues batch cleanly.
            } catch (batchErr: Throwable) {
                Log.w(TAG, "Offline quick-feed WriteBatch failed", batchErr)
                return QuickFeedResult.Failed
            }
            QuickFeedResult.QueuedOffline(fallbackName)
        }
    }

    private fun buildPrunedTodayMealsMap(
        existingTodayMeals: Map<*, *>,
        newId: String,
        newPayload: Map<String, Any>,
        cutoffMs: Long,
        fallbackNowMs: Long
    ): Map<String, Any> {
        data class EntryWithTs(val key: String, val value: Any, val fedAtMs: Long)

        val entries = mutableListOf<EntryWithTs>()
        for ((k, v) in existingTodayMeals) {
            if (k !is String || v !is Map<*, *> || k == newId) continue
            val isExtra = (v["isExtraMeal"] as? Boolean) ?: false
            if (isExtra) continue
            val fedAtMs = WidgetFirestoreSync.parseTimestampEpochMs(v["fedAt"], fallbackNowMs)
            if (fedAtMs >= cutoffMs) {
                entries.add(EntryWithTs(k, v, fedAtMs))
            }
        }
        entries.add(EntryWithTs(newId, newPayload, fallbackNowMs))
        entries.sortByDescending { it.fedAtMs }
        val result = LinkedHashMap<String, Any>()
        for (entry in entries.take(25)) {
            result[entry.key] = entry.value
        }
        return result
    }

    private fun isOfflineError(t: Throwable): Boolean {
        val unwrapped = t.cause ?: t
        if (t is TimeoutException || unwrapped is TimeoutException) return true
        if (unwrapped is FirebaseFirestoreException) {
            val code = unwrapped.code
            if (code == FirebaseFirestoreException.Code.UNAVAILABLE ||
                code == FirebaseFirestoreException.Code.DEADLINE_EXCEEDED
            ) {
                return true
            }
        }
        val msg = (unwrapped.message ?: t.message).orEmpty().lowercase()
        return msg.contains("unavailable") ||
            msg.contains("offline") ||
            msg.contains("network error") ||
            msg.contains("unable to resolve host")
    }
}
