import type * as admin from "firebase-admin";

export interface DeviceDoc {
  uid: string;
  token: string;
  platform?: string | null;
  treatAlertsEnabled?: boolean;
  updatedAt?: admin.firestore.Timestamp | string;
}

export interface RecipientDevice {
  source: "device" | "legacy_member";
  docId: string;
  uid: string;
  token: string;
  platform: string;
  treatAlertsEnabled: boolean;
}

export interface HouseholdMember {
  name: string;
  fcmToken?: string | null;
}

export interface HouseholdDoc {
  petName?: string;
  members?: Record<string, HouseholdMember>;
}

export interface FeedingDoc {
  mealPeriod: string;
  windowId?: string | null;
  windowLabel?: string | null;
  windowEmoji?: string | null;
  windowDate: string;
  fedByUid: string;
  fedByName: string;
  fedAt: admin.firestore.Timestamp | string;
  isExtraMeal?: boolean;
}

export interface TreatDoc {
  preset: string;
  label: string;
  emoji?: string | null;
  quantity?: number;
  caloriesPerUnit?: number;
  logicalDate: string;
  givenByUid: string;
  givenByName: string;
  givenAt: admin.firestore.Timestamp | string;
  note?: string | null;
}

export const STALE_TOKEN_ERROR_CODES = new Set<string>([
  "messaging/registration-token-not-registered",
  "messaging/invalid-registration-token",
]);

/**
 * Formats a human-readable meal label from `windowLabel` if present,
 * falling back to title-casing `mealPeriod` (e.g. "lateSnack" / "late_snack" -> "Late Snack").
 */
export function resolveMealLabel(feeding: FeedingDoc): string {
  const explicitLabel = feeding.windowLabel?.trim();
  if (explicitLabel) {
    return explicitLabel;
  }

  const raw = (feeding.mealPeriod || "Meal").trim();
  if (!raw) return "Meal";

  const spaced = raw
    .replace(/([a-z0-9])([A-Z])/g, "$1 $2")
    .replace(/[_-]+/g, " ")
    .trim();

  return spaced
    .split(/\s+/)
    .map((word) => word.charAt(0).toUpperCase() + word.slice(1).toLowerCase())
    .join(" ");
}

/**
 * Builds the safe view-only household deep link opened when tapping push notifications.
 * Never returns `/tap/{id}` so notification taps open status cleanly without logging a meal.
 */
export function buildHouseholdDeepLink(householdId: string): string {
  return `https://whofedsnoop.com/h/${householdId}`;
}

/**
 * Collects deduplicated recipient device registrations across the private
 * `households/{id}/devices` subcollection and legacy `members[uid].fcmToken`
 * fallback, excluding both the actor UID and every token belonging to the actor.
 */
export function collectRecipientDevices(
  devices: RecipientDevice[],
  legacyMembers: Record<string, HouseholdMember>,
  actorUid: string
): RecipientDevice[] {
  const actorTokens = new Set<string>();
  for (const device of devices) {
    const trimmed = device.token.trim();
    if (device.uid === actorUid && trimmed) {
      actorTokens.add(trimmed);
    }
  }
  const legacyActorToken = legacyMembers[actorUid]?.fcmToken?.trim();
  if (legacyActorToken) {
    actorTokens.add(legacyActorToken);
  }

  const byToken = new Map<string, RecipientDevice>();
  for (const device of devices) {
    const token = device.token.trim();
    if (!token || device.uid === actorUid || actorTokens.has(token)) {
      continue;
    }
    if (!byToken.has(token)) {
      byToken.set(token, {
        ...device,
        token,
        platform: device.platform || "android",
        treatAlertsEnabled: device.treatAlertsEnabled === true,
      });
    }
  }

  for (const [uid, member] of Object.entries(legacyMembers)) {
    const token = member.fcmToken?.trim();
    if (!token || uid === actorUid || actorTokens.has(token)) {
      continue;
    }
    if (!byToken.has(token)) {
      byToken.set(token, {
        source: "legacy_member",
        docId: uid,
        uid,
        token,
        platform: "android",
        treatAlertsEnabled: false,
      });
    }
  }

  return Array.from(byToken.values());
}

export function buildMealLoggedMessage(params: {
  householdId: string;
  feedingId: string;
  petName: string;
  feeding: FeedingDoc;
  tokens: string[];
}): admin.messaging.MulticastMessage {
  const { householdId, feedingId, petName, feeding, tokens } = params;
  const mealLabel = resolveMealLabel(feeding);
  const isExtraMeal = feeding.isExtraMeal === true;
  const fedByName = (feeding.fedByName || "Someone").trim() || "Someone";

  const title = isExtraMeal
    ? `🥣 Bonus scoop for ${petName}!`
    : `🐾 ${petName} is fed!`;
  const body = isExtraMeal
    ? `${fedByName} logged a bonus scoop for ${petName} (${mealLabel}).`
    : `${fedByName} fed ${petName} ${mealLabel}.`;

  return {
    tokens,
    notification: { title, body },
    data: {
      kind: "meal",
      householdId,
      feedingId,
      mealPeriod: feeding.mealPeriod || "breakfast",
      windowId: feeding.windowId || feeding.mealPeriod || "breakfast",
      windowLabel: mealLabel,
      windowDate: feeding.windowDate || "",
      fedByName,
      isExtraMeal: String(isExtraMeal),
      deepLink: buildHouseholdDeepLink(householdId),
      widgetSync: "true",
    },
    android: {
      priority: "high",
      notification: {
        channelId: "snoop_feedings_high",
        tag: feedingId,
      },
    },
    apns: {
      headers: {
        "apns-collapse-id": feedingId,
        "apns-priority": "10",
      },
      payload: {
        aps: {
          sound: "default",
          mutableContent: true,
          contentAvailable: true,
        },
      },
    },
  };
}

export function buildMealDeletedMessage(params: {
  householdId: string;
  feedingId: string;
  petName: string;
  feeding: FeedingDoc;
  tokens: string[];
}): admin.messaging.MulticastMessage {
  const { householdId, feedingId, petName, feeding, tokens } = params;
  const mealLabel = resolveMealLabel(feeding);
  const isExtraMeal = feeding.isExtraMeal === true;
  const actor = (feeding.fedByName || "Someone").trim() || "Someone";

  const title = isExtraMeal
    ? `↩️ Bonus scoop undone`
    : `↩️ ${petName}'s ${mealLabel} undone`;
  const body = isExtraMeal
    ? `↩️ Undo: ${actor} reverted a bonus scoop for ${petName}.`
    : `↩️ Undo: ${actor} reverted ${mealLabel} — ${petName} still needs to eat!`;

  return {
    tokens,
    notification: { title, body },
    data: {
      kind: "meal_undo",
      householdId,
      feedingId,
      mealPeriod: feeding.mealPeriod || "breakfast",
      windowId: feeding.windowId || feeding.mealPeriod || "breakfast",
      windowLabel: mealLabel,
      windowDate: feeding.windowDate || "",
      fedByName: actor,
      isExtraMeal: String(isExtraMeal),
      deepLink: buildHouseholdDeepLink(householdId),
      widgetSync: "true",
    },
    android: {
      priority: "high",
      notification: {
        channelId: "snoop_feedings_high",
        tag: feedingId,
      },
    },
    apns: {
      headers: {
        "apns-collapse-id": feedingId,
        "apns-priority": "10",
      },
      payload: {
        aps: {
          sound: "default",
          mutableContent: true,
          contentAvailable: true,
        },
      },
    },
  };
}

export function buildTreatMessages(params: {
  householdId: string;
  treatId: string;
  petName: string;
  treat: TreatDoc;
  recipients: RecipientDevice[];
}): {
  alertMessage?: admin.messaging.MulticastMessage;
  alertRecipients: RecipientDevice[];
  silentMessage?: admin.messaging.MulticastMessage;
  silentRecipients: RecipientDevice[];
} {
  const { householdId, treatId, petName, treat, recipients } = params;
  const qty =
    typeof treat.quantity === "number" && treat.quantity > 1
      ? Math.floor(treat.quantity)
      : 1;
  const label = (treat.label || "a treat").trim() || "a treat";
  const givenByName = (treat.givenByName || "Someone").trim() || "Someone";
  const logicalDate = treat.logicalDate || "";
  const collapseTag = `treat_${householdId}_${logicalDate || "today"}`;

  const sharedData: Record<string, string> = {
    kind: "treat",
    householdId,
    treatId,
    preset: treat.preset || "custom",
    label,
    quantity: String(qty),
    logicalDate,
    givenByName,
    deepLink: buildHouseholdDeepLink(householdId),
    widgetSync: "true",
  };

  const alertRecipients = recipients.filter((r) => r.treatAlertsEnabled === true);
  const silentRecipients = recipients.filter((r) => !r.treatAlertsEnabled);

  const alertMessage: admin.messaging.MulticastMessage | undefined =
    alertRecipients.length > 0
      ? {
          tokens: alertRecipients.map((r) => r.token),
          notification: {
            title: `🦴 Treat for ${petName}`,
            body: `${givenByName} gave ${petName} ${qty > 1 ? `${qty}x ` : ""}${label}.`,
          },
          data: sharedData,
          android: {
            priority: "normal",
            notification: {
              channelId: "snoop_treats_quiet",
              tag: collapseTag,
            },
          },
          apns: {
            headers: {
              "apns-collapse-id": collapseTag,
              "apns-priority": "5",
            },
            payload: {
              aps: {
                contentAvailable: true,
              },
            },
          },
        }
      : undefined;

  const silentMessage: admin.messaging.MulticastMessage | undefined =
    silentRecipients.length > 0
      ? {
          tokens: silentRecipients.map((r) => r.token),
          data: sharedData,
          android: {
            priority: "normal",
          },
          apns: {
            headers: {
              "apns-push-type": "background",
              "apns-priority": "5",
            },
            payload: {
              aps: {
                contentAvailable: true,
              },
            },
          },
        }
      : undefined;

  return {
    alertMessage,
    alertRecipients,
    silentMessage,
    silentRecipients,
  };
}

export function findStaleDevices(
  sentDevices: RecipientDevice[],
  responses: Array<{ success: boolean; error?: { code?: string } }>
): RecipientDevice[] {
  const stale: RecipientDevice[] = [];
  for (let i = 0; i < responses.length && i < sentDevices.length; i += 1) {
    const code = responses[i]?.error?.code;
    if (!responses[i]?.success && code && STALE_TOKEN_ERROR_CODES.has(code)) {
      stale.push(sentDevices[i]);
    }
  }
  return stale;
}
