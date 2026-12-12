import {
  onDocumentCreated,
  onDocumentDeleted,
} from "firebase-functions/v2/firestore";
import * as admin from "firebase-admin";
import {
  buildMealDeletedMessage,
  buildMealLoggedMessage,
  buildTreatMessages,
  collectRecipientDevices,
  DeviceDoc,
  FeedingDoc,
  findStaleDevices,
  HouseholdDoc,
  RecipientDevice,
  TreatDoc,
} from "./payloads";

admin.initializeApp();

/**
 * Blaze cost-control defaults across every Firestore trigger:
 * - Zero idle warm instances (`minInstances: 0`) -> $0/mo when quiet.
 * - Strict concurrency ceiling (`maxInstances: 5`) + compact `256MiB` memory
 *   guard against runaway billing spikes.
 */
const TRIGGER_OPTIONS = {
  minInstances: 0,
  maxInstances: 5,
  memory: "256MiB" as const,
};

async function loadHouseholdAndRecipients(
  householdId: string,
  actorUid: string
): Promise<{ petName: string; recipients: RecipientDevice[] } | null> {
  const householdRef = admin
    .firestore()
    .collection("households")
    .doc(householdId);

  const [householdSnap, devicesSnap] = await Promise.all([
    householdRef.get(),
    householdRef.collection("devices").get(),
  ]);

  if (!householdSnap.exists) {
    return null;
  }

  const household = householdSnap.data() as HouseholdDoc;
  const petName = (household.petName || "Snoop").trim() || "Snoop";
  const members = household.members || {};

  const devices: RecipientDevice[] = [];
  for (const docSnap of devicesSnap.docs) {
    const data = docSnap.data() as DeviceDoc;
    if (typeof data.uid === "string" && typeof data.token === "string") {
      devices.push({
        source: "device",
        docId: docSnap.id,
        uid: data.uid,
        token: data.token,
        platform: data.platform || "android",
        treatAlertsEnabled: data.treatAlertsEnabled === true,
      });
    }
  }

  return {
    petName,
    recipients: collectRecipientDevices(devices, members, actorUid),
  };
}

async function sendAndPrune(
  householdId: string,
  sentDevices: RecipientDevice[],
  message: admin.messaging.MulticastMessage
): Promise<void> {
  if (sentDevices.length === 0 || message.tokens.length === 0) {
    return;
  }

  const response = await admin.messaging().sendEachForMulticast(message);
  if (response.failureCount === 0) {
    return;
  }

  const stale = findStaleDevices(sentDevices, response.responses);
  if (stale.length === 0) {
    return;
  }

  const householdRef = admin
    .firestore()
    .collection("households")
    .doc(householdId);
  const batch = admin.firestore().batch();
  let writeCount = 0;
  const legacyClears: Record<string, admin.firestore.FieldValue> = {};

  for (const device of stale) {
    if (device.source === "device") {
      batch.delete(householdRef.collection("devices").doc(device.docId));
      writeCount += 1;
    } else if (device.source === "legacy_member") {
      legacyClears[`members.${device.uid}.fcmToken`] =
        admin.firestore.FieldValue.delete();
    }
  }

  if (Object.keys(legacyClears).length > 0) {
    batch.update(householdRef, legacyClears);
    writeCount += 1;
  }

  if (writeCount > 0) {
    await batch.commit();
  }
}

/**
 * Triggered whenever a household member logs a meal (regular or bonus scoop) in
 * `/households/{householdId}/feedings/{feedingId}`.
 *
 * Dispatches an instant high-priority FCM push notification to all other
 * household devices, opening safe view-only `/h/{householdId}` (never `/tap`).
 */
export const onMealLogged = onDocumentCreated(
  {
    document: "households/{householdId}/feedings/{feedingId}",
    ...TRIGGER_OPTIONS,
  },
  async (event) => {
    const feeding = event.data?.data() as FeedingDoc | undefined;
    if (!feeding) return;

    const { householdId, feedingId } = event.params;
    const loaded = await loadHouseholdAndRecipients(
      householdId,
      feeding.fedByUid
    );
    if (!loaded || loaded.recipients.length === 0) return;

    const message = buildMealLoggedMessage({
      householdId,
      feedingId,
      petName: loaded.petName,
      feeding,
      tokens: loaded.recipients.map((r) => r.token),
    });
    await sendAndPrune(householdId, loaded.recipients, message);
  }
);

/**
 * Triggered whenever a logged meal is undone/deleted from
 * `/households/{householdId}/feedings/{feedingId}`.
 *
 * Uses the exact same collapse key (`tag` / `apns-collapse-id` = `feedingId`)
 * so partner phones replace the earlier "Snoop is fed!" banner with Undo status
 * and refresh their Home Screen Widget in the background.
 */
export const onMealDeleted = onDocumentDeleted(
  {
    document: "households/{householdId}/feedings/{feedingId}",
    ...TRIGGER_OPTIONS,
  },
  async (event) => {
    const feeding = event.data?.data() as FeedingDoc | undefined;
    if (!feeding) return;

    const { householdId, feedingId } = event.params;
    const loaded = await loadHouseholdAndRecipients(
      householdId,
      feeding.fedByUid
    );
    if (!loaded || loaded.recipients.length === 0) return;

    const message = buildMealDeletedMessage({
      householdId,
      feedingId,
      petName: loaded.petName,
      feeding,
      tokens: loaded.recipients.map((r) => r.token),
    });
    await sendAndPrune(householdId, loaded.recipients, message);
  }
);

/**
 * Triggered whenever a household member logs a treat in
 * `/households/{householdId}/treats/{treatId}`.
 *
 * Sends a calm low-priority notification only to devices that opted into
 * `treatAlertsEnabled`, and sends a silent data-only background ping to all
 * other household devices so their Home Widget treat counter updates immediately.
 */
export const onTreatLogged = onDocumentCreated(
  {
    document: "households/{householdId}/treats/{treatId}",
    ...TRIGGER_OPTIONS,
  },
  async (event) => {
    const treat = event.data?.data() as TreatDoc | undefined;
    if (!treat) return;

    const { householdId, treatId } = event.params;
    const loaded = await loadHouseholdAndRecipients(
      householdId,
      treat.givenByUid
    );
    if (!loaded || loaded.recipients.length === 0) return;

    const {
      alertMessage,
      alertRecipients,
      silentMessage,
      silentRecipients,
    } = buildTreatMessages({
      householdId,
      treatId,
      petName: loaded.petName,
      treat,
      recipients: loaded.recipients,
    });

    await Promise.all([
      alertMessage
        ? sendAndPrune(householdId, alertRecipients, alertMessage)
        : Promise.resolve(),
      silentMessage
        ? sendAndPrune(householdId, silentRecipients, silentMessage)
        : Promise.resolve(),
    ]);
  }
);
