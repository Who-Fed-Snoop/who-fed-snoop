# Who Fed Snoop? — Developer Loop

Canonical build, test, release, and deploy reference. Auto-synced with stack changes via `AGENTS.md`, `.agents/hooks.json`, `.githooks/pre-commit`, and `scripts/verify.sh`.

## Quick Reference

| Task | Command |
| :--- | :--- |
| **Bootstrap** | `flutter pub get && ./scripts/install-git-hooks.sh` |
| **Run (offline $0)** | `flutter run -d chrome --dart-define=USE_IN_MEMORY_REPO=true` |
| **Run (emulators $0)** | `firebase emulators:start` then `flutter run -d chrome --dart-define=USE_FIREBASE_EMULATOR=true` |
| **Run (live Firebase)** | `flutter run -d chrome` or `flutter run` (Android) |
| **Format & analyze** | `dart format lib test && flutter analyze --no-pub --fatal-infos` |
| **Fast test run** | `flutter test --no-pub -r failures-only` |
| **Full pre-push gate** | `./scripts/verify.sh` |
| **Build Web / APK** | `flutter build web --release` / `flutter build apk --release --split-per-abi` |
| **Deploy Firebase** | `firebase deploy --only firestore,hosting,functions --project who-fed-snoop` |

## 1. Stack & Toolchain
- **App:** Flutter (Stable), Dart `^3.5.0` (`pubspec.yaml`, `lib/main.dart`), `firebase_messaging: ^15.2.4` (`PushNotificationService`, `households/{id}/devices/{installationId}`), `MealReminderService` & `MealReminderPlanner` (`syncMealReminders` local cutoff planning & per-phone mute), `FirestoreOfflineFeedingHelper` (`WriteBatch` fallback), `nfc_manager: ^4.4.0` & `nfc_manager_ndef: ^1.1.0` (`NfcTagWriterService` in-app NTAG213 writer, `FirestoreNfcTagHelper` `/nfcTags/{tagToken}`), local persistence via `shared_preferences` (`ScoopHolderStore`, `ThemeModeStore`, `NotificationPrefsStore`), Light + Warm Charcoal Dark `ThemeExtension<SnoopPalette>` (`lib/ui/core/snoop_palette.dart`), bundled `Fredoka` + `PlusJakartaSans` fonts (`assets/fonts/`), die-cut Snoop `.webp` art pack (`assets/art/snoop/`)
- **Lint/Format:** `flutter_lints: ^5.0.0`, strict casts/inference/raw-types, `page_width: 100`, `trailing_commas: preserve` (`analysis_options.yaml`)
- **Firebase (`who-fed-snoop`):** Anonymous Auth, Firestore (`nam5`, `firestore.rules` incl. `/nfcTags/{tagToken}` & optional `schedule.reminders` map, `firestore.indexes.json`), Hosting (`build/web`, `firebase.json` with `/.well-known/**` JSON headers, explicit `hosting.ignore` without `"**/.*"`, and `/h/**` + `/t/**` rewrites)
- **Functions (`functions/`):** Firebase Functions v2 (`onMealLogged`, `onMealDeleted`, `onTreatLogged` with `minInstances: 0`, `maxInstances: 5`, `memory: "256MiB"`, stale token pruning, APNs + Android channels/collapse tags), Node 24, TypeScript `^5.6.0`, unit + `@firebase/rules-unit-testing` Emulator suite (`cd functions && npm install && npm run build && npm test`)
- **Targets:** Web (`web/`), Android Kotlin JVM 17 + `AppWidgetProvider` (`WidgetFirestoreSync`, explicit `ACTION_WIDGET_FEED` widget intent, `FcmWidgetSyncReceiver` background FCM widget + reminder sync, `MealReminderScheduler` / `MealReminderAlarmReceiver` / `MealReminderActionReceiver` local `AlarmManager` cutoffs & 1-tap lock-screen quick feed, `NotificationChannelHelper` channels `snoop_feedings_high`, `snoop_treats_quiet`, `snoop_meal_reminders`, `ic_stat_snoop`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED` / `TIMEZONE_CHANGED` / `TIME_SET`, adaptive icon & Light/Dark splash drawables) + `/t/` NFC `NDEF_DISCOVERED` & `autoVerify="true"` App Links (`android/`), macOS (`macos/`)
- **CLIs:** `flutter`, `dart`, `firebase`, `gh`, `node` (v24)

## 2. Local Run & Deep Links
- **Emulators (`firebase.json`):** Auth `:9099`, Firestore `:8080`, Hosting `:5000`, UI `http://localhost:4000`.
- **Fallback:** Live mode falls back to `InMemoryHouseholdRepository` if offline or on an unconfigured platform.
- **Smart-link routes (`whofedsnoop.com`):**
  - `/join/{CODE}` — Partner invite (e.g. `/join/SNOOP4`)
  - `/h/{ID}` — View-only household status (opened by FCM notifications; never logs meals)
  - `/t/{TOKEN}` — Unified Snoop Tap Tag backed by `/nfcTags/{tagToken}` (e.g. `/t/SNOOPBIN0001`; auto-feeds claimed members, prompts to claim blank tags, hides other-pack metadata)
  - `/s/{TOKEN}` — Dog sitter web pass (e.g. `/s/SNOOP4`)
  - Android intent test: `adb shell am start -a android.intent.action.VIEW -d "https://whofedsnoop.com/t/SNOOPBIN0001" com.whofedsnoop.who_fed_snoop`

## 3. Test Suite (`flutter test`)
Targeted runs: `flutter test test/domain/`, `flutter test test/data/`, `flutter test test/ui/`, or `--plain-name "<filter>"`. Shared test doubles/harnesses live in `test/helpers/`.

| File | Coverage |
| :--- | :--- |
| `test/domain/meal_window_test.dart` | Default/custom schedules, overnight cutoffs, logical dates, `/join`, `/h`, `/t`, `/s` deep links |
| `test/domain/meal_reminder_test.dart` | Per-window reminder JSON, circular-span validation, overnight cutoff planning, `MealReminderService` sync & local mute toggle |
| `test/data/household_repository_test.dart` | Household CRUD, deterministic meal IDs, custom schedules, treat tracking, member name sync |
| `test/data/household_state_policy_test.dart` | `HouseholdStatePolicy` rules, `UndoStackController`, `PartnerActivityDetector`, `DeepLinkCoordinator` |
| `test/data/push_and_offline_sync_test.dart` | `/h/{id}` view-only link, `PushNotificationService` & `NotificationPrefsStore`, `FirestoreOfflineFeedingHelper`, Belly Log `limit = 20` pagination, `PackHqNotificationsCard` |
| `test/data/nfc_tag_and_widget_action_test.dart` | `/t/{tagToken}` claimed/unclaimed/other-pack lookup, `ACTION_WIDGET_FEED` cold-start binding, `NfcTagWriterService` NDEF encoding & rollback |
| `test/ui/nfc_tag_writer_and_claim_ui_test.dart` | `ClaimNfcTagDialog`, `PackHqNfcWriterCard`, and `NfcStickerWriterSheet` (`360×640`/`800`, Light & Dark, hardware & copy fallback) |
| `test/data/feeder_view_model_undo_and_treats_test.dart` | Non-clobbering 10s LIFO Undo across meals & treats, treat allowance/rollover, schedule validation |
| `test/data/feeder_view_model_partner_and_timers_test.dart` | Partner notification banners on undo/treat updates, window transition timer, in-flight & dispose guards |
| `test/data/feeder_view_model_links_and_scoop_holder_test.dart` | Cold-start `/t`, `/join`, `/s`, Web hash URL extraction, stream error capture, FB-001 Scoop Holder persistence & sync |
| `test/ui/feeder_view_core_test.dart` | 1-tap feed, Undo, partner banner, lazy history, `/t` & `/s`, mascot states, schedule edits, `360×800`–`412×915` typography |
| `test/ui/feeder_view_treats_history_and_prompt_test.dart` | `TreatJarCard` + LIFO Undo, 7-day Belly Log filters, `ErrorBanner`, `360×640`–`412×915` overflow, FB-001 prompt & cold-restart persistence |
| `test/ui/onboarding_sheet_test.dart` | Pack HQ modal, persona init, `50/40/6` bounds, schedule card routing, join errors, double-tap submit guards |
| `test/ui/onboarding_scoop_holder_and_layout_test.dart` | Pack HQ Scoop Holder switching/custom/sync, `360×640`–`412×915` Pack HQ & settings overflow checks |
| `test/ui/treat_jar_card_test.dart` | `TreatJarCard` presets, Chonk Alert, treat drawer delete, `CustomTreatSheet` validation & double-tap guard, `360×800`–`412×915` layout |
| `test/ui/household_settings_sheet_test.dart` | `HouseholdSettingsSheet` window add/edit/toggle, logged-today notice, time picker, treat limit, save guard, `360×800`–`412×915` layout |
| `test/ui/design_system_and_theme_test.dart` | `ThemeModeStore`/`PackHqAppearanceCard` persistence & switching, Dark Mode `360×800`/`<680` overflows, `TodayMealDotsStrip`, `SnoopMoodResolver`, `SnoopQuoteEngine`, `ComicPressable`, `ComicCelebrationBurst`, `SnoopLoadingScaffold`, `1280×900` `<=520px` Web column |

**Android JVM Unit Tests (`android/app/src/test/`):** `junit:junit:4.13.2` + `org.json:json:20240303` covering `MealScheduleModel` (incl. optional reminder fields), `MealWindowResolver` (overnight/pre-first-window wrap-around, multi-rollover offline resolution, treat date rollover, ISO-8601 parsing), `WidgetFirestoreSync.parseAndResolve`, `FcmWidgetSyncReceiver.shouldTriggerWidgetSync`, `WidgetContentFormatter` responsive tiers & explicit `ACTION_WIDGET_FEED` constants (`WidgetContentFormatterTest`), and `MealReminderPlanner` (deterministic IDs, unfed/fed scheduling, overnight wrap-around, same-minute double-fire guard, FCM `meal`/`meal_undo` classification, `MealReminderPrefsStore.pruneFedWindowKeys` — `MealReminderPlannerTest`).

**Functions & Firestore Rules Emulator Tests (`functions/test/`):** `cd functions && npm run build && npm test` (FCM payload builders, `/h/` deep links, collapse IDs, stale-token pruning) and `firebase emulators:exec --only firestore --project demo-who-fed-snoop "npm --prefix functions run test:rules"` (`devices/` privacy & ownership, `/nfcTags/{tagToken}` token/privacy/claim/immutability rules, 6-window `schedule.reminders` validation, offline deterministic `WriteBatch` collision rollback, household & treat rules).

**UI invariants:** Finite animations only (`AnimatedSwitcher`/`AnimatedContainer` and single-shot `ComicCelebrationBurst` so `pumpAndSettle()` never hangs); zero `RenderFlex` overflow at `360×800` and compact height `<680` in both Light and Warm Charcoal Dark themes.

## 4. Verification & Builds
- **Gate (`./scripts/verify.sh`):** Runs (1) `check-dev-docs-sync.sh --check`, (2) `dart format` check, (3) `flutter analyze --no-pub --fatal-infos`, (4) `flutter test --no-pub -r failures-only`, (5) `flutter build web --release --no-pub --no-wasm-dry-run`.
- **GitHub Actions CI (`.github/workflows/ci.yml`):** Runs `flutter_verify`, `android_unit_tests`, and `functions_and_rules` (Functions build + tests + Firestore Emulator security rules suite) on every push and PR to `main`.
- **Functions & Rules Gate:** `cd functions && npm run build && npm test` and `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" PATH="/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin:$PATH" firebase emulators:exec --only firestore --project demo-who-fed-snoop "npm --prefix functions run test:rules"`.
- **Android Gradle Gate:** `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./android/gradlew -p android --no-daemon :app:testDebugUnitTest :app:assembleDebug :app:lintDebug` (uses `android/app/google-services.json` when present locally for Google Services resource generation; conditionally skipped in `android/app/build.gradle.kts` if absent).
- **Android APKs:** `flutter build apk --release --split-per-abi` -> `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (signed with permanent local upload keystore via gitignored `android/key.properties` when present, matching `web/.well-known/assetlinks.json`, or falls back to debug signing on CI / fresh clones).
- **macOS:** `flutter build macos --release` -> `build/macos/Build/Products/Release/`.

## 5. Release & Deploy (`build → push → release → deploy`)
1. Bump `version: X.Y.Z+N` in `pubspec.yaml`.
2. Verify & build: `dart format lib test && ./scripts/verify.sh && cd functions && npm run build && npm test && cd .. && flutter build apk --release --split-per-abi`
3. Commit, tag & push: `git commit -am "chore(release): bump version to X.Y.Z+N" && git tag vX.Y.Z && git push origin main vX.Y.Z`
4. GitHub Release: `gh release create vX.Y.Z build/app/outputs/flutter-apk/app-arm64-v8a-release.apk --title "Who Fed Snoop vX.Y.Z (...)" --notes "..."`
5. Firebase Deploy: `firebase deploy --only firestore,hosting --project who-fed-snoop` (`whofedsnoop.com` / `who-fed-snoop.web.app`).
   - *Functions (`onMealLogged`, `onMealDeleted`, `onTreatLogged`) & Blaze Cost Guardrails:* Enable Blaze on `who-fed-snoop` in Firebase Console with `$1` / `$5` GCP budget alerts, confirm Artifact Registry retains `<= 2` images per function, then run `cd functions && npm run build && cd .. && firebase deploy --only firestore,functions --project who-fed-snoop`.

## 6. Auto-Sync Guardrails
`scripts/check-dev-docs-sync.sh` runs in `.agents/hooks.json` (`Stop`), `.githooks/pre-commit`, and `scripts/verify.sh`. It requires `docs/DEVELOPMENT_LOOP.md` updates whenever stack/build/Firebase/script configs or test suite files (`A/D/R`) change (ignoring pure `version:` bumps in `pubspec.yaml`). Bypass non-dev-loop tweaks with `SKIP_DEV_DOCS_SYNC=1`.
