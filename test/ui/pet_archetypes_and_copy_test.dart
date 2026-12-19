import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:who_fed_snoop/domain/models/household.dart';
import 'package:who_fed_snoop/domain/models/meal_window.dart';
import 'package:who_fed_snoop/domain/models/pet_avatar.dart';
import 'package:who_fed_snoop/ui/core/app_theme.dart';
import 'package:who_fed_snoop/ui/core/snoop_art.dart';
import 'package:who_fed_snoop/ui/core/snoop_mascot.dart';
import 'package:who_fed_snoop/ui/features/feeder/widgets/feeder_app_bar.dart';
import 'package:who_fed_snoop/ui/features/feeder/widgets/hero_status_and_feed_card.dart';
import 'package:who_fed_snoop/ui/features/feeder/widgets/sitter_care_notes_banner.dart';

void main() {
  group('SnoopQuoteEngine pet archetype decoupling', () {
    test('preserves classic Snoop quotes verbatim for classic doodle', () {
      final hungry = SnoopQuoteEngine.quoteFor(
        isFed: false,
        mood: SnoopMood.hungry,
        mealLabel: 'Breakfast',
        windowDate: '2026-11-08',
        windowId: 'breakfast',
        overrideIndex: 0,
      );
      expect(hungry, contains('89.9 lbs'));

      final fed = SnoopQuoteEngine.quoteFor(
        isFed: true,
        mood: SnoopMood.fed,
        mealLabel: 'Dinner',
        windowDate: '2026-11-08',
        windowId: 'dinner',
        fedByName: 'Ashley',
        overrideIndex: 0,
      );
      expect(fed, contains('90 lbs'));
      expect(fed, contains('Ashley'));

      final doodleMoodLine = SnoopQuoteEngine.quoteFor(
        isFed: false,
        mood: SnoopMood.hungry,
        mealLabel: 'Dinner',
        windowDate: '2026-11-08',
        windowId: 'dinner',
        overrideIndex: 3,
      );
      expect(doodleMoodLine.toLowerCase(), contains('doodle'));
    });

    test(
      'non-Snoop dogs use weight-neutral comic dog quotes across all moods',
      () {
        final scenarios = <(bool, SnoopMood, bool, bool)>[
          (false, SnoopMood.hungry, false, false),
          (false, SnoopMood.lateNightSleepy, false, false),
          (false, SnoopMood.hungry, false, true),
          (true, SnoopMood.fed, false, false),
          (true, SnoopMood.fed, true, false),
          (true, SnoopMood.nfcBoop, false, false),
        ];

        for (final (isFed, mood, isExtra, isChonk) in scenarios) {
          for (var idx = 0; idx < 4; idx++) {
            final quote = SnoopQuoteEngine.quoteFor(
              isFed: isFed,
              mood: mood,
              mealLabel: 'Dinner',
              windowDate: '2026-11-10',
              windowId: 'dinner',
              fedByName: 'Sam',
              isExtraMeal: isExtra,
              isChonkAlert: isChonk,
              overrideIndex: idx,
              petAvatar: PetAvatar.retriever,
              isClassicSnoop: false,
              petName: 'Biscuit',
            );
            final lower = quote.toLowerCase();
            expect(lower, isNot(contains('90 lb')), reason: quote);
            expect(lower, isNot(contains('90-lb')), reason: quote);
            expect(lower, isNot(contains('89.9')), reason: quote);
            expect(lower, isNot(contains('doodle')), reason: quote);
          }
        }
      },
    );

    test(
      'cats receive cheeky cat quotes with zero dog or kibble-doodle wording',
      () {
        final scenarios = <(bool, SnoopMood, bool, bool)>[
          (false, SnoopMood.hungry, false, false),
          (false, SnoopMood.lateNightSleepy, false, false),
          (false, SnoopMood.hungry, false, true),
          (true, SnoopMood.fed, false, false),
          (true, SnoopMood.fed, true, false),
          (true, SnoopMood.nfcBoop, false, false),
        ];

        final allQuotes = <String>[];
        for (final (isFed, mood, isExtra, isChonk) in scenarios) {
          for (var idx = 0; idx < 4; idx++) {
            final quote = SnoopQuoteEngine.quoteFor(
              isFed: isFed,
              mood: mood,
              mealLabel: 'Dinner',
              windowDate: '2026-11-10',
              windowId: 'dinner',
              fedByName: 'Maya',
              isExtraMeal: isExtra,
              isChonkAlert: isChonk,
              overrideIndex: idx,
              petAvatar: PetAvatar.cat,
              isClassicSnoop: false,
              petName: 'Mochi',
            );
            allQuotes.add(quote.toLowerCase());
            final lower = quote.toLowerCase();
            expect(lower, isNot(contains('dog')), reason: quote);
            expect(lower, isNot(contains('puppy')), reason: quote);
            expect(lower, isNot(contains('doodle')), reason: quote);
            expect(lower, isNot(contains('kibble')), reason: quote);
            expect(lower, isNot(contains('tail wag')), reason: quote);
            expect(lower, isNot(contains('90 lb')), reason: quote);
            expect(lower, isNot(contains('89.9')), reason: quote);
          }
        }

        expect(allQuotes.any((q) => q.contains('purr')), isTrue);
        expect(allQuotes.any((q) => q.contains('biscuits')), isTrue);
        expect(
          allQuotes.any((q) => q.contains('literally never been fed')),
          isTrue,
        );
      },
    );
  });

  group('SnoopMascotIllustration & SnoopMiniAvatar', () {
    String? assetNameOf(WidgetTester tester, Finder finder) {
      final image = tester.widget<Image>(finder).image;
      return image is AssetImage ? image.assetName : null;
    }

    testWidgets(
      'resolves collar tags, assets, and semantic labels per archetype',
      (WidgetTester tester) async {
        // Classic Snoop doodle keeps sleepy mood sticker + 90 LB collar tag.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(
              body: SnoopMascotIllustration(
                isFed: false,
                mealLabel: 'Breakfast',
                mood: SnoopMood.lateNightSleepy,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('SNOOP • 90 LB'), findsOneWidget);
        expect(
          assetNameOf(tester, find.byType(Image)),
          SnoopMood.lateNightSleepy.assetPath,
        );

        // Non-Snoop dog with weight uses custom collar tag & retriever asset.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(
              body: SnoopMascotIllustration(
                isFed: true,
                mealLabel: 'Dinner',
                petName: 'Biscuit',
                petAvatar: PetAvatar.retriever,
                weightLbs: 55,
                isClassicSnoop: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('BISCUIT • 55 LB'), findsOneWidget);
        expect(
          assetNameOf(tester, find.byType(Image)),
          'assets/art/pets/retriever_fed.webp',
        );
        expect(
          tester.widget<Image>(find.byType(Image)).semanticLabel,
          contains('Biscuit'),
        );

        // Cat without weight omits LB and uses cat-specific labels & hungry asset.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: const Scaffold(
              body: SnoopMascotIllustration(
                isFed: false,
                mealLabel: 'Dinner',
                petName: 'Mochi',
                petAvatar: PetAvatar.cat,
                isClassicSnoop: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('MOCHI'), findsOneWidget);
        expect(find.text('🐟 FEED ME?'), findsOneWidget);
        expect(find.text('🥣 EMPTY BOWL'), findsOneWidget);
        expect(
          assetNameOf(tester, find.byType(Image)),
          'assets/art/pets/cat_hungry.webp',
        );
        expect(find.textContaining('89.9'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('SnoopMiniAvatar switches sticker assets and semantic label', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: SnoopMiniAvatar(
              isHappy: false,
              petAvatar: PetAvatar.corgi,
              isClassicSnoop: false,
              petName: 'Waffles',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        assetNameOf(tester, find.byType(Image)),
        'assets/art/pets/corgi_hungry.webp',
      );
      expect(
        tester.widget<Image>(find.byType(Image)).semanticLabel,
        'Waffles looking hungry',
      );
    });
  });

  group(
    'buildFeederAppBar, HeroStatusAndFeedCard, and SitterCareNotesBanner',
    () {
      testWidgets(
        'AppBar renders custom subtitle, pet avatar, and VIP SITTER pill',
        (WidgetTester tester) async {
          tester.view.physicalSize = const Size(360, 800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: Builder(
                builder: (context) => Scaffold(
                  appBar: buildFeederAppBar(
                    context: context,
                    petName: 'Biscuit',
                    joinCode: 'ABCD23',
                    isFed: true,
                    packHqButtonKey: const Key('pack_hq_btn'),
                    onOpenPackHq: () {},
                    petAvatar: PetAvatar.retriever,
                    subtitle: 'Golden Retriever',
                    isSitterMode: true,
                    isDemoMode: true,
                  ),
                  body: const SizedBox.shrink(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Who Fed Biscuit?'), findsOneWidget);
          expect(
            find.text('Golden Retriever • Belly Tracker • Demo'),
            findsOneWidget,
          );
          expect(find.textContaining('90 lb Black Labradoodle'), findsNothing);
          expect(find.text('VIP SITTER'), findsOneWidget);
          expect(find.text('Pack: ABCD23'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'HeroStatusAndFeedCard hides Schedule button when canEditSettings is false',
        (WidgetTester tester) async {
          final now = DateTime(2026, 11, 8, 9, 30);
          final household = Household(
            id: 'household_cat_01',
            joinCode: 'MEOW42',
            petName: 'Mochi',
            petAvatar: PetAvatar.cat,
            weightLbs: 11,
            createdAt: now,
            members: const <String, HouseholdMember>{},
          );
          final window = ActiveMealWindow.forTime(now, schedule: const MealSchedule());

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: HeroStatusAndFeedCard(
                    household: household,
                    window: window,
                    currentFeeding: null,
                    isFed: false,
                    isLoggingMeal: false,
                    isCompactHeight: false,
                    activeMemberName: 'Sitter Sam',
                    canEditSettings: false,
                    onTapFeed: () {},
                    onTapExtraMeal: () {},
                    onOpenSchedule: () {},
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(HeroStatusAndFeedCard.openScheduleButtonKey),
            findsNothing,
          );
          expect(find.text('MOCHI • 11 LB'), findsOneWidget);
          final heroImage = tester.widget<Image>(find.byType(Image)).image;
          expect((heroImage as AssetImage).assetName, 'assets/art/pets/cat_hungry.webp');
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'SitterCareNotesBanner renders cleanly in Light and Dark at 360x800 and 360x640',
        (WidgetTester tester) async {
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          const cases = <(Size, ThemeMode)>[
            (Size(360, 800), ThemeMode.light),
            (Size(360, 640), ThemeMode.dark),
          ];

          for (final (size, mode) in cases) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;

            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: mode,
                home: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SitterCareNotesBanner(
                      petName: 'Mochi',
                      careNotes: '1/2 cup wet food AM/PM. No chicken treats — sensitive tummy!',
                      compact: size.height < 680,
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.byKey(SitterCareNotesBanner.bannerKey), findsOneWidget);
            expect(find.text('Care & Portion Notes'), findsOneWidget);
            expect(find.text('FOR MOCHI'), findsOneWidget);
            expect(find.textContaining('sensitive tummy'), findsOneWidget);
            expect(tester.takeException(), isNull);
          }

          // Empty careNotes collapses cleanly.
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: const Scaffold(
                body: SitterCareNotesBanner(petName: 'Mochi', careNotes: '   '),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(SitterCareNotesBanner.bannerKey), findsNothing);
        },
      );
    },
  );
}
