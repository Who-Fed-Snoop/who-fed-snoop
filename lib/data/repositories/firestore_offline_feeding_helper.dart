import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/active_meal_window.dart';
import '../../domain/models/feeding_event.dart';
import '../../domain/models/household.dart';
import 'firestore_household_mapper.dart';
import 'household_state_policy.dart';

/// Handles offline/poor-signal fallback for deterministic regular meal logging
/// using an atomic Firestore `WriteBatch` that queues locally and syncs upon reconnect.
abstract final class FirestoreOfflineFeedingHelper {
  static bool isOfflineTransactionError(Object error) {
    if (error is TimeoutException) {
      return true;
    }
    if (error is FirebaseException) {
      final code = error.code.toLowerCase();
      if (code == 'unavailable' || code == 'deadline-exceeded') {
        return true;
      }
    }
    final msg = error.toString().toLowerCase();
    return msg.contains('unavailable') ||
        msg.contains('client is offline') ||
        msg.contains('network error') ||
        msg.contains('unable to resolve host') ||
        msg.contains('failed to get document because the client is offline');
  }

  /// Logs a regular meal for [cachedHousehold]'s active window via a `WriteBatch`
  /// (`feedings/{YYYY-MM-DD_windowId}` create + dot-notation `todayMeals.<id>` +
  /// `lastFeeding`).
  ///
  /// Firestore persists the batch to its local offline queue immediately, while
  /// `batch.commit()` resolves only after server acknowledgment. We race `commit()`
  /// with [commitWait] so the UI confirms immediately in zero-bar basements/pantries
  /// without ever leaking an unhandled async error if the batch is later rejected
  /// on server reconnect (e.g., partner already logged the same window).
  static Future<FeedingEvent> logRegularMealOfflineBatch({
    required FirebaseFirestore firestore,
    required String householdId,
    required Household cachedHousehold,
    required String fedByUid,
    required String fedByName,
    required DateTime now,
    Duration commitWait = const Duration(milliseconds: 500),
  }) async {
    final window = ActiveMealWindow.forTime(now, schedule: cachedHousehold.schedule);
    final existing = cachedHousehold.feedingForWindow(window);
    if (existing != null) {
      return existing;
    }

    final newEvent = HouseholdStatePolicy.buildFeedingEvent(
      window: window,
      fedByUid: fedByUid,
      fedByName: fedByName,
      now: now,
      isExtraMeal: false,
    );

    final householdDocRef = firestore.collection('households').doc(householdId);
    final feedingDocRef = householdDocRef.collection('feedings').doc(newEvent.id);
    final eventPayload = FirestoreHouseholdMapper.feedingToFirestoreMap(newEvent);

    // Prefer dot-notation when under the 30-entry `firestore.rules` map limit so concurrent
    // partner logs in distinct windows never overwrite each other on reconnect; fall back to
    // rewriting the pruned 48h map if approaching the cap.
    final householdUpdates = <String, Object?>{
      'lastFeeding': eventPayload,
    };
    if (cachedHousehold.todayMeals.length >= 26) {
      final pruned = HouseholdStatePolicy.pruneTodayMeals(
        <String, FeedingEvent>{...cachedHousehold.todayMeals, newEvent.id: newEvent},
        now,
      );
      householdUpdates['todayMeals'] = FirestoreHouseholdMapper.todayMealsToFirestoreMap(pruned);
    } else {
      householdUpdates['todayMeals.${newEvent.id}'] = eventPayload;
    }

    final batch = firestore.batch()
      ..set(feedingDocRef, eventPayload)
      ..update(householdDocRef, householdUpdates);

    final commitFuture = batch.commit();
    // Prevent unhandled Future errors if connectivity returns after timeout and
    // another household member already won the deterministic feeding doc.
    unawaited(commitFuture.catchError((Object _) {}));

    try {
      await commitFuture.timeout(commitWait);
    } on TimeoutException {
      // Expected while offline: local Firestore cache & stream already emit newEvent.
    }

    return newEvent;
  }
}
