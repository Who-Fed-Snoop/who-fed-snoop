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
  group('SnoopQuoteEngine pet archetype decoupling & copy invariants', () {
    test('classic Snoop uses warm, meal-aware lines without weight spam', () {
      final hungry = SnoopQuoteEngine.quoteFor(
        isFed: false,
        mood: SnoopMood.hungry,
        mealLabel: 'Breakfast',
        windowDate: '2026-11-08',
        windowId: 'breakfast',
        overrideIndex: 0,
      );
      expect(
        hungry,
        equals('I can hear the scoop from anywhere. Is it breakfast yet?'),
      );

      final fed = SnoopQuoteEngine.quoteFor(
        isFed: true,
        mood: SnoopMood.fed,
        mealLabel: 'Dinner',
        windowDate: '2026-11-08',
        windowId: 'dinner',
        fedByName: 'Ashley',
        overrideIndex: 0,
      );
      expect(fed, equals('Ashley came through. Best dinner ever.'));

      final fedSolo = SnoopQuoteEngine.quoteFor(
        isFed: true,
        mood: SnoopMood.fed,
        mealLabel: 'Dinner',
        windowDate: '2026-11-08',
        windowId: 'dinner',
        overrideIndex: 0,
      );
      expect(fedSolo, equals('Best dinner ever. Going to find a warm floor.'));

      final extraDinner = SnoopQuoteEngine.quoteFor(
        isFed: true,
        mood: SnoopMood.fed,
        mealLabel: 'Dinner',
        windowDate: '2026-11-08',
        windowId: 'dinner',
        isExtraMeal: true,
        overrideIndex: 0,
      );
      expect(extraDinner.toLowerCase(), isNot(contains('breakfast')));
      expect(extraDinner, contains('dinner'));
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
          for (var idx = 0; idx < 6; idx++) {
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
      'cats receive deadpan cat quotes with zero dog or kibble-doodle wording',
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
          for (var idx = 0; idx < 6; idx++) {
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
        expect(allQuotes.any((q) => q.contains('biscuit')), isTrue);
        expect(allQuotes.any((q) => q.contains('bottom of the bowl')), isTrue);
      },
    );

    test('enforces copy invariants across every voice, mood, flag, meal, giver, and pool slot', () {
      const voices = <(String, PetAvatar, bool, String)>[
        ('classic_snoop', PetAvatar.doodle, true, 'Snoop'),
        ('generic_dog', PetAvatar.retriever, false, 'Biscuit'),
        ('cat', PetAvatar.cat, false, 'Mochi'),
      ];
      const moods = <SnoopMood>[
        SnoopMood.hungry,
        SnoopMood.lateNightSleepy,
        SnoopMood.fed,
        SnoopMood.nfcBoop,
      ];
      const meals = <String>['Breakfast', 'Dinner'];
      const givers = <String?>[null, 'Ashley'];
      final awkwardThanksPattern = RegExp(
        r'Thanks,\s+\w+\s+for',
        caseSensitive: false,
      );
      const bannedSubstrings = <String>[
        'belly status',
        'taste tester',
        'my lawyer',
        'never heard of her',
        'doodle noises',
        'nap time unlocked',
        'wasting away',
        'dream come true',
        'pure happiness',
      ];

      for (final (voiceName, avatar, isClassic, petName) in voices) {
        for (final mood in moods) {
          final isFed = mood == SnoopMood.fed || mood == SnoopMood.nfcBoop;
          for (final isExtraMeal in const <bool>[false, true]) {
            for (final isChonkAlert in const <bool>[false, true]) {
              for (final giver in givers) {
                for (final mealLabel in meals) {
                  final seen = <String>{};
                  final forbiddenMeal = mealLabel == 'Breakfast' ? 'dinner' : 'breakfast';
                  for (var idx = 0; idx < 6; idx++) {
                    final quote = SnoopQuoteEngine.quoteFor(
                      isFed: isFed,
                      mood: mood,
                      mealLabel: mealLabel,
                      windowDate: '2026-11-10',
                      windowId: mealLabel.toLowerCase(),
                      fedByName: giver,
                      isExtraMeal: isExtraMeal,
                      isChonkAlert: isChonkAlert,
                      overrideIndex: idx,
                      petAvatar: avatar,
                      isClassicSnoop: isClassic,
                      petName: petName,
                    );
                    final ctx = '$voiceName/$mood/extra=$isExtraMeal/'
                        'chonk=$isChonkAlert/giver=$giver/$mealLabel/$idx: $quote';
                    final lower = quote.toLowerCase();

                    expect(quote.trim(), isNotEmpty, reason: ctx);
                    expect(quote.length, lessThanOrEqualTo(80), reason: ctx);
                    expect(lower, isNot(contains(forbiddenMeal)), reason: ctx);
                    expect(
                      awkwardThanksPattern.hasMatch(quote),
                      isFalse,
                      reason: ctx,
                    );
                    expect(quote, isNot(contains('  ')), reason: ctx);
                    expect(quote.startsWith('"'), isFalse, reason: ctx);
                    expect(quote.endsWith('"'), isFalse, reason: ctx);
                    expect(quote, isNot(contains('*')), reason: ctx);
                    for (final banned in bannedSubstrings) {
                      expect(lower, isNot(contains(banned)), reason: ctx);
                    }
                    if (!isClassic) {
                      expect(lower, isNot(contains('90 lb')), reason: ctx);
                      expect(lower, isNot(contains('90-lb')), reason: ctx);
                      expect(lower, isNot(contains('89.9')), reason: ctx);
                      expect(lower, isNot(contains('doodle')), reason: ctx);
                    }
                    expect(
                      seen.add(quote),
                      isTrue,
                      reason: 'Duplicate in $ctx',
                    );
                  }
                }
              }
            }
          }
        }
      }
    });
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
          final window = ActiveMealWindow.forTime(
            now,
            schedule: const MealSchedule(),
          );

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
          expect(
            (heroImage as AssetImage).assetName,
            'assets/art/pets/cat_hungry.webp',
          );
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
