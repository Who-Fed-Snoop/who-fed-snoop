# 🚀 Who Fed Snoop? — Productization Gap Analysis & Roadmap

> **Purpose:** Comprehensive engineering, security, UX, and business audit of the `who-fed-snoop` codebase as-is (`v0.5.1+6`), paired with a validated roadmap to ship daily **Keni & Ashley dogfood upgrades** first and then productize **Who Fed Snoop?** for a free **v1.0** public release across **Android, native iOS, and Web (`whofedsnoop.com`)** while preserving its **2-Second Rule**, **Neo-Brutalist Snoop Mascot identity**, and **near-\$0/month cloud cost guardrails**.
>
> **Validated Roadmap Order (2026-12-12):** **Track 1: Keni & Ashley Dogfood Sprints 0–3** → **Track 2: Free v1.0 Public Launch (`Phase 0` → `Phase 2` → `Phase 3`)** → **Track 3: Post-Launch Monetization & Expansion (`Phase 4` / `v1.1+`)**.
>
> **Companion Docs:**
> - [Original Project Vision, Product & Business Plan](./PROJECT_VISION_AND_PLAN.md)
> - [UI Design Direction & Architectural Decisions](./DESIGN_DIRECTION_AND_DECISIONS.md) *(synced to `v0.5.1+6` + `Sprint 0` visual spec)*
> - [Dogfood Feedback & Bug Log (`FB-###`)](./FEEDBACK_LOG.md)

---

## 1. Alignment with Project Vision & Design Guardrails

Every recommendation in this roadmap is anchored to the non-negotiable decisions established in [`PROJECT_VISION_AND_PLAN.md`](./PROJECT_VISION_AND_PLAN.md) and [`DESIGN_DIRECTION_AND_DECISIONS.md`](./DESIGN_DIRECTION_AND_DECISIONS.md):

1. **"Personal & Family First, Commercial-Ready Second":** Keni, Ashley, and Snoop's live household (`household_snoop_01`) must continue working with zero disruption while isolating new public installs into their own households. *(Note: No physical NFC kibble-bin stickers have been programmed or used yet, so we do **not** need backwards compatibility for legacy `https://whofedsnoop.com/tap/{householdId}` NFC tags.)*
2. **"Snoop as Mascot" Brand Identity:** Keep **Who Fed Snoop?** as the memorable, character-led brand name on `whofedsnoop.com` and the app stores. Snoop remains the brand mascot face of the app, while each household personalizes their own pet's name, pet archetype (`Phase 0`), optional traits/weight, and member names inside **Pack HQ**.
3. **Preserve Elevated Neo-Brutalist Comic-Storybook UI:** Retain centralized `AppTheme` / semantic Light & Warm-Charcoal Dark `ThemeExtension<SnoopPalette>` tokens ([`lib/ui/core/app_theme.dart`](../lib/ui/core/app_theme.dart)), bundled offline-safe `Fredoka` + `Plus Jakarta Sans` typography, lightweight transparent die-cut comic sticker WebP/PNG art (warm-cream outline + tinted halo for Dark Mode contrast, evolving from the `v0.5.1` vector `CustomPaint` in [`snoop_mascot.dart`](../lib/ui/core/snoop_mascot.dart) and [`snoop_cartoon_painter.dart`](../lib/ui/core/snoop_cartoon_painter.dart)), `ComicPressable` 3D button physics + `HapticFeedback`, finite `pumpAndSettle()`-safe transitions, native-scale `ComicSpeechBubble` ([`comic_speech_bubble.dart`](../lib/ui/core/comic_speech_bubble.dart)) outside `FittedBox`, `isCompactHeight` (`< 680`), `Wrap`-first `360px` layouts, and a centered `~520px` Web column.
4. **Zero-Subscription, Lightweight Side-Income Model (Post-Launch `v1.1+`):** Launch **v1.0** completely free to validate adoption, then turn on the three-pronged zero-subscription monetization model in **Phase 4**:
   - **100% Free Core App + "Buy Snoop a Treat" Tip Jar (\$1 – \$5)**
   - **One-Time "Pro Household" Lifetime Unlock (\$2.99 – \$4.99 once per household, flips `isPro = true`)**
   - **Physical + Digital Bundle: "The Snoop Tap Tag" (\$10 – \$15 waterproof NTAG213 sticker/magnet)**
5. **Strict Cloud Cost Guardrails (Scale-to-Zero Firebase Blaze):** Because a one-time Lifetime Pro model has no recurring MRR to absorb fixed \$15–\$25/month SaaS floors, keep **Firebase Blaze** effectively at `$0/mo` for personal/early usage (`~$6–$10/mo` at 10,000 daily active households) by enforcing single-document default streaming (`households/{id}` = 1 read per state change), lazy history loading, deferred Anonymous Auth + auto-cleanup, local-first zero-scan reminder scheduling, `{ minInstances: 0, maxInstances: 5 }` Functions, Artifact Registry image pruning, GCP budget alerts, and optional Cloudflare static CDN shielding.

---

## 2. Executive Summary: Top 4 Production Blockers Today

Before sharing `whofedsnoop.com` publicly or submitting to Google Play / Apple App Store, four P0 issues in the current `v0.5.1+6` codebase must be resolved:

1. **50-Visitor Auto-Join Timebomb ([`lib/main.dart`](../lib/main.dart), [`firestore_household_repository.dart`](../lib/data/repositories/firestore_household_repository.dart)) → `Phase 0`:**
   - On every launch, `main.dart` signs the visitor in via Anonymous Auth, passes `savedMemberName` into `ensureDefaultHousehold`, and points `FeederViewModel` at `household_snoop_01` (defaulting `initialMemberName` to `'Keni'` when unbound).
   - Every stranger who opens `whofedsnoop.com` or the APK and selects a Scoop Holder name (or taps to feed) reads and writes into Keni & Ashley's live `households/household_snoop_01` document.
   - Once `household_snoop_01.members` reaches 50 UIDs, `firestore.rules` (`data.members.size() <= 50`) rejects the 51st visitor with `PERMISSION_DENIED`. Meanwhile, the `try { ... } on Object` catch-all in `main.dart` **silently drops offline/init failures into the ephemeral `InMemoryHouseholdRepository`** with zero warning that logs vanish on reload.
2. **Client Push Notifications Unwired + `/tap` Notification Deep-Link Bug ([`pubspec.yaml`](../pubspec.yaml), [`functions/src/index.ts`](../functions/src/index.ts)) → `Dogfood Sprint 1`:**
   - Cloud Functions (`onMealLogged`, `onTreatLogged`) dispatch FCM multicast messages, but **`firebase_messaging` is not installed in `pubspec.yaml`**, `AndroidManifest.xml` lacks `POST_NOTIFICATIONS` and the `snoop_feedings_high` channel, and clients always write `'fcmToken': null`. `collectRecipientTokens()` therefore returns `[]` for every event in production.
   - Furthermore, `onMealLogged` in `functions/src/index.ts` sets `deepLink: "https://whofedsnoop.com/tap/${householdId}"`. Tapping a partner's *"Snoop is fed!"* notification routes to the **auto-feed endpoint**, which can accidentally log the *next* meal if tapped after a window transition.
3. **Global Household Read Leak & Unprotected Self-Join ([`firestore.rules`](../firestore.rules)) → `Phase 0` *(Emulator tests pulled up to `Dogfood Sprint 1`)*:**
   - `match /households/{householdId}` currently sets `allow read: if isAuthenticated();`. Because Anonymous Auth grants `request.auth != null` to anyone automatically, any client can `list` all documents in `/households`, read every family's `joinCode`, member names, and `fcmToken`s, call `update` via `isValidMemberJoinUpdate()` to add their UID to `members`, and then **delete all historical `feedings` and `treats`** (`allow delete: if isHouseholdMember(householdId)`).
4. **Broken `.well-known` Hosting Deploy & Debug Release Signing ([`firebase.json`](../firebase.json), [`web/.well-known/assetlinks.json`](../web/.well-known/assetlinks.json), [`android/app/build.gradle.kts`](../android/app/build.gradle.kts)) → `Dogfood Sprint 2`:**
   - `firebase.json` includes `"**/.*"` inside `hosting.ignore`, which **excludes `build/web/.well-known/assetlinks.json` during `firebase deploy --only hosting`** (causing `/.well-known/assetlinks.json` to fall through to the `** -> /index.html` SPA rewrite).
   - `web/.well-known/assetlinks.json` still contains `"REPLACE_WITH_PLAY_APP_SIGNING_SHA256_FINGERPRINT"`, and `android/app/build.gradle.kts` signs `release` builds with `signingConfigs.getByName("debug")`.

---

## 3. Comprehensive Gap Audit (As-Is `v0.5.1+6` Codebase)

> **Recently Shipped (`v0.4.0 – v0.5.1+6`, Nov 2026):**
> - `[FB-001]` Added `shared_preferences` + [`ScoopHolderStore`](../lib/data/services/scoop_holder_store.dart) so device-bound `memberName` & `memberUid` persist across cold starts, Home Widget launches, and `/tap` links, plus a one-time *"Who holds this phone?"* prompt (`ScoopHolderPromptDialog`) and Pack HQ Scoop Holder switching.
> - `[FB-002]` Shipped compact `2×1` responsive sizing (`COMPACT` / `MEDIUM` / `WIDE` tiers in [`WidgetContentFormatter.kt`](../android/app/src/main/kotlin/com/whofedsnoop/who_fed_snoop/WidgetContentFormatter.kt)) and OS Dark Theme support (`values-night` / `drawable-night` + API 31+ `RemoteViews.setColor`).
> - `[FB-003]` Shipped native Kotlin single-doc Firestore sync (`WidgetFirestoreSync`), `MealWindowResolver` rollover, `AlarmManager` window-cutoff alarm (`WidgetAlarmScheduler`), and reboot re-arming (`WidgetBootReceiver`).
> - `[FB-005]` Modularized monolithic domain, repository, ViewModel, UI, and test files into focused ~100–395L modules (`FeederViewModel` facade + coordinators, shared [`HouseholdStatePolicy`](../lib/data/repositories/household_state_policy.dart) + `FirestoreHouseholdMapper`, sliced `test/` suites + `test/helpers/`).
> - `[FB-006]` Hardened Firestore treat payload serialization/pruning (`a13710e`) and shipped app-wide visible error banners, floating snackbars, inline modal errors, and empty-state retry UX (`846b9c0`).

The remaining open gaps across the codebase are tracked below:

### 3.1 Multi-Tenancy, Onboarding & Local Persistence
| Gap | Codebase Location | Impact & Detail |
| :--- | :--- | :--- |
| **Hardcoded Snoop bootstrap** | [`lib/main.dart`](../lib/main.dart), [`firestore_household_repository.dart`](../lib/data/repositories/firestore_household_repository.dart) | Auto-connects every anonymous visitor to `household_snoop_01` (defaulting `initialMemberName` to `'Keni'` when unbound). Needs clean first-run onboarding (`Phase 0`) while preserving `household_snoop_01` solely for Keni & Ashley. |
| **Partial local device persistence** (`[FB-001]` follow-up) | [`scoop_holder_store.dart`](../lib/data/services/scoop_holder_store.dart), [`feeder_view_model.dart`](../lib/ui/features/feeder/view_models/feeder_view_model.dart) | `ScoopHolderStore` persists device-bound `memberName` & `memberUid`, but **`activeHouseholdId` and `knownHouseholdIds` are still not persisted**—refreshing Web or cold-restarting always resets the active household back to `'household_snoop_01'`. |
| **Hardcoded Snoop/Keni/Ashley copy on non-Snoop households** | [`feeder_view.dart`](../lib/ui/features/feeder/views/feeder_view.dart), [`snoop_mascot.dart`](../lib/ui/core/snoop_mascot.dart), [`onboarding_sheet.dart`](../lib/ui/features/onboarding/views/onboarding_sheet.dart) | Every household sees `'90 lb Black Labradoodle • Official Belly Tracker'`, `SnoopTraitBadges` (`90 lb Black Labradoodle`), collar tag `'${petName} • 90 LB'`, speech bubble `'89.9 lbs'`, `Keni` / `Ashley` Scoop Holder `ChoiceChip`s, and the `'SNOOP-CAM • ANDROID HOME WIDGET PREVIEW'` card even on Web/iOS. |
| **High-collision 2-digit join codes** | [`household_state_policy.dart`](../lib/data/repositories/household_state_policy.dart) (`generateJoinCode`), [`firestore_household_repository.dart`](../lib/data/repositories/firestore_household_repository.dart) | Generates `4 pet letters + 10..99` (only **90 combinations per pet name**) with zero uniqueness check. Common dog names (`LUNA`, `BELLA`, `MAXI`, `MILO`) collide almost immediately, and `.limit(1)` joins the wrong family's dog. |
| **Silent demo fallback on init error** | [`lib/main.dart`](../lib/main.dart) (`on Object`) | Any network/Firebase init error silently swaps in `InMemoryHouseholdRepository`, leading users to think their meal logs synced to their partner when nothing was saved. |

### 3.2 Security, Authentication & Sitter Access Control
| Gap | Codebase Location | Impact & Detail |
| :--- | :--- | :--- |
| **Public household enumeration** | [`firestore.rules`](../firestore.rules) (`allow read: if isAuthenticated()`) | Allows scraping all households, join codes, member names, and push tokens with a single anonymous `getDocs(collection(db, 'households'))` query. |
| **Unverified member self-injection & history wipe** | [`firestore.rules`](../firestore.rules) (`isValidMemberJoinUpdate`) | Any authenticated UID knowing a `householdId` can add itself to `members` without proving knowledge of a secret code, gaining full permission to edit schedules/petName and delete `feedings`/`treats`. |
| **Permanent full-privilege Dog Sitter link** | [`onboarding_sheet.dart`](../lib/ui/features/onboarding/views/onboarding_sheet.dart), [`feeder_view_model.dart`](../lib/ui/features/feeder/view_models/feeder_view_model.dart) | `/s/{joinCode}` reuses the household's permanent `joinCode` and permanently adds `'Dog Sitter'` as a full member in `household.members`—no expiration, no 1-tap revocation after a trip, no read-only feeding/care notes, and full delete/settings access. |
| **Anonymous-only identity (no recovery or deletion)** | [`firebase.json`](../firebase.json), [`lib/main.dart`](../lib/main.dart) | Reinstalling the app, getting a new phone, or clearing Safari/Chrome storage permanently orphans the user's UID (leaving ghost entries in `household.members`). Also lacks **Account & Data Deletion**, mandated under App Store Review Guideline 5.1.1(v) and Play Store policy. *(Account linking + deletion pulled up into `Phase 0`.)* |
| **Missing Firebase App Check** | Flutter client & Firebase console | Without Play Integrity, Apple App Attest / DeviceCheck, and reCAPTCHA Enterprise, bots can mint anonymous UIDs and exhaust Firestore/Functions quotas. |

### 3.3 Push Notifications, Cloud Cost & Backend Triggers
| Gap | Codebase Location | Impact & Detail |
| :--- | :--- | :--- |
| **Spark vs. Blaze deployment & spend-cap gap** | [`PROJECT_VISION_AND_PLAN.md`](./PROJECT_VISION_AND_PLAN.md), [`functions/src/index.ts`](../functions/src/index.ts) | 2nd-Gen Cloud Functions (`onMealLogged`, `onTreatLogged`) require Firebase **Blaze** (pay-as-you-go), which has **no native hard spend cap**. Needs `{ minInstances: 0, maxInstances: 5, memory: "256MiB" }`, Artifact Registry image pruning (`<0.5 GiB` free cap), and `$1/$5` GCP budget alerts (`Dogfood Sprint 1`) + App Check & kill-switch alert (`Phase 3`) so Blaze stays at `$0.00/month` within free-tier quotas. |
| **Eager cold-start Anonymous Auth MAU bloat** | [`lib/main.dart`](../lib/main.dart) (`signInAnonymously`) | `main.dart` calls `signInAnonymously()` unconditionally on every cold start—including web crawlers, iMessage/Slack link previews, and casual Demo Mode visitors on `whofedsnoop.com`—risking Identity Platform's 50,000 free MAU ceiling (`$0.0055/MAU` overage) unless auth is deferred until pack creation/join and Anonymous Auto-Cleanup is enabled (`Phase 0`). |
| **FCM client missing + single-token schema + treat push noise** | [`pubspec.yaml`](../pubspec.yaml), [`household.dart`](../lib/domain/models/household.dart), [`functions/src/index.ts`](../functions/src/index.ts) | `fcmToken` is a single nullable string per UID (breaks multi-device users and exposes tokens inside the main household doc), APNs headers are missing for iOS, dead tokens (`registration-token-not-registered`) are never pruned, and `onTreatLogged` currently fires a high-priority push on every treat rather than defaulting to silent/low-priority or an optional toggle (`Dogfood Sprint 1`). |
| **10-Second Undo vs. Instant Push race** | [`functions/src/index.ts`](../functions/src/index.ts) | `onMealLogged` fires immediately on `onDocumentCreated`. If Keni bumps the button and taps **UNDO** 3 seconds later, Ashley already received *"🐾 Snoop is fed!"* and may skip feeding Snoop for real. Needs `onDocumentDeleted` collapse/retraction push (`tag` / `apns-collapse-id`) (`Dogfood Sprint 1`). |
| **History stream read limit drift** | [`firestore_household_repository.dart`](../lib/data/repositories/firestore_household_repository.dart) vs. [`PROJECT_VISION_AND_PLAN.md`](./PROJECT_VISION_AND_PLAN.md) | Vision doc specifies lazy history loading, while repository streams `limit = 50` feedings + `limit = 50` treats (**up to 100 reads** per history expansion). Lowering default limit to `20` protects free-tier reads (`Dogfood Sprint 1`). |
| **Viral Flutter Web Hosting bandwidth exposure** | [`firebase.json`](../firebase.json) (`hosting`) | Even with zero raster assets (`CustomPaint` mascot), Flutter Web's CanvasKit/Wasm bundle (~2–3 MB) against Firebase Hosting's `360 MB/day` (~10.8 GB/mo) free transfer tier (`$0.15/GB` overage) can incur egress charges during a viral social spike unless fronted by Cloudflare CDN / Cloudflare Pages (`Phase 3`). |

### 3.4 Native Platforms (iOS, Android, NFC & Web)
| Gap | Codebase Location | Impact & Detail |
| :--- | :--- | :--- |
| **Instant background FCM push trigger for Home Widget** (`[FB-003]` remaining slice) | [`WhoFedSnoopWidgetProvider.kt`](../android/app/src/main/kotlin/com/whofedsnoop/who_fed_snoop/WhoFedSnoopWidgetProvider.kt) | Native Kotlin Firestore sync (`WidgetFirestoreSync`) and window-cutoff alarm (`WidgetAlarmScheduler`) shipped in `v0.4.0`, but real-time updates when your partner feeds/undoes while your app is closed still wait on the OS widget tick until wired to background FCM data pushes (`Dogfood Sprint 1`). |
| **Missing `ios/` target & ecosystem** | Repo root, [`firebase_options.dart`](../lib/firebase_options.dart) | No `ios/` directory (`macos/` exists, `ios/` does not). Couples very frequently mix iPhone + Android; **v1.0** public launch requires native iOS build target, APNs, Universal Links (`apple-app-site-association`), iOS WidgetKit (Home + Lock Screen), Sign in with Apple, and CoreNFC support (`Phase 2`). |
| **High-friction third-party NFC setup & raw-ID `/tap` URLs** | [`README.md`](../README.md) (§2), [`deep_link_route.dart`](../lib/domain/models/deep_link_route.dart), [`WidgetContentFormatter.kt`](../android/app/src/main/kotlin/com/whofedsnoop/who_fed_snoop/WidgetContentFormatter.kt) | Users currently must install *NFC Tools* (Wakdev) and manually write `/tap/{householdId}` (which exposes raw `householdId` and cannot be rotated), and `WidgetContentFormatter.kt` also routes the Android Home Widget `Feed` button via `/tap/$householdId`. Since no physical stickers exist yet, replace `/tap` cleanly with unified `/t/{tagToken}` + an in-app sticker writer and switch the widget button to an explicit local `Intent` (`Dogfood Sprint 2`). |
| **Offline `runTransaction` failure in low-signal pantries** (`[FB-006]` follow-up) | [`firestore_household_repository.dart`](../lib/data/repositories/firestore_household_repository.dart) (`logFeeding`, `logTreat`) | `[FB-006]` fixed treat payload edge cases and error UX; however, `runTransaction` requires live connectivity and **fails offline**, whereas deterministic `WriteBatch` writes queue cleanly in Firestore's offline cache during basement/garage pantry NFC taps (`Dogfood Sprint 1`). |
| **Device-local timezone skew** | [`meal_window.dart`](../lib/domain/models/meal_window.dart) (`ActiveMealWindow.forTime`) | Uses `now.toLocal()` on each phone instead of an explicit household IANA timezone (`household.timezone`). A traveling partner in a different timezone sees shifted window cutoffs and can log under the wrong `windowDate` / `windowId` (`Phase 3`). |
| **Boilerplate Web PWA & social metadata** | [`web/index.html`](../web/index.html), [`web/manifest.json`](../web/manifest.json) | Still uses `"who_fed_snoop"`, `"A new Flutter project."`, and `#0175C2` instead of brand metadata, `#FAF8F5` cream theme colors, and OpenGraph preview cards for `/join/{CODE}` and `/s/{TOKEN}` iMessage/SMS shares (`Phase 3`). |

### 3.5 Visual Craft, In-App Dark Mode, Typography & Brand Art
| Gap | Codebase Location | Impact & Detail |
| :--- | :--- | :--- |
| **Light-only hardcoded `AppTheme` vs. `FB-002` Dark widget** | [`app_theme.dart`](../lib/ui/core/app_theme.dart), UI widgets | Android Home Widget already supports Warm Charcoal Dark Mode (`values-night/colors.xml`), whereas the Flutter app itself is Light-only with static color constants. Needs semantic `ThemeExtension<SnoopPalette>` (Light + Warm Charcoal Dark + persisted `System / Light / Dark` Pack HQ toggle) (`Dogfood Sprint 0`). |
| **Bare OS system typography** | [`pubspec.yaml`](../pubspec.yaml), [`app_theme.dart`](../lib/ui/core/app_theme.dart) | Uses default Roboto / SF Pro everywhere instead of expressive comic-storybook display + crisp body fonts. Needs bundled offline-safe `Fredoka` + `Plus Jakarta Sans` in `assets/fonts/` (`Dogfood Sprint 0`). |
| **Placeholder launcher icons/splash & 2-state black-dog `CustomPaint`** | [`web/`](../web/), [`android/app/src/main/res/`](../android/app/src/main/res/), [`snoop_mascot.dart`](../lib/ui/core/snoop_mascot.dart) | Uses boilerplate Flutter launcher/favicon assets and a 2-state jet-black vector drawing (`#1E1B18`) that lacks rich mood variety and loses silhouette contrast on `#1C1917` Dark Mode surfaces. Needs 6-mood die-cut Snoop sticker art (warm-cream vinyl outline + tinted halo), real App Icon & Splash (`Dogfood Sprint 0`), plus matching Comic Pet Archetypes in `Phase 0`. |
| **Zero haptics, press physics, celebrations, rotating quotes, or branded loader** | [`feeder_view.dart`](../lib/ui/features/feeder/views/feeder_view.dart), [`hero_status_and_feed_card.dart`](../lib/ui/features/feeder/widgets/hero_status_and_feed_card.dart) | Buttons lack tactile 3D press-down physics and `HapticFeedback`, logs have no finite celebration pop, Snoop only rotates two static quotes, and initial loading shows a bare `CircularProgressIndicator` (`Dogfood Sprint 0`). |
| **Main-screen clutter (`SnoopTraitBadges` / `SNOOP-CAM`) & full-width Web stretch** | [`feeder_view.dart`](../lib/ui/features/feeder/views/feeder_view.dart), [`onboarding_sheet.dart`](../lib/ui/features/onboarding/views/onboarding_sheet.dart) | Decorative `SnoopTraitBadges` pushes the Hero CTA down on small phones, `SNOOP-CAM` occupies the main feed even with real widgets, and Web stretches full-width on wide monitors. Move secondary cards to Pack HQ, add a compact meal-dots strip inside the Hero Card, and center Desktop/Web in a `~520px` column (`Dogfood Sprint 0`). |

### 3.6 Quality Gates, Release Channels & Monetization Wiring
| Gap | Codebase Location | Impact & Detail |
| :--- | :--- | :--- |
| **Inactive GitHub Actions workflow & 0 backend tests** | [`scripts/github-ci-workflow.yml`](../scripts/github-ci-workflow.yml), `test/` | CI YAML sits in `scripts/` instead of `.github/workflows/ci.yml`, so GitHub Actions does not execute it. Zero Firebase Emulator tests exist for `firestore.rules`, `FirestoreHouseholdRepository`, or `functions/` *(pulled up to `Dogfood Sprint 1`, now active)*. |
| **Missing store release tracks & 14-day Play Closed Testing gate** | [`DEVELOPMENT_LOOP.md`](./DEVELOPMENT_LOOP.md), Play Console / App Store Connect | Currently relies on sideloaded GitHub Release APKs with no Play Internal/Closed/Production (staged rollout), TestFlight Internal/External/App Store (7-day Phased Release), or Firebase Hosting Preview Channel flow; Personal Play accounts require ≥12 testers opted in for 14 consecutive days on Closed Testing before Production unlocks (`Phase 0` → `Phase 2` → `Phase 3`). |
| **Permanent App ID mismatch & missing Play App Signing SHA-256** | [`android/app/build.gradle.kts`](../android/app/build.gradle.kts), [`web/.well-known/assetlinks.json`](../web/.well-known/assetlinks.json) | Android uses `com.whofedsnoop.who_fed_snoop` (underscores are forbidden on iOS, where Phase 2 proposes `com.whofedsnoop.app`), and `assetlinks.json` only trusts the local upload keystore SHA-256—without standardizing both platforms on `com.whofedsnoop.app` and adding Google's **Play App Signing** certificate SHA-256 to `assetlinks.json`, Firebase Auth, and App Check, App Links, NFC `/t/` stickers, and Google Sign-In silently break on Play builds (`Phase 0`). |
| **No local release automation, symbolication, or rollout version guard** | [`pubspec.yaml`](../pubspec.yaml), [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) | Missing Bundler-managed Fastlane (`supply` + `pilot`) for local-first uploads, monotonic AAB `X.Y.Z+N` versioning, automated Crashlytics R8 `mapping.txt` & iOS dSYM symbol uploads, N-1 backwards-compatible backend rules on the single `who-fed-snoop` Firebase project, and `$0` Firebase Remote Config `min_supported_build` / maintenance banner gating (`Phase 0` → `Phase 3`). |
| **`isPro` & monetization unwired** | [`household.dart`](../lib/domain/models/household.dart), [`firestore.rules`](../firestore.rules) | `isPro` exists on `Household` and is write-protected in `firestore.rules`, while Tip Jar, `$3.99` Lifetime Pro IAP, and Snoop Tap Tag checkout are deferred until post-launch `Phase 4`. *(Note: [`DESIGN_DIRECTION_AND_DECISIONS.md`](./DESIGN_DIRECTION_AND_DECISIONS.md) is synced to `v0.5.1+6` + `Sprint 0`.)* |

---

## 4. Phased Productization Roadmap (Validated Execution Order)

```mermaid
flowchart LR
    DS0["Dogfood Sprint 0: Design System, Dark Mode, Typography & Snoop Art Pack"]
    DS1["Dogfood Sprint 1: Live Android FCM Push, Undo, Offline Sync & CI/Emulator Tests"]
    DS2["Dogfood Sprint 2: Release Signing, App Links & Unified /t/tagToken NFC + In-App Writer"]
    DS3["Dogfood Sprint 3: Local-First Smart Missed-Meal Reminders"]
    P0["Phase 0: Multi-Tenancy, Security Lockdown, Play Internal + Closed Beta (12x14d) & Pet Archetypes"]
    P2["Phase 2: Native iOS Parity (WidgetKit, CoreNFC, AASA), TestFlight & Web Push"]
    P3["Phase 3: Timezones, App Check, Remote Config Gate & Simultaneous Staged v1.0 Launch"]
    P4["Phase 4 (v1.1+): Lifetime Pro ($3.99), Tip Jar, Tap Tag, Multi-Pet/Meds, Watch/Voice & FB-004"]

    DS0 --> DS1 --> DS2 --> DS3 --> P0 --> P2 --> P3 --> P4
```

---

### Track 1: Keni & Ashley Dogfood Sprints (`household_snoop_01` — Execute First)

> **Dogfood Fast-Lane (`docs/FEEDBACK_LOG.md`):** Ongoing bugs and papercuts from Keni & Ashley's daily use continue to flow through [`docs/FEEDBACK_LOG.md`](./FEEDBACK_LOG.md) (`FB-###`) alongside these four focused sprints. (`FB-001`, `FB-002`, `FB-003`, `FB-005`, and `FB-006` are all Shipped & Verified.)

#### Dogfood Sprint 0 — Design System, Warm Charcoal Dark Mode, Typography & Snoop Die-Cut Art Pack
**Goal:** Establish the elevated Neo-Brutalist Comic-Storybook visual system, Warm Charcoal Dark Mode, bundled typography, tactile micro-interactions, decluttered 2-Second layout, and Snoop die-cut sticker art + launcher branding FIRST so every subsequent sprint (`Sprints 1–3`, `Phase 0`, `Phase 2`) builds directly on the final look & feel with zero rework.

1. **Semantic `ThemeExtension<SnoopPalette>` & Warm Charcoal Dark Mode:**
   - Refactor hardcoded static `AppTheme` colors in [`lib/ui/core/app_theme.dart`](../lib/ui/core/app_theme.dart) into `SnoopPalette.light` (Warm Cream `#FAF8F5`) and `SnoopPalette.dark` (`#161412` canvas / `#26221F` cards / `#0C0A09` offset shadows + subtle dark Amber/Emerald hero tints matching `FB-002`'s [`values-night/colors.xml`](../android/app/src/main/res/values-night/colors.xml)).
   - Default `MaterialApp` to `ThemeMode.system` and add a persisted **`System / Light / Dark`** theme selector in Pack HQ.
2. **Bundled Offline-Safe Typography (`Fredoka` + `Plus Jakarta Sans`):**
   - Bundle **`Fredoka`** (display, headlines, hero CTA, meal badges, Pack HQ headers) and **`Plus Jakarta Sans`** (body, timestamps, Belly Log, settings) in `assets/fonts/` via [`pubspec.yaml`](../pubspec.yaml) for `0ms` offline load and deterministic widget tests.
3. **Tactile Physics, Haptics, Finite Celebrations & Branded Loader *(No Sound)*:**
   - Add `ComicPressable` 3D button press-down physics (button translates down + hard shadow collapses) paired with `HapticFeedback` on 1-tap feed, quick treats, undo, and toggles.
   - Add a finite `pumpAndSettle()`-safe celebration (quick comic sparkle/paw burst + mascot bounce) on meal/treat logs, rotating contextual Snoop speech-bubble quotes (meal window, time of day / late-night continuation, Chonk Alert, bonus meal, Undo), and a branded Neo-Brutalist Snoop loading card replacing `CircularProgressIndicator`.
4. **Decluttered 2-Second Main Screen & Centered `~520px` Web Column:**
   - Place [`HeroStatusAndFeedCard`](../lib/ui/features/feeder/widgets/hero_status_and_feed_card.dart) directly at the top of [`FeederView`](../lib/ui/features/feeder/views/feeder_view.dart) with a compact **today's meal-dots strip** (`🥣 Breakfast ✅ • 🍖 Dinner ⏳`).
   - Move `SnoopTraitBadges` and [`HomeWidgetPreviewCard`](../lib/ui/features/feeder/widgets/home_widget_preview_card.dart) (`SNOOP-CAM`) out of the main scroll feed and into **Pack HQ** ([`OnboardingSheet`](../lib/ui/features/onboarding/views/onboarding_sheet.dart)).
   - Center wide Desktop/Web/Tablet viewports (`> 560px`) in a `~520px` max-width storybook column.
5. **Die-Cut Snoop Comic Art Pack + Real App Icon & Splash:**
   - Produce lightweight transparent WebP/PNG **Die-Cut Comic Sticker** illustrations (crisp warm-cream vinyl outer outline + tinted Amber/Emerald comic halo so jet-black Snoop pops cleanly on both Light and Dark themes and doubles directly as physical vinyl Snoop Tap Tag art) across **6 Snoop moods**: *Dramatic Starving*, *Food-Coma Happy*, *Chonk Alert*, *Late-Night Sleepy*, *NFC Boop*, and *Pack HQ Wave*.
   - Ship matching Snoop **App Launcher Icons** (Android adaptive + Web `favicon.png` / PWA icons + future iOS), **Branded Splash Screen**, and circular **Snoop Tap Tag** sticker artwork.

**Sprint 0 Exit Criteria:**
- App renders crisply in both Light Cream and Warm Charcoal Dark Mode (`System / Light / Dark`), displays bundled `Fredoka` + `Plus Jakarta Sans` typography, shows Snoop's die-cut mood art + meal-dots Hero Card above the fold on `360×800` and centered `~520px` on Web, passes `./scripts/verify.sh` (`pumpAndSettle()` deterministic with zero `RenderFlex` overflows), and launches with real Snoop app icon & splash screen.

---

#### Dogfood Sprint 1 — Live Android FCM Push, Undo Retraction, Background Widget Sync, Offline Pantry Sync & CI/Emulator Gates
**Goal:** Give Keni & Ashley real `<2s` Android push notifications, safe Undo retraction, instant background Home Widget refresh, offline meal writes, and automated Emulator/CI safety nets on every rule and function change.

1. **Upgrade `who-fed-snoop` to Firebase Blaze with Cost Armor:**
   - Enable Blaze billing with `$1` and `$5` GCP budget alerts.
   - Configure all 2nd-gen Cloud Functions (`functions/src/index.ts`) with `{ minInstances: 0, maxInstances: 5, memory: "256MiB" }` and set an **Artifact Registry cleanup policy** retaining only the latest `2` container revisions per function so storage stays permanently under the `0.5 GiB` free cap.
2. **Wire Android FCM Push & Multi-Device `devices/` Subcollection:**
   - Add `firebase_messaging` in `pubspec.yaml`, request `POST_NOTIFICATIONS`, and configure the `snoop_feedings_high` Android notification channel.
   - Store per-device push tokens in a private subcollection (`households/{id}/devices/{installationId}`) with `{ uid, token, platform, updatedAt }` so multi-device households work cleanly without leaking tokens on the main `households/{id}` doc or requiring later schema migration. *(Defer Web Push to `Phase 2`.)*
3. **Fix `/tap` Push Deep-Link Bug, Add Undo Retraction & Calm Treat Alerts:**
   - Change `onMealLogged`'s `deepLink` in `functions/src/index.ts` from `/tap/${householdId}` to safe view-only `https://whofedsnoop.com/h/${householdId}`.
   - Add `onMealDeleted` (`onDocumentDeleted("households/{householdId}/feedings/{feedingId}")`) using deterministic `tag: feedingId` (Android) and `apns-collapse-id: feedingId` (iOS) so tapping **UNDO** within 10s replaces *"Snoop is fed!"* with *"↩️ Undo: {actor} reverted {mealLabel} — {petName} still needs to eat!"*.
   - Default `onTreatLogged` notifications to silent/low-priority (or an optional toggle) so rapid training treats don't spam phones; include APNs payload scaffolding and prune stale `messaging/registration-token-not-registered` tokens.
4. **Instant Background Widget Sync & Offline Pantry Writes:**
   - Wire `FirebaseMessaging.onBackgroundMessage` (background/data-only FCM payload) to trigger `WhoFedSnoopWidgetProvider` refresh immediately when a partner feeds or undoes while the app is killed.
   - Refactor deterministic regular meal logging (`YYYY-MM-DD_windowId`) to support offline Firestore write queueing (offline-safe `WriteBatch` fallback when tapping in a zero-bar basement/pantry).
   - Tighten default `watchRecentFeedings` and `watchRecentTreats` limits from `50` to `20` (with `"Load More"`).
5. **Activate GitHub Actions CI & Firebase Emulator Tests *(Pulled Up from `Phase 3`)*:**
   - Move [`scripts/github-ci-workflow.yml`](../scripts/github-ci-workflow.yml) to `.github/workflows/ci.yml` covering `dart format`, `flutter analyze --fatal-infos`, widget/unit tests, Web release build, and `functions` TypeScript compilation + tests.
   - Add automated Firebase Local Emulator tests for [`firestore.rules`](../firestore.rules) (starting with `devices/` and current collection rules) and [`functions/src/index.ts`](../functions/src/index.ts) so every subsequent sprint (`Sprint 2` `nfcTags/`, `Phase 0` full rules lockdown) ships with rule regression coverage.

**Sprint 1 Exit Criteria:**
- Partner receives Android push + updated Home Widget within 2 seconds while app is killed; tapping Undo within 10s collapses/updates both notification and widget; Airplane-Mode meal tap syncs automatically on reconnect; `.github/workflows/ci.yml` and Emulator tests pass green.

> **Status (Live on `who-fed-snoop` — Pending Budget Alerts & 2-Phone Smoke Test):** Client FCM registration (`devices/`), Android channels + `FcmWidgetSyncReceiver`, `/h/{id}` deep link, `onMealLogged` + `onMealDeleted` + calm `onTreatLogged` (`nodejs24`, `minInstances: 0`, `maxInstances: 5`, `256MiB`), `FirestoreOfflineFeedingHelper`, `limit = 20` + `"Load More"`, `.github/workflows/ci.yml`, and Firestore Emulator rules tests are committed and deployed (`firestore` rules + indexes, `hosting`, and all 3 `functions` ACTIVE on `who-fed-snoop` with 1-day Artifact Registry cleanup enabled). Remaining manual check: configure `$1/$5` GCP billing budget alerts (and optionally keep-`2`-versions rule in `gcf-artifacts`) and run the 2-phone live push/Undo/offline smoke test.

---

#### Dogfood Sprint 2 — Permanent Release Signing, Verified App Links & Unified `/t/{tagToken}` NFC + In-App Writer
**Goal:** Make Android App Links open cleanly with zero browser chooser, establish permanent Play-ready release signing, and ship the real `/t/{tagToken}` NFC system with an in-app sticker writer (retiring `/tap/{householdId}` with zero throwaway work).

1. **Permanent Local Release Keystore Signing:**
   - Generate a release upload keystore locally and wire gitignored `android/key.properties` in [`android/app/build.gradle.kts`](../android/app/build.gradle.kts) *(one-time uninstall/reinstall on Keni & Ashley's phones → permanent SHA-256 for App Links and future Play Store uploads)*.
2. **Fix `.well-known` Hosting & Verify Android App Links:**
   - Update [`firebase.json`](../firebase.json) `hosting.ignore` (`!/.well-known/**`) and add `application/json` headers + rewrite exclusions for `/.well-known/*`.
   - Publish the permanent release SHA-256 fingerprint in [`web/.well-known/assetlinks.json`](../web/.well-known/assetlinks.json) so `whofedsnoop.com` links open natively with zero disambiguation dialog.
3. **Unified `/t/{tagToken}` Registry & Explicit Widget Action:**
   - Retire raw `/tap/{householdId}` URLs cleanly (no physical stickers exist yet, so zero legacy `/tap` shim is needed) and migrate [`WidgetContentFormatter.kt`](../android/app/src/main/kotlin/com/whofedsnoop/who_fed_snoop/WidgetContentFormatter.kt)'s 1-tap `Feed` button from `/tap/$householdId` to an explicit local Android `Intent` action.
   - Add `/nfcTags/{tagToken}` + Emulator-tested `firestore.rules` with strict access: claimed tags trigger tap-to-feed **only** for household members or active sitters; unclaimed tags prompt **"Link this Snoop Tap Tag to {petName}'s Kibble Bin?"**; non-members scanning someone else's claimed tag see a friendly non-leaking *"This sticker belongs to another pack"* notice.
4. **Built-In DIY Blank Sticker Writer (`nfc_manager`):**
   - Add a **"Program Blank NFC Sticker"** wizard inside Pack HQ using `nfc_manager` (`Ndef.write`) that mints and writes a household-bound `https://whofedsnoop.com/t/{TAG_TOKEN}` NDEF URI record in 1 tap—removing the third-party *NFC Tools* app dependency completely.

**Sprint 2 Exit Criteria:**
- Writing a blank NTAG213 sticker in Pack HQ and tapping an unlocked Android phone launches directly into the app (`autoVerify` verified, zero chooser), logs the active meal idempotently (even offline via Sprint 1 batch sync), and immediately pushes Ashley + refreshes her Home Widget.
- *(Status: Code, permanent local upload keystore + SHA-256 `assetlinks.json`, `.well-known` Hosting config, `/nfcTags/{tagToken}` rules + Emulator tests, explicit `ACTION_WIDGET_FEED` widget `Intent`, and in-app NFC sticker writer are complete and verified locally; pending Firebase deploy + 1-time phone reinstall & physical NTAG213 sticker test.)*

---

#### Dogfood Sprint 3 — Smart Missed-Meal Reminders *(Pulled Up from `Phase 4`)*
**Goal:** Catch forgotten meals automatically with zero cloud reads or backend cron infrastructure.

1. **Local-First Cutoff Schedule + Silent FCM Cancel (`0` Firestore reads, `0` Cloud Tasks):**
   - Add per-window cutoff reminder times in [`household_settings_sheet.dart`](../lib/ui/features/settings/views/household_settings_sheet.dart) (e.g., *"Remind us if Breakfast isn't logged by 9:30 AM"*, persisted cleanly in `schedule.reminders` within Firestore CEL bounds) with circular-span validation, smart defaults, and a local per-phone mute toggle in Pack HQ (`PackHqNotificationsCard`).
   - Schedule local Android notifications natively (`MealReminderScheduler` via `AlarmManager.setAndAllowWhileIdle` behind platform-agnostic Dart `MealReminderService`) for each enabled window cutoff.
   - Cancel active reminders / re-arm on 10s Undo automatically via Sprint 1's background FCM data push (`FcmWidgetSyncReceiver`, `0` Firestore reads, works even with `0` Home Widgets pinned).
   - Include an Android lock-screen **`[🥣 I Fed {petName}]`** notification action button (`MealReminderActionReceiver` with transaction + offline `WriteBatch` fallback + widget refresh) so missed-meal alerts can be resolved in 1 tap without unlocking/opening the app *(iOS `UNNotificationAction` wired in `Phase 2`)*.

**Sprint 3 Exit Criteria:**
- Unfed window fires a local reminder at cutoff with a working Android `[I Fed Snoop]` action button; when either partner logs the meal beforehand, the pending reminder cancels silently on the other phone with `0` extra Firestore reads.
- *(Status: Code, per-window reminder UI & validation, `firestore.rules` reminder fields + Emulator tests, native Android `MealReminderScheduler` / receivers + JVM tests, and 0-read FCM auto-cancel/Undo re-arm verified locally; pending `firestore:rules` deploy + final signed GitHub Release APK & live 2-phone smoke test.)*

---

### Track 2: Public v1.0 Launch (Free App — Android + Native iOS + Web)

> *Note on Original Phase 1 Redistribution:* Every item from the original Phase 1 plan is now slotted cleanly by execution dependency: **Android FCM Push, Undo Retraction, Background Widget Refresh & Offline Pantry Sync** moved up into **Dogfood Sprint 1**; **Optional Google/Apple Account Linking & Account Deletion** moved into **Phase 0**; and **Web Push (PWA)** moves into **Phase 2** alongside native iOS/APNs.

#### Release Channel & Delivery Architecture (Track 2 Standard)
- **Store Accounts:** Personal **Google Play Individual** (\$25 one-time; mandatory ≥12 testers × 14 consecutive days Closed Testing gate) + Personal **Apple Developer Program** (\$99/yr).
- **Canonical App ID:** Standardize both platforms on **`com.whofedsnoop.app`** before creating store listings (Android updates `applicationId` only while keeping internal Kotlin `namespace = "com.whofedsnoop.who_fed_snoop"`; iOS uses `CFBundleIdentifier = com.whofedsnoop.app`).
- **Channel Ladder:**
  - **Android:** `Play Internal` (Keni & Ashley dogfood; retires sideloaded GitHub Release APKs) → `Play Closed Testing` (≥12 testers × 14 consecutive days) → `Play Production` (`10% → 50% → 100%` staged rollout).
  - **iOS:** `TestFlight Internal` (team, instant / no review) → `TestFlight External` (Beta App Review + invite/public link) → `App Store Production` (`7-day Phased Release`).
  - **Web:** `Firebase Hosting Preview Channels` (`firebase hosting:channel:deploy`) → `whofedsnoop.com` Production.
- **Environment & Safety Rails:** Single `prod` Firebase project (`who-fed-snoop`) for v1.0 + Local Emulator Suite & CI + Hosting Preview Channels + strict **N-1 backwards-compatible** `firestore.rules` & Functions deploys + `$0` **Firebase Remote Config** (`min_supported_build` + optional maintenance banner).
- **Local-First Release Tooling, Versioning & Key Backup:** Local Mac **Fastlane** (`android/fastlane` via `supply` + `ios/fastlane` via `pilot`, managed with Bundler; Xcode automatic signing across iOS app + extensions) + `firebase` CLI, driven by monotonic `version: X.Y.Z+N` in [`pubspec.yaml`](../pubspec.yaml) (switching Android to `.aab` eliminates split-APK `1000 * ABI` `versionCode` inflation). **Zero signing secrets in GitHub** — [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) runs tests + unsigned build checks only. Promotion beyond Internal (`Closed`/`External`/`Production`) stays a manual click in Play Console / App Store Connect. Keep encrypted offline backups (password manager) of Android upload keystore, `android/key.properties`, Play Service Account JSON, Apple App Store Connect API Key (`.p8`), and APNs `.p8` key.

#### Phase 0 — Multi-Tenant Isolation, Security Lockdown, Sitter Passes & Account Backup
**Goal:** Make the app safe for arbitrary strangers to open without polluting `household_snoop_01` or exposing user data, preserve Keni & Ashley's live household untouched, and give users day-one account backup and deletion controls.

1. **Zero-Downtime Founder Protection, Deferred Anonymous Auth & Clean First-Run Onboarding:**
   - Remove `ensureDefaultHousehold` and hardcoded `'Keni'` fallback from [`lib/main.dart`](../lib/main.dart).
   - **Defer `signInAnonymously()` & Enable Auto-Cleanup:** Do not mint an Anonymous Auth UID on cold start when no persisted pack or deep link is present. Keep landing-page browsing and *"Try Snoop Demo Mode"* (`InMemoryHouseholdRepository`) 100% unauthenticated (`0` Auth MAUs for bots, link previews, and casual visitors), calling `signInAnonymously()` only when a user creates/joins a pack or opens `/join/{code}`, `/t/{tagToken}`, or `/s/{token}`. Enable **Firebase Auth Anonymous Account Auto-Cleanup** in the console.
   - Extend `shared_preferences` persistence ([`ScoopHolderStore`](../lib/data/services/scoop_holder_store.dart) / Pack store) to persist `activeHouseholdId` and `knownHouseholdIds` locally across app restarts, widget launches, NFC taps, and browser reloads.
   - Present first-time visitors (who did not arrive via `/join/{code}`, `/t/{tagToken}`, or `/s/{token}`) with a Neo-Brutalist **Welcome to Pack HQ** screen (*"Start My Dog's Pack"* vs. *"Join Partner's Pack"* + *"Try Snoop Demo Mode"*).
   - Preserve `household_snoop_01` (`isPro: true`) specifically for Keni & Ashley and purge any stray anonymous UIDs.
2. **Lock Down `firestore.rules` & Zero-Function Join Lookup:**
   - Restrict `/households/{householdId}` to `allow get: if isHouseholdMemberOrActiveSitter(householdId); allow list: if false;`.
   - Add a lightweight `/joinCodes/{code}` lookup collection (`{ householdId, createdAt }`) with `allow get: if isAuthenticated(); allow list: if false;` so joining by 6-character code stays `<200ms` and costs **1 Firestore read + 0 Cloud Function invocations**.
   - Require `joinCode` proof on member self-join updates (`request.resource.data.joinCode == resource.data.joinCode` paired with unguessable code lookup).
   - Upgrade `HouseholdStatePolicy.generateJoinCode` to unambiguous 6-char Crockford Base32 (`ABCDEFGHJKLMNPQRSTUVWXYZ23456789` — over **1 billion** combinations) verified atomically against `/joinCodes/{code}`.
   - Expand Emulator rules tests (from `Dogfood Sprint 1`) to verify the full multi-tenant security matrix.
3. **Scoped, Revocable Dog Sitter Passes (`/s/{sitterToken}`):**
   - Separate `sitterToken` (random 12-char URL-safe token with optional `expiresAt` and 1-tap **"Rotate / Revoke Pass"** button in Pack HQ) from the permanent `joinCode`.
   - Restrict sitters in `firestore.rules` so they can log meals/treats (including scanning the household's `/t/{tagToken}` sticker) and undo *their own* logs within 10 minutes, view pet care/portion notes, and **cannot** delete household history or modify schedules.
4. **Decouple Snoop Brand Mascot from Pet-Specific Copy + Comic Pet Archetypes:**
   - Keep **Who Fed Snoop?** / Snoop as the brand mascot, while adding optional `petSubtitle`, `weightLbs`, and `petAvatar` fields on `Household`:
     - Add a **Comic Pet Archetype Picker** (*Doodle [Snoop default]*, *Retriever / Lab*, *Corgi / Shiba*, *Frenchie / Pug*, *Cat*) in the same `#1C1917` die-cut comic sticker style (Hungry & Fed pairs) so other households can pick an avatar closer to their own pet.
     - When tracking Snoop (`household_snoop_01`), show the classic `'90 lb Black Labradoodle'` traits and `'90 LB'` collar tag; for other pets (e.g., *Bella*), show `${petName.toUpperCase()}` on the golden collar tag, weight-neutral comic quotes, and dynamic member chips from `household.members` *(note: moving `SnoopTraitBadges` & `SNOOP-CAM` to Pack HQ is already done in `Dogfood Sprint 0`)*.
5. **Optional Account Linking ("Back Up My Pack") & Account Deletion *(Pulled Up from `Phase 1`)*:**
   - Keep zero-friction Anonymous Auth on Day 1, and add optional **"Back Up My Pack"** (`Sign in with Google` live immediately on Android & Web; `Sign in with Apple` capability wired when `ios/` target lands in `Phase 2`) in Pack HQ using `linkWithCredential` so reinstalling or switching phones restores all households.
   - Add **"Leave Pack / Delete My Account & Data"** flow required for Apple App Store (Guideline 5.1.1(v)) and Google Play approval.
6. **Android Release Channel Foundation (`com.whofedsnoop.app`, Play Internal & Start 14-Day Closed Testing):**
   - Open Personal Google Play Console (\$25, complete identity verification), change Android `applicationId` in [`android/app/build.gradle.kts`](../android/app/build.gradle.kts) to `com.whofedsnoop.app` (keeping internal Kotlin `namespace`), register `com.whofedsnoop.app` in Firebase (`google-services.json`), and update [`web/.well-known/assetlinks.json`](../web/.well-known/assetlinks.json).
   - Upload the first signed `.aab` (`flutter build appbundle --release`, monotonic [`pubspec.yaml`](../pubspec.yaml) `X.Y.Z+N`) once via Play Console web UI to create the app record and enroll in **Google Play App Signing**.
   - Copy Google's **Play App Signing certificate SHA-256** into [`web/.well-known/assetlinks.json`](../web/.well-known/assetlinks.json) (retiring local upload-only SHA-256 once sideloads end) and Firebase Console (`com.whofedsnoop.app` SHA-256 fingerprints for Google Sign-In & App Links).
   - Set up Bundler-managed `android/fastlane` (`supply` + local gitignored Play Service Account JSON) and migrate Keni & Ashley off sideloaded GitHub Release APKs onto **Play Internal Testing** (one-time reinstall onto Play App Signing).
   - Adopt **Firebase Hosting Preview Channels** (`firebase hosting:channel:deploy`) for pre-deploy web verification.
   - Immediately after Phase 0 multi-tenancy, rules lockdown, and Account Deletion ship, recruit ≥12 Android testers (friends/family) and promote the verified Internal build to **Google Play Closed Testing** so the mandatory **14-consecutive-day** clock runs in parallel with Phase 2 (0 days added to critical path).

**Phase 0 Exit Criteria:**
- Emulator rule tests prove anonymous `list` and non-member `get`/`update` on `/households` return `PERMISSION_DENIED`.
- Cold-launching `whofedsnoop.com` or using *"Try Snoop Demo Mode"* mints `0` Firebase Auth UIDs; cold-restarting preserves `activeHouseholdId` and Scoop Holder; Google account linking & deletion work end-to-end.
- Keni & Ashley running `com.whofedsnoop.app` from **Play Internal** with verified Play App Signing App Links/NFC, `android/fastlane` uploading cleanly, Web preview channel verified, and ≥12 testers opted into **Play Closed Testing**.

> **Status (Phase 0 Code Complete — Pending Play Console, Auth Provider & Live Cutover):** Deferred Anonymous Auth + Welcome/Demo Mode bootstrap, `PackSessionStore`, multi-tenant `firestore.rules` + `/joinCodes/{code}` + `/sitterPasses/{sitterToken}` + `/users/{uid}` (14 Emulator tests + 7 `payloads.test.mjs` tests), Comic Pet Archetypes (`assets/art/pets/`), Snoop copy decoupling, optional Google backup/deletion UI, `com.whofedsnoop.app` Android `applicationId`, `android/Gemfile` + `android/fastlane`, and `scripts/backfill-snoop-founder.mjs` are committed (`v0.7.0+8`). `com.whofedsnoop.app` is registered in Firebase with upload keystore SHA-1/SHA-256 and `android/app/google-services.json` downloaded. Remaining manual steps before checking Phase 0 complete: enable Google Sign-In & Anonymous Auto-Cleanup in Firebase Console, open Play Console + upload first signed `.aab` for Play App Signing SHA-256 (`assetlinks.json` + Firebase + `android/fastlane`), run the founder backfill dry-run/apply and production `firestore,hosting` cutover, move Keni & Ashley to **Play Internal**, and start the ≥12-tester × 14-day **Play Closed Testing** clock.

---

#### Phase 2 — Native iOS Parity, WidgetKit, CoreNFC & Web Push *(Required Before `v1.0` Public Launch)*
**Goal:** Deliver full Android + iPhone + Web parity for mixed-platform households before opening the app publicly on Google Play and the Apple App Store.

1. **Generate & Configure `ios/` Native Target:**
   - **Prerequisite:** Enroll in the **Personal Apple Developer Program (\$99/yr)** before starting Phase 2 (required for APNs, Sign in with Apple, WidgetKit, App Groups, CoreNFC, Associated Domains, and TestFlight).
   - Run `flutter create --platforms=ios .`, configure `CFBundleIdentifier = com.whofedsnoop.app` (matching Android), `GoogleService-Info.plist`, `firebase_options.dart`, APNs key, Associated Domains (`applinks:whofedsnoop.com`), App Groups (`group.com.whofedsnoop.shared`), CoreNFC entitlements, and Sign in with Apple (`Phase 0` backup linking).
2. **iOS SwiftUI WidgetKit (Home + Lock Screen + Interactive Button) & Reminder Action:**
   - Build `WhoFedSnoopWidget` in SwiftUI matching `Dogfood Sprint 0`'s Light Cream + Warm Charcoal Dark comic palette and die-cut sticker art style across `systemSmall`, `systemMedium`, and Lock Screen `accessoryRectangular` families.
   - Use iOS 17+ `Button(intent: LogMealIntent())` so iPhone users can log meals in 1 tap directly from their Home Screen or StandBy display.
   - Wire iOS Notification Service Extension / background FCM refresh for WidgetKit + iOS `UNNotificationAction` for the Sprint 3 lock-screen `[I Fed {petName}]` reminder button.
3. **iOS Universal Links & CoreNFC `/t/{tagToken}` Parity:**
   - Deploy `/.well-known/apple-app-site-association` alongside `assetlinks.json` (using Sprint 2's fixed `.well-known` Hosting config) so `/join/*`, `/t/*`, `/s/*`, and `/h/*` open directly on iPhone.
   - Wire CoreNFC background tag reading, in-app blank sticker writing (`nfc_manager`), and unclaimed `/t/{tagToken}` sticker claiming on iOS.
4. **Web Push Notifications (`firebase-messaging-sw.js`):**
   - Add `firebase-messaging-sw.js` and VAPID key configuration for Web Push (supporting desktop/Android Chrome and iOS 16.4+ installed PWAs).
5. **iOS TestFlight Channels (`ios/fastlane`) & Parallel Android Production Approval:**
   - Set up Bundler-managed `ios/fastlane` (`pilot` + local gitignored App Store Connect API Key `.p8` + Xcode automatic signing across main app, WidgetKit, and Notification Service Extension; store `.p8` and APNs keys in encrypted password manager).
   - Ship builds to **TestFlight Internal** (no Beta App Review; team dogfood), then promote to **TestFlight External** (1-time Beta App Review per version + invite/public link for iPhone beta testers).
   - Once Android's 14-consecutive-day Closed Testing gate clears (running in parallel with Phase 2), submit Google Play Production access review so Play Production approval is ready before Phase 3 finishes.

**Phase 2 Exit Criteria:**
- Mixed Android + iPhone couples receive `<2s` push alerts, Undo retractions, interactive Home Screen Widgets, Universal/App Links, and physical `/t/{tagToken}` NFC tap-to-feed on both platforms.
- `ios/fastlane` delivering **TestFlight Internal & External** builds cleanly and **Google Play Production access approved** after clearing the 14-day Closed Testing gate.

---

#### Phase 3 — Household Timezones, Hardening, Polish & Free `v1.0` Public Launch
**Goal:** Eliminate edge-case timezone drift, automate release builds, enforce Blaze kill-switch protections, and launch **v1.0** free on Google Play, Apple App Store, and `whofedsnoop.com`.

1. **Household-Anchored IANA Timezone (`timezone` package):**
   - Store `timezone` (e.g., `'America/Los_Angeles'`) on `Household` at creation time (editable in [`household_settings_sheet.dart`](../lib/ui/features/settings/views/household_settings_sheet.dart)).
   - Compute `ActiveMealWindow.forTime` and `logicalDateFor` in the household's timezone rather than device-local time so traveling partners never drift out of sync.
2. **Unsigned Release CI Jobs & Crashlytics Symbolication:**
   - Add **unsigned** Android release AAB (`flutter build appbundle --release` without signing secrets) and unsigned iOS release build validation (`flutter build ios --release --no-codesign`) to [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) — maintaining **zero signing secrets in GitHub** while local Fastlane handles signed uploads.
   - Automate **Crashlytics symbolication** (Android R8 `mapping.txt` + native debug symbols and iOS dSYMs uploaded via Gradle/Xcode/Fastlane) so production crash stacks stay readable.
3. **Observability, Rollout Safety Rails, Blaze Cost Armor & Viral Web Bandwidth Shield:**
   - Enable **Firebase App Check** wired to the **Play App Signing** certificate (Play Integrity) alongside Apple App Attest and reCAPTCHA Enterprise across Firestore and Functions.
   - Add lightweight **`$0` Firebase Remote Config** (`min_supported_build`, `recommended_build`, optional `maintenance_banner`) alongside strict **N-1 backwards-compatible** `firestore.rules` & Cloud Functions deploy discipline (expand-and-contract) to protect older installs during single-project phased rollouts.
   - Wire GCP billing alerts (`$1 / $5 / $10`) to a Pub/Sub billing kill-switch handler to guard against runaway trigger loops.
   - *(Optional Zero-Code Hybrid)* Front `whofedsnoop.com` static assets (`build/web`) with **Cloudflare CDN or Cloudflare Pages** for **\$0 unlimited static bandwidth** during viral social spikes while keeping Firebase Auth, Firestore, Functions, and FCM for dynamic state.
   - Add `firebase_crashlytics` (fatal + async errors) and privacy-light `firebase_analytics` funnel events (`household_created`, `partner_joined`, `meal_logged`, `nfc_tapped`).
4. **Store Assets, Legal Compliance, App Review Kit & Simultaneous Staged `v1.0` Launch:**
   - Configure R8 keep rules in [`android/app/build.gradle.kts`](../android/app/build.gradle.kts) (preserving Firestore/Widget/FCM/NFC Kotlin classes) alongside Sprint 2's upload keystore, and verify Android 16 KB page-size + latest `targetSdk` requirements.
   - Create OpenGraph social share cards, brand metadata in [`web/index.html`](../web/index.html) and [`web/manifest.json`](../web/manifest.json), and App Store / Google Play store screenshots (building on `Sprint 0`'s Snoop App Icon & Splash Screen).
   - Publish lightweight `/privacy` and `/terms` pages on `whofedsnoop.com` and complete Apple Privacy Nutrition Labels & Google Play Data Safety forms.
   - Prepare an **App Review Submission Kit** (Play & App Store reviewer notes covering Demo Mode + reviewer test pack/join code, clarifying NFC stickers are optional so reviewers without physical tags can test end-to-end, documenting in-app Account & Data Deletion, and justifying notification/widget permissions).
   - Run final Light + Warm Charcoal Dark WCAG contrast & `Semantics` screen-reader pass across custom comic widgets, stickers, and interactive pills.
   - Verify web build via **Firebase Hosting Preview Channel**, then execute **simultaneous free `v1.0` Public Launch**: **Google Play Production** (`10% → 50% → 100%` staged rollout), **Apple App Store Production** (`7-day Phased Release`), and **`whofedsnoop.com` Production**.

**Phase 3 Exit Criteria:**
- Unsigned release CI green on [`.github/workflows/ci.yml`](../.github/workflows/ci.yml); App Check (Play App Signing + App Attest), Crashlytics + automated symbolication, and `$0` Remote Config version gate active; simultaneous staged/phased **v1.0** live on Google Play, Apple App Store, and `whofedsnoop.com`.

---

### Track 3: Post-Launch Monetization & Expansion (`Phase 4` / `v1.1+`)

#### Phase 4 — Three-Pronged Monetization (`isPro`), Multi-Pet/Meds, Voice/Watch & `FB-004`
**Goal:** Turn on the zero-overhead side-income streams once free adoption is validated, and ship post-launch expansion features.

##### Free vs. One-Time Lifetime "Pro Household" (`isPro`) Matrix
> *Note:* Founder household `household_snoop_01` is permanently flagged `isPro: true`. One partner purchasing the **\$3.99 Lifetime Pro Household Unlock** sets `households/{id}.isPro = true` via verified purchase webhook/callable, unlocking Pro for every human in that household forever. *(Any existing users before `v1.1` can optionally be grandfathered or transitioned cleanly via the Pro unlock gate.)*

| Capability | Free Forever | Pro Household (\$3.99 Once) |
| :--- | :---: | :---: |
| 1-Tap Meal Tracking, 10s LIFO Undo & Real-Time Partner Push | ✅ | ✅ |
| Daily Treat Jar, Custom Treats & "Chonk Alert!" | ✅ | ✅ |
| Breakfast & Dinner Schedule (up to 2 daily windows, custom times) | ✅ | ✅ |
| 7-Day Belly Log History | ✅ | ✅ |
| Home Screen Status Widget (Read-Only Glance) | ✅ | ✅ |
| **Interactive 1-Tap Widget Action + Lock Screen Widgets** | — | ✅ |
| **3–6 Custom Meal Windows & Daily Meds/Supplement Toggle** | — | ✅ |
| **Smart Missed-Meal Reminders** (with Lock-Screen `[I Fed Snoop]` button) | — | ✅ |
| **Revocable Dog Sitter Web Passes** with Care & Portion Notes | — | ✅ |
| **NFC Tap-to-Feed** *(also auto-unlocked free when claiming an official Snoop Tap Tag!)* | — | ✅ |
| **Multi-Pet Tabs** (2+ pets in one household) & Unlimited History Export | — | ✅ |

##### Phase 4 Feature Deliverables
1. **Monetization Wiring (Zero Subscriptions):**
   - Integrate `in_app_purchase` / RevenueCat for the **One-Time "Pro Household" Unlock (\$3.99 non-consumable)** and **"Buy Snoop a Treat" Tip Jar (\$1.99 / \$4.99 consumables)**, verified server-side before setting `households/{id}.isPro = true`.
   - Add **"Get a Snoop Tap Tag (\$12 Free Shipping)"** card in Pack HQ linking to a 1-click Stripe Payment Link (pre-encoded commercial `/t/{TAG_TOKEN}` stickers auto-unlock `isPro` / NFC support free upon claim!).
2. **Multi-Pet Tabs & Daily Meds Toggle (Single-Document Stream Guardrail):**
   - Allow Pro households with 2+ pets (e.g. *Snoop* + *Biscuit*) to switch pets via 1-tap header pills or *"Feed All Pets"*, plus an optional 1-tap daily medication/supplement pill (e.g. `💊 Apoquel` / `🦴 Joint Chew`) faithful to the **2-Second Rule**.
   - Keep active daily pet summaries denormalized inside the single `households/{id}` document (`pets` map) rather than separate per-pet collection listeners so daily 2-second glances remain **1 Firestore read** regardless of pet count.
3. **Voice & Watch Shortcuts:**
   - Apple Siri App Intents & Shortcuts (*"Hey Siri, I fed Snoop"*), Google Assistant App Actions, Apple Watch complication/widget, and WearOS Tile.
4. **Opt-In Poop / Potty Check-In (`[FB-004]`):**
   - Optional household toggle (*"Track Poop / Walks"*) adding a compact 1-tap `💩 Poop Logged` pill (with optional `✅ Solid` / `⚠️ Soft` health tag for partner & sitter visibility and 10s LIFO Undo).
   - Denormalize `lastPoop` / `todayPoopCount` on `households/{id}` (and lazy-stream history only when expanded) to preserve the 1-read single-document cost guardrail and the **2-Second Rule**.

---

## 5. Master Execution Checklist

- [x] **Dogfood Sprint 0:** Migrate `AppTheme` to semantic Light + Warm Charcoal Dark `ThemeExtension<SnoopPalette>` with persisted `System / Light / Dark` toggle; bundle offline-safe `Fredoka` + `Plus Jakarta Sans`; add `ComicPressable` 3D press physics + `HapticFeedback`, finite celebrations, rotating Snoop quotes, and branded comic loader; declutter `FeederView` (Hero at top + meal-dots strip, `SnoopTraitBadges`/`SNOOP-CAM` moved to Pack HQ, `~520px` Web column); ship 6-mood die-cut Snoop comic art pack + real App Icon & Splash Screen.
- [ ] **Dogfood Sprint 1:** Upgrade `who-fed-snoop` to Blaze (`$1/$5` budget alerts, `minInstances: 0` / `maxInstances: 5`, Artifact Registry `<= 2` image retention); wire Android `firebase_messaging` + `POST_NOTIFICATIONS` + private `households/{id}/devices/{installationId}`; fix `/tap` push deep-link bug to `/h/{id}`; add `onMealDeleted` Undo retraction + calm treat notifications; wire background FCM widget refresh, offline `WriteBatch` meal fallback, and `limit = 20` history cap; activate `.github/workflows/ci.yml` + Emulator tests for `firestore.rules` & `functions/`. *(Firestore rules, Hosting & all 3 Node 24 Functions deployed live with 1-day Artifact Registry cleanup; set `$1/$5` GCP budget alerts & run 2-phone smoke test to close.)*
- [ ] **Dogfood Sprint 2:** Configure permanent local Android upload keystore (`android/key.properties`); fix `.well-known` deploy in `firebase.json` + publish release SHA-256 in `assetlinks.json`; migrate widget `Feed` button to explicit local `Intent`; replace `/tap/{householdId}` with strict `/t/{tagToken}` + `/nfcTags/{tagToken}` rules and build in-app **"Program Blank NFC Sticker"** writer (`nfc_manager`). *(Code, permanent upload keystore + SHA-256 `assetlinks.json`, `.well-known` Hosting config, `/nfcTags/{tagToken}` rules + Emulator tests, explicit widget `Intent`, and in-app NFC writer verified locally; pending Firebase deploy + 1-time phone reinstall & physical NTAG213 sticker test.)*
- [ ] **Dogfood Sprint 3:** Ship local-first Smart Missed-Meal Reminders (`MealReminderService` + native Android `AlarmManager`) cancelled automatically via background FCM push (`0` Firestore reads) with Android lock-screen `[I Fed {petName}]` action. *(Code, UI, Kotlin engine/tests, and rules verified locally; pending Firebase rules deploy + final signed GitHub Release APK & live test.)*
- [ ] **Phase 0:** Remove `ensureDefaultHousehold` from cold start; defer `signInAnonymously()` + enable Anonymous Auto-Cleanup (`0` MAUs for Demo Mode/bots); preserve `household_snoop_01` (`isPro: true`); persist `activeHouseholdId` & `knownHouseholdIds`; lock down `firestore.rules`, `/joinCodes/{code}` (Crockford Base32), & revocable `/s/{sitterToken}` passes; decouple Snoop-specific copy + add **Comic Pet Archetype Picker** (*Doodle, Retriever, Corgi, Frenchie, Cat*); add optional **Back Up My Pack** (Google/Apple linking) + **Delete Account & Data**; open Personal Google Play Console, migrate Android `applicationId` to `com.whofedsnoop.app` (Firebase + **Play App Signing** SHA-256 in `assetlinks.json`), set up `android/fastlane` (`supply`) + monotonic `X.Y.Z+N` AAB, move Keni & Ashley to **Play Internal** (retiring sideloaded APKs), adopt **Hosting Preview Channels**, and start the ≥12-tester × 14-day **Play Closed Testing** clock.
- [ ] **Phase 2:** Enroll in Personal Apple Developer Program (\$99/yr); generate & configure `ios/` target (`com.whofedsnoop.app`), SwiftUI WidgetKit (Light + Dark comic style, Home + Lock Screen + interactive `Button(intent:)`), CoreNFC `/t/{tagToken}` read/write/claim, iOS `UNNotificationAction` reminder action, `apple-app-site-association`, and Web Push (`firebase-messaging-sw.js` + VAPID); set up `ios/fastlane` (`pilot` + `.p8` + Xcode automatic signing) for **TestFlight Internal → External**; and submit Google Play Production access review once the 14-day Closed Testing gate clears.
- [ ] **Phase 3 (Free `v1.0` Public Launch):** Wire household IANA `timezone`; add **unsigned** Android AAB / iOS release build checks to `.github/workflows/ci.yml` (zero secrets in GitHub) + automated Crashlytics symbolication (R8 `mapping.txt` & iOS dSYMs); enable App Check (Play App Signing + App Attest + reCAPTCHA Enterprise), `$0` **Firebase Remote Config** (`min_supported_build` + maintenance banner) + N-1 backwards-compatible deploys, Crashlytics, Analytics, billing kill-switch (+ optional Cloudflare CDN shield), R8 keep rules + 16 KB page-size check, OpenGraph cards, `web/index.html` & `web/manifest.json` branding, store screenshots, `/privacy` & `/terms`, **App Review Submission Kit**, final Light+Dark WCAG a11y pass, Hosting Preview Channel check, and **simultaneous staged/phased `v1.0`** launch on Google Play (`10%→50%→100%`), Apple App Store (`7-day Phased Release`), and `whofedsnoop.com`.
- [ ] **Phase 4 (Post-Launch `v1.1+`):** Ship `in_app_purchase` / RevenueCat (**\$3.99** Lifetime Pro + Tip Jar) & **\$12** Snoop Tap Tag Stripe checkout (with claim-to-unlock), single-doc Multi-Pet Tabs & Daily Meds, Voice/Watch shortcuts, and opt-in Poop/Potty check-in (`[FB-004]`).
