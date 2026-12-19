import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:who_fed_snoop/domain/models/pet_avatar.dart';
import 'package:who_fed_snoop/ui/core/app_theme.dart';
import 'package:who_fed_snoop/ui/core/comic_pressable.dart';
import 'package:who_fed_snoop/ui/core/pet_archetype_picker.dart';

void main() {
  group('PetAvatar', () {
    test(
      'defines all five archetypes with unique ids and expected metadata',
      () {
        expect(PetAvatar.values.map((avatar) => avatar.id).toList(), <String>[
          'doodle',
          'retriever',
          'corgi',
          'frenchie',
          'cat',
        ]);
        expect(PetAvatar.doodle.displayName, 'Doodle');
        expect(PetAvatar.retriever.displayName, 'Retriever / Lab');
        expect(PetAvatar.corgi.displayName, 'Corgi / Shiba');
        expect(PetAvatar.frenchie.displayName, 'Frenchie / Pug');
        expect(PetAvatar.cat.displayName, 'Cat');

        expect(PetAvatar.doodle.shortSpecies, 'Doodle');
        expect(PetAvatar.retriever.shortSpecies, 'Retriever');
        expect(PetAvatar.corgi.shortSpecies, 'Corgi');
        expect(PetAvatar.frenchie.shortSpecies, 'Frenchie');
        expect(PetAvatar.cat.shortSpecies, 'Cat');

        for (final avatar in PetAvatar.values) {
          expect(avatar.id, avatar.name);
          expect(avatar.emoji, isNotEmpty);
          expect(avatar.isCat, avatar == PetAvatar.cat);
        }
      },
    );

    test('resolves expected asset paths for doodle and custom archetypes', () {
      expect(
        PetAvatar.doodle.hungryAssetPath,
        'assets/art/snoop/snoop_hungry.webp',
      );
      expect(PetAvatar.doodle.fedAssetPath, 'assets/art/snoop/snoop_fed.webp');

      for (final avatar in <PetAvatar>[
        PetAvatar.retriever,
        PetAvatar.corgi,
        PetAvatar.frenchie,
        PetAvatar.cat,
      ]) {
        expect(
          avatar.hungryAssetPath,
          'assets/art/pets/${avatar.id}_hungry.webp',
        );
        expect(avatar.fedAssetPath, 'assets/art/pets/${avatar.id}_fed.webp');
      }
    });

    test(
      'fromId parses case-insensitively with whitespace and defaults to doodle',
      () {
        expect(PetAvatar.fromId('doodle'), PetAvatar.doodle);
        expect(PetAvatar.fromId('RETRIEVER'), PetAvatar.retriever);
        expect(PetAvatar.fromId('  Corgi  '), PetAvatar.corgi);
        expect(PetAvatar.fromId('Frenchie'), PetAvatar.frenchie);
        expect(PetAvatar.fromId('cAt'), PetAvatar.cat);

        expect(PetAvatar.fromId(null), PetAvatar.doodle);
        expect(PetAvatar.fromId(''), PetAvatar.doodle);
        expect(PetAvatar.fromId('   '), PetAvatar.doodle);
        expect(PetAvatar.fromId('hamster'), PetAvatar.doodle);
      },
    );

    test(
      'assetPathFor respects snoopMoodAssetPath only for doodle when non-empty',
      () {
        const moodPath = 'assets/art/snoop/snoop_nfc_boop.webp';

        expect(
          PetAvatar.doodle.assetPathFor(
            isFed: false,
            snoopMoodAssetPath: moodPath,
          ),
          moodPath,
        );
        expect(
          PetAvatar.doodle.assetPathFor(
            isFed: true,
            snoopMoodAssetPath: moodPath,
          ),
          moodPath,
        );
        expect(
          PetAvatar.doodle.assetPathFor(isFed: false, snoopMoodAssetPath: ''),
          PetAvatar.doodle.hungryAssetPath,
        );
        expect(
          PetAvatar.doodle.assetPathFor(isFed: true),
          PetAvatar.doodle.fedAssetPath,
        );

        for (final avatar in <PetAvatar>[
          PetAvatar.retriever,
          PetAvatar.corgi,
          PetAvatar.frenchie,
          PetAvatar.cat,
        ]) {
          expect(
            avatar.assetPathFor(isFed: false, snoopMoodAssetPath: moodPath),
            avatar.hungryAssetPath,
          );
          expect(
            avatar.assetPathFor(isFed: true, snoopMoodAssetPath: moodPath),
            avatar.fedAssetPath,
          );
        }
      },
    );
  });

  group('PetArchetypePicker', () {
    Widget buildHarness({
      required ThemeData theme,
      required PetAvatar selected,
      required ValueChanged<PetAvatar> onSelected,
      bool enabled = true,
      double horizontalPadding = 20,
    }) {
      return MaterialApp(
        theme: theme,
        home: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: 12,
              ),
              child: PetArchetypePicker(
                selected: selected,
                onSelected: onSelected,
                enabled: enabled,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets(
      'selects every archetype option and highlights selected border',
      (tester) async {
        final selections = <PetAvatar>[];
        var current = PetAvatar.doodle;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) => buildHarness(
              theme: AppTheme.lightTheme,
              selected: current,
              onSelected: (avatar) {
                selections.add(avatar);
                setState(() => current = avatar);
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        for (final avatar in PetAvatar.values) {
          final tileFinder = find.byKey(
            ValueKey<String>('pet_archetype_${avatar.id}'),
          );
          expect(tileFinder, findsOneWidget);

          final size = tester.getSize(tileFinder);
          expect(size.width, greaterThanOrEqualTo(48));
          expect(size.height, greaterThanOrEqualTo(48));

          await tester.tap(tileFinder);
          await tester.pumpAndSettle();

          final selectedTile = tester.widget<ComicPressable>(tileFinder);
          expect(selectedTile.borderColor, SnoopPalette.light.collarGold);
          expect(selectedTile.shadowOffset, 4.0);
        }

        expect(selections, PetAvatar.values);
      },
    );

    testWidgets('ignores taps when disabled', (tester) async {
      PetAvatar? tapped;

      await tester.pumpWidget(
        buildHarness(
          theme: AppTheme.lightTheme,
          selected: PetAvatar.doodle,
          onSelected: (avatar) => tapped = avatar,
          enabled: false,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('pet_archetype_cat')));
      await tester.pumpAndSettle();

      expect(tapped, isNull);
    });

    for (final entry in <({String label, ThemeData theme, Size size})>[
      (
        label: 'light 360x800',
        theme: AppTheme.lightTheme,
        size: const Size(360, 800),
      ),
      (
        label: 'dark 360x800',
        theme: AppTheme.darkTheme,
        size: const Size(360, 800),
      ),
      (
        label: 'light 360x640',
        theme: AppTheme.lightTheme,
        size: const Size(360, 640),
      ),
      (
        label: 'dark 360x640',
        theme: AppTheme.darkTheme,
        size: const Size(360, 640),
      ),
    ]) {
      testWidgets('renders without overflow in ${entry.label}', (tester) async {
        tester.view.physicalSize = entry.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          buildHarness(
            theme: entry.theme,
            selected: PetAvatar.corgi,
            onSelected: (_) {},
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey<String>('pet_archetype_corgi')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('pet_archetype_cat')),
          findsOneWidget,
        );
      });
    }
  });
}
