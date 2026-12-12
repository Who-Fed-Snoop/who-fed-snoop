# 🎨 Who Fed Snoop? — UI Design Direction & Architectural Decisions

> **Design North Star:** Capture the personality of **Snoop**—a handsome, goofy, 90 lb black labradoodle who is a world-class actor at pretending he hasn't been fed—through an **elevated, whimsical, Neo-Brutalist comic-storybook UI** that remains **100% faithful to the 2-Second Rule** on every phone, tablet, and desktop screen.
>
> **Companion Docs:** [`PROJECT_VISION_AND_PLAN.md`](./PROJECT_VISION_AND_PLAN.md) · [`PRODUCTIZATION_GAPS_AND_ROADMAP.md`](./PRODUCTIZATION_GAPS_AND_ROADMAP.md) · [`FEEDBACK_LOG.md`](./FEEDBACK_LOG.md)

---

## 1. Persona & Creative Direction

### The Muse: Snoop (90 lb Black Labradoodle)
Snoop is a gentle giant with a fluffy jet-black curly coat, floppy doodle ears, soulful amber-brown puppy eyes, a big boopable nose, a golden collar tag (`SNOOP • 90 LB`), and a giant pink tongue.

The visual design translates his two signature real-life moods (plus contextual variations) directly into the app's mealtime state machine:
1. **"Dramatic Starving 90-lb Floof" (`isFed == false`):** Five minutes before (or after) mealtime, Snoop acts as if he is wasting away to a mere 89.9 lbs, complete with pleading puppy-dog eyes, upturned eyebrows, and a rumbling empty bowl.
2. **"Happy Food-Coma Doodle" (`isFed == true`):** Once fed, he melts into a 90-lb puddle of pure contentment with squinty happy eyes, rosy cheeks, a lolling pink tongue, and a licked-clean bowl.

### Chosen Aesthetic: Elevated Neo-Brutalist Comic-Storybook
We chose an **Elevated Neo-Brutalist Comic-Storybook** aesthetic over flat corporate Material Design or heavy skeuomorphism for three reasons:
- **Instant Glanceability (<2 Seconds):** Crisp comic ink borders (`2.0px–2.5px`), warm storybook paper (or Warm Charcoal in Dark Mode), and state-coded card fills (Warm Amber vs. Vibrant Emerald) let a sleepy partner tell whether Snoop has been fed from across the kitchen before reading a single word.
- **Tactile Comic Affordance:** Solid, zero-blur offset drop shadows (`Offset(0, 4)`) paired with physical press-down animations and subtle haptics make buttons, preset chips, and smart pass cards feel like physical comic stickers.
- **Storybook Warmth:** Framing household settings as **"🐾 Snoop's Pack HQ"**, the active user selector as **"🥣 Scoop Holder"**, the home widget preview as **"SNOOP-CAM"**, and the 7-day history drawer as **"Belly Log"** turns a daily utility into an affectionate family ritual.

### Validated Elevation Pillars (`Dogfood Sprint 0` → `Phase 0`)
1. **Light + Warm Charcoal Dark Mode:** Full semantic theme parity with the `FB-002` Android Dark Mode widget via `ThemeExtension<SnoopPalette>` (`System / Light / Dark` toggle in Pack HQ).
2. **Bundled Expressive Typography:** Offline-safe `Fredoka` display headlines/CTAs + `Plus Jakarta Sans` body/metadata.
3. **Die-Cut Comic Sticker Art Pack:** Lightweight transparent WebP/PNG comic illustrations with crisp warm-cream vinyl die-cut outlines + tinted halos (popping cleanly in Dark Mode and doubling as physical **Snoop Tap Tag** stickers), expanded to pet archetypes in `Phase 0`.
4. **Tactile Physics, Haptics & Finite Celebrations *(No Sound)*:** 3D press-down buttons (`ComicPressable`), `HapticFeedback`, finite sparkle/paw celebrations, rotating contextual quotes, and a branded comic loader.
5. **Uncluttered 2-Second Main Screen:** Hero card right at the top with a compact today's meal-dots strip, `SnoopTraitBadges` and `SNOOP-CAM` moved into Pack HQ, and a centered `~520px` storybook column on Desktop/Web.

---

## 2. Color System, Dark Mode & Semantic Theme Tokens (`lib/ui/core/app_theme.dart`)

All colors and decoration primitives live in [`lib/ui/core/app_theme.dart`](../lib/ui/core/app_theme.dart). In `v0.5.1+6`, widgets read static constants from `AppTheme` (Light-only). In **Dogfood Sprint 0**, these migrate into a semantic **`ThemeExtension<SnoopPalette>`** supporting both **Light (Warm Cream Paper)** and **Warm Charcoal Dark** themes aligned with [`android/app/src/main/res/values-night/colors.xml`](../android/app/src/main/res/values-night/colors.xml).

### Light Mode Tokens (Current `v0.5.1+6` Baseline)
| Token Category | Token Name | Hex | Role in UI |
| :--- | :--- | :--- | :--- |
| **Hungry State (Warm Amber)** | `hungryPrimary` | `#D97706` | Primary 1-tap feed CTA button, hungry bowl fill, active focus rings |
| | `hungrySurface` | `#FFFBEB` | Hero card background when Snoop needs a meal; preset treat chip fill |
| | `hungryBorder` | `#FCD34D` | Backdrop halo behind hungry Snoop mascot |
| **Fed State (Vibrant Emerald)** | `fedPrimary` | `#059669` | Fed bowl fill, settings save CTA, positive status accents |
| | `fedSurface` | `#ECFDF5` | Hero card background when Snoop is fed; active treat jar pill |
| | `fedBorder` | `#6EE7B7` | Backdrop halo behind happy Snoop mascot |
| **Snoop Character Palette** | `snoopCoatBlack` | `#1E1B18` | Snoop's curly black coat, dark comic banners, Snoop-Cam widget card |
| | `snoopCurlHighlight` | `#3D3732` | Curly fur texture arcs, muzzle shading, bottom-sheet drag handles |
| | `snoopTonguePink` | `#FF6B8B` | Goofy lolling tongue, rosy cheeks, soft "Chonk Alert!" & error banners |
| | `snoopCollarGold` | `#FBBF24` | Collar & dog tag (`SNOOP • 90 LB`), Pack Code pill, Undo & Snoop-Cam accents |
| | `snoopSkyAccent` | `#38BDF8` | Hungry cartoon drool droplet, VIP Sitter pass badge, handsome trait pill |
| **Paper & Ink Neutrals** | `pageBackground` | `#FAF8F5` | Warm storybook paper scaffold background |
| | `creamCard` | `#FFFDF8` | Elevated card, speech bubble, and input surface |
| | `inkDark` | `#1C1917` | Primary typography, `2px–3px` comic outlines, and hard offset shadows |
| | `inkMuted` | `#57534E` | Secondary metadata, timestamps, and helper subtitles |

### Warm Charcoal Dark Mode Tokens (`Sprint 0` `SnoopPalette.dark`)
Matches the `FB-002` Android Home Widget dark palette so switching between the home screen and the app feels seamless:
- **Canvas & Surfaces:** `#161412` scaffold canvas (`pageBackground`), `#26221F` elevated card/speech-bubble surface (`creamCard`), and `#1C1917` inset strips/bars.
- **State Surfaces & Accents:** Subtle warm-amber hero tint (`#2A2115` with `#F59E0B` / `#FBBF24` accents & borders) when hungry; subtle deep-emerald hero tint (`#13261F` with `#10B981` / `#34D399` accents & borders) when fed.
- **Ink & Comic Borders:** `#FAF8F5` primary ink/headlines, `#D6D3D1` secondary muted ink, crisp ink outlines (`#44403C` / state borders on cards, `#0C0A09` or `#1C1917` sticker borders), and `#0C0A09` solid zero-blur offset shadows.
- **Theme Preference Persistence:** Defaults to **`ThemeMode.system`** (following OS Light/Dark automatically) with an explicit **`System / Light / Dark`** selector inside Pack HQ persisted via `shared_preferences`.

### Shared Comic Decoration Helpers
- **`AppTheme.comicCardDecoration(...)`:** Standardized `BoxDecoration` combining `creamCard` (or state surface), crisp border (`borderWidth: 2.5`), rounded corners (`24px` default), and a solid zero-blur offset shadow (`offset: Offset(0, 4)`, `blurRadius: 0`).
- **`AppTheme.comicPillDecoration(...)`:** Stadium-rounded (`borderRadius: 999`) pill container with a `2px` border for meal window badges, collar tags, meal dots, and treat counters.

---

## 3. Typography & Tactile Feel (`Dogfood Sprint 0`)

### Offline-Safe Bundled Typography (`assets/fonts/`)
Replace bare OS system fonts (Roboto / SF Pro) with a bundled two-font pairing in `pubspec.yaml` (`0ms` cold-start load, zero runtime network calls, deterministic widget tests):
- **Display & Comic UI (`Fredoka`):** Chunky, rounded, friendly weight used for screen titles, Hero status headlines, the primary `I FED ...` CTA, meal-window pills, collar tags, sticker badges, and Pack HQ headers.
- **Body & Metadata (`Plus Jakarta Sans`):** High-legibility geometric humanist sans used for timestamps, Belly Log history rows, treat calorie metadata, form inputs, and settings descriptions (`tabularFigures` for countdowns/times).

### Tactile Physics, Haptics & Micro-Delight *(No Sound Effects)*
- **`ComicPressable` 3D Button Physics:** Interactive comic buttons and preset chips animate downward on press (`translateY: +3dp`) while collapsing their hard offset shadow (`shadowOffset: 4 -> 1`), restoring crisply on release.
- **`HapticFeedback`:** Paired tactile feedback via Flutter's built-in `HapticFeedback` (`mediumImpact` on 1-tap Meal Feed / Undo, `lightImpact` on Quick Treat chips / Scoop Holder & Theme toggles) — zero audio effects.
- **Finite Celebrations (`pumpAndSettle()`-Safe):** Logging a meal or treat triggers a quick finite comic sparkle/paw burst and gentle mascot scale bounce (`AnimatedSwitcher` / single-shot finite `AnimationController` — never `.repeat()`).
- **Rotating Witty Snoop Quotes:** Expand the speech bubble beyond two static lines into contextual rotating quips keyed to meal window (*Breakfast / Lunch / Dinner / Late Snack*), time of day (including late-night continuation `00:00–03:59`), **Chonk Alert**, bonus meals, and **Undo**.
- **Branded Comic Loading State:** Replace the bare `CircularProgressIndicator` in [`FeederView`](../lib/ui/features/feeder/views/feeder_view.dart) with a Neo-Brutalist comic Snoop loading card/skeleton.

---

## 4. Mascot & Die-Cut Comic Sticker Art Direction

### Current `v0.5.1+6` Baseline (`CustomPaint`)
Today, Snoop is drawn procedurally in Dart across [`lib/ui/core/snoop_mascot.dart`](../lib/ui/core/snoop_mascot.dart) (`SnoopMascotIllustration`), [`snoop_cartoon_painter.dart`](../lib/ui/core/snoop_cartoon_painter.dart) (`SnoopCartoonPainter`), [`snoop_mini_avatar.dart`](../lib/ui/core/snoop_mini_avatar.dart) (`SnoopMiniAvatar`), and [`comic_speech_bubble.dart`](../lib/ui/core/comic_speech_bubble.dart) (`ComicSpeechBubble`, `FloatingComicSticker`, `SnoopTraitBadges`). This delivered zero-asset first-frame rendering and deterministic `pumpAndSettle()` tests, though a 2-state jet-black vector drawing has limited expression range and dark-surface contrast.

### Target Art Direction (`Sprint 0` + `Phase 0`): Die-Cut Comic Sticker Pack
Transition Snoop's hero portraits and launcher/tag branding to lightweight transparent WebP/PNG **Die-Cut Comic Sticker** illustrations rendered with a crisp **warm-cream vinyl die-cut outer outline + tinted Amber/Emerald comic halo**:
- **Dark-Mode Proof:** The warm-cream die-cut sticker border guarantees jet-black Snoop (`#1E1B18`) pops boldly against both Light Cream (`#FFFBEB` / `#ECFDF5`) and Warm Charcoal (`#1C1917` / `#26221F`) backgrounds.
- **Physical Crossover:** The exact same die-cut sticker artwork translates directly onto physical waterproof vinyl **Snoop Tap Tag** NFC stickers (`Phase 4`).
- **Dynamic Overlays Kept in Flutter:** Keep `ComicSpeechBubble`, `FloatingComicSticker` pills, and the golden collar tag (`${petName.toUpperCase()} ...`) as crisp live Flutter widgets around/below the sticker art so pet names, weights, and partner names stay dynamic.

#### `Dogfood Sprint 0` — Flagship Snoop Art Pack & App Branding
1. **6 Expressive Snoop Mood Stickers:**
   - *Dramatic Starving* (hungry default — pleading puppy eyes, empty bowl)
   - *Food-Coma Happy* (fed default — squinty smile, lolling pink tongue, licked-clean bowl)
   - *Chonk Alert* (over daily treat limit — guilty/proud cheeks, treat crumbs)
   - *Late-Night Sleepy* (after-midnight dinner continuation — cozy yawn/sleepy eyes)
   - *NFC Boop* (Tap-to-Feed confirmation — nose-boop/tag sparkle pose)
   - *Pack HQ Wave* (Pack HQ / onboarding welcome header)
2. **Real App Branding Assets:**
   - **Launcher Icon:** Snoop comic portrait icon for Android adaptive foreground/background (`mipmap-*`), Web `favicon.png` & PWA `Icon-192`/`Icon-512`/`Icon-maskable-*`, and future iOS AppIcon.
   - **Branded Splash Screen:** Warm cream / warm charcoal launch background with centered Snoop sticker badge matching the app theme (`LaunchTheme` + Web loader).
   - **Snoop Tap Tag Art:** Circular vinyl-ready die-cut Snoop sticker graphic used in Pack HQ / Smart Link previews (and later physical stickers).

#### `Phase 0` — Matching Comic Pet Archetypes (Multi-Tenant Onboarding)
When opening the app to arbitrary families in `Phase 0`, let households keep Snoop as the brand mascot or choose a matching die-cut comic pet archetype (`petAvatar` on `Household`, Hungry + Fed pairs in the same `#1C1917` ink + warm-cream die-cut sticker style):
- **Doodle** *(Snoop default)* · **Retriever / Lab** · **Corgi / Shiba** · **Frenchie / Pug** · **Cat**

---

## 5. Responsive Phone, Desktop/Web & Main Screen Hierarchy

The UI must stay balanced and legible across **standard portrait phones** (`360×800`, `375×812`, `390×844`, `412×915`), **wide Desktop/Web monitors**, and Flutter's `800×600` landscape widget-test viewport with zero `RenderFlex` overflows.

### 1. Native-Scale Speech Bubbles (Never Squashed by `FittedBox`)
- **Problem Avoided:** Wrapping the entire `SnoopMascotIllustration` inside a single `FittedBox` caused speech bubble text to scale down below `6px` when constrained vertically.
- **Decision:** `ComicSpeechBubble` is rendered *outside* the illustration `FittedBox` at native widget text scale (`13.5px` on phones, `12.0px` in compact mode, `height: 1.3`). Only the `280×210` mascot canvas sits inside `FittedBox(fit: BoxFit.contain)`.

### 2. Viewport-Height Adaptive Density (`isCompactHeight`)
- `FeederView` inspects `MediaQuery.sizeOf(context).height < 680` (`isCompactHeight`):
  - **Standard Portrait Phones (`height >= 680`):** Hero card uses `20px` padding, `26px` status headlines, `14.5px` subheadlines, `190px` mascot canvas, and `18px`-padded 1-tap CTA button (`17.5px` label), with `14px` section spacing.
  - **Compact / Test Viewports (`height < 680`):** Enables `compact: true` on `SnoopMascotIllustration` (`95px` canvas height) and tightens vertical paddings (`6px` section gaps) so the hero CTA, Undo bar, and history toggle remain directly tappable in `800×600` automated tests.

### 3. Narrow-Screen (`360px`) Horizontal Overflow Guardrails
- **Wrap-First Control Bars:** Multi-element headers use `Wrap` instead of rigid `Row`s (`HeroStatusAndFeedCard` meal-window pill + reset pill + `⚙️ Schedule`, `ScoopHolderCard` chips, and `TreatJarCard` preset rows).
- **Flexible Button Labels:** Hero CTA labels use `FittedBox(fit: BoxFit.scaleDown)` so custom pet names or custom meal window names never clip or truncate on `360px` screens.

### 4. `Sprint 0` Main Screen Declutter & Desktop/Web Framing
- **Hero-First Hierarchy:** Move `HeroStatusAndFeedCard` directly to the top of [`FeederView`](../lib/ui/features/feeder/views/feeder_view.dart) so the 1-tap Feed CTA sits immediately above the fold without scrolling past decorative pills.
- **Today's Meal-Dots Strip:** Add a compact pill strip inside `HeroStatusAndFeedCard` showing every enabled window for the logical day at a glance (e.g., `🥣 Breakfast ✅ • 🍖 Dinner ⏳`).
- **Move Secondary Cards to Pack HQ:** Relocate `SnoopTraitBadges` (`90 lb Black Labradoodle`, `100% Handsome`, `Professional Goofball`) and `HomeWidgetPreviewCard` (`SNOOP-CAM`) from the main scroll feed into [`OnboardingSheet`](../lib/ui/features/onboarding/views/onboarding_sheet.dart) (**Pack HQ**) alongside [`ScoopHolderCard`](../lib/ui/features/onboarding/widgets/scoop_holder_card.dart) (`FB-001`).
- **Centered Desktop/Web Column:** Constrain the main `FeederView` scroll body (and pinned banners) on wide viewports (`> 560px`) inside a centered `~520px` max-width storybook column so `whofedsnoop.com` reads cleanly on laptops and large monitors.

---

## 6. Feature-Level UX & Interaction Decisions (Synced to `v0.5.1+6`)

```mermaid
flowchart TD
    AppBar["AppBar: SnoopMiniAvatar + 'Pack: CODE' Pill"] --> PackHQ["OnboardingSheet ('Pack HQ')"]
    PackHQ --> ScoopHolder["ScoopHolderCard + Theme Toggle"]
    PackHQ --> BadgesPreview["SnoopTraitBadges + 'SNOOP-CAM' Preview"]
    PackHQ --> ScheduleSheet["HouseholdSettingsSheet (1–6 Meal Windows & Treat Goal)"]
    PackHQ --> SmartLinks["PackHqSmartLinksSection (Invite, NFC Tag, VIP Sitter)"]
    FeederView["FeederView (Centered ~520px Max-Width Column)"] --> PinnedBanners["FeederPinnedBanners (Errors + Partner Push)"]
    FeederView --> HeroCard["HeroStatusAndFeedCard (Meal-Dots + Mascot + 1-Tap CTA)"]
    HeroCard --> UndoBar["UndoBar (10s LIFO Countdown Stack)"]
    FeederView --> TreatJar["TreatJarCard (Presets + CustomTreatSheet + Chonk Alert)"]
    FeederView --> BellyLog["RecentHistorySection (7-Day Belly Log + All/Meals/Treats Filter)"]
```

### 1. Hero Status Card & Double-Feeding Protection ([`HeroStatusAndFeedCard`](../lib/ui/features/feeder/widgets/hero_status_and_feed_card.dart))
- **Hungry State:** Displays a prominent amber 3D comic button (`I FED {PET} {WINDOW}`). One tap logs the meal for the active Scoop Holder, syncs the Android Home Screen Widget, and notifies the household.
- **Fed State:** Immediately locks the primary button (`ALREADY FED ({MEMBER})`) to prevent accidental double-feeding, while exposing a lightweight secondary text action (`🥣 Gave an extra scoop of kibble? Log bonus meal`) for intentional extra portions.

### 2. 10-Second LIFO Undo Stack ([`UndoBar`](../lib/ui/features/feeder/widgets/feeder_banners.dart))
- `FeederViewModel` maintains a Last-In-First-Out (LIFO) undo stack with a 10-second countdown timer. If a user logs a regular meal and then logs a bonus meal or treat, tapping **`UNDO`** reverts the most recent entry first and restores the previous entry to the Undo bar (preserving the Undo item if deletion fails, per `FB-006`).

### 3. Snoop's Treat Jar & Soft "Chonk Alert!" ([`TreatJarCard`](../lib/ui/features/treats/views/treat_jar_card.dart))
- **1-Tap Presets + Custom Sheet:** Provides 1-tap comic pills matching [`TreatPreset`](../lib/domain/models/treat_event.dart) (`🦴 Training Treat 15c`, `🪥 Dental Chew 85c`, `🥜 PB Kong 120c`, `🍪 Crunchy Biscuit 45c`) plus a `+ Custom` bottom sheet (`CustomTreatSheet`) with a `1x..10x` portion stepper, kcal input, and optional note.
- **Non-Blocking Over-Limit Warning:** When Snoop exceeds his daily treat goal (`dailyTreatLimit`, default `4`), the allowance pill turns pink (`⚠️ 5 / 4 TREATS • CHONK ALERT!`) and a soft warning banner appears. Crucially, preset chips remain enabled—blocking the UI would discourage partners from logging extra treats honestly.

### 4. Customizable Meal Windows & 24h Cycle Preview ([`HouseholdSettingsSheet`](../lib/ui/features/settings/views/household_settings_sheet.dart))
- Accessible from **Pack HQ**, the Hero header `⚙️ Schedule` pill, or the Treat Jar's tune icon, allowing households to configure `1..6` daily meal windows (presets for `Breakfast`, `Lunch`, `Dinner`, `Late Snack`, or custom labels/emojis) and adjust the daily treat allowance (`1..20`).
- **Live 24-Hour Cycle Preview (`CyclePreviewCard`):** A dark comic card (`snoopCoatBlack` with `snoopCollarGold` border) dynamically computes and displays the exact time span of every enabled window and explains how late-night checks before the first morning window wrap to the previous evening's logical date.
- **Non-Destructive Schedule Edits:** If a user disables or deletes a window that was *already logged today*, a warm amber notice (`schedule_logged_today_notice`) reassures them that today's recorded feeding event remains preserved in the 7-Day Belly Log.

### 5. Snoop's Pack HQ, Collectible Smart Passes & Visible Error UX ([`OnboardingSheet`](../lib/ui/features/onboarding/views/onboarding_sheet.dart))
- **Scoop Holder Persistence (`FB-001`):** One-time *"Who holds this phone?"* dialog (`ScoopHolderPromptDialog`) on unbound devices plus Pack HQ switching via `ScoopHolderCard`.
- **Collectible Smart Passes (`PackHqSmartLinksSection`):** Color-coded `SmartPassCard` tiles with inline confirmation (`copiedBannerKey`):
  - **`PACK INVITE`** (`https://whofedsnoop.com/join/{CODE}`) — Warm Amber accent
  - **`KIBBLE BIN`** (`https://whofedsnoop.com/tap/{ID}` → upgrading to `/t/{TAG_TOKEN}` in `Dogfood Sprint 2`) — Vibrant Emerald accent
  - **`VIP SITTER`** (`https://whofedsnoop.com/s/{TOKEN}`) — Sky Blue & Snoop Black accent
- **App-Wide Visible Errors & Guards (`FB-006`):** Pinned `FeederPinnedBanners` above the scroll view, floating `SnackBar`s for errors and offscreen Undo logs, `FeederEmptyStateScaffold` with `Retry` when `household == null`, inline error feedback inside modals without wiping user inputs on failure, and double-tap submit guards (`_isSubmitting` / `_didPop`) across sheets.

---

## 7. Verification & Regression Guardrails

Every design, layout, and interaction invariant is verified by modular widget tests in `test/ui/`:
- [`test/ui/feeder_view_core_test.dart`](../test/ui/feeder_view_core_test.dart): 1-tap meal logging, 10s LIFO undo, partner feed banners, lazy Belly Log history, `/tap` & `/s` deep links, mascot state transitions, schedule modal routing, and `360×800`–`412×915` responsive typography.
- [`test/ui/feeder_view_treats_history_and_prompt_test.dart`](../test/ui/feeder_view_treats_history_and_prompt_test.dart): `TreatJarCard` + LIFO undo, 7-day Belly Log filters, `ErrorBanner` & floating snackbars, empty-state retry, `360×640`–`412×915` overflow checks, and `FB-001` Scoop Holder prompt & cold-restart persistence.
- [`test/ui/treat_jar_card_test.dart`](../test/ui/treat_jar_card_test.dart): Preset chips, `CustomTreatSheet` validation & inline error preservation, "Chonk Alert!" over-limit banners, treat row deletion, and `360×800`–`412×915` layout.
- [`test/ui/household_settings_sheet_test.dart`](../test/ui/household_settings_sheet_test.dart): Live 24-hour cycle preview, preset/custom window creation up to 6 slots, minimum 15-minute gap validation, logged-today safety notices, save error preservation, and `360×800`–`412×915` layout.
- [`test/ui/onboarding_sheet_test.dart`](../test/ui/onboarding_sheet_test.dart): Pack HQ mode switching, schedule/treat summary card routing, smart-link clipboard copy + inline banner, inline error handling, and double-tap submission guards.
- [`test/ui/onboarding_scoop_holder_and_layout_test.dart`](../test/ui/onboarding_scoop_holder_and_layout_test.dart): Pack HQ Scoop Holder switching/custom name/sync and `360×640`–`412×915` Pack HQ & settings overflow checks.
