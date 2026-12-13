import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:who_fed_snoop/data/repositories/household_repository.dart';
import 'package:who_fed_snoop/data/services/nfc_tag_writer_service.dart';
import 'package:who_fed_snoop/data/services/widget_sync_service.dart';
import 'package:who_fed_snoop/domain/models/nfc_tag.dart';
import 'package:who_fed_snoop/main.dart';
import 'package:who_fed_snoop/ui/core/app_theme.dart';
import 'package:who_fed_snoop/ui/features/feeder/view_models/feeder_view_model.dart';
import 'package:who_fed_snoop/ui/features/feeder/widgets/claim_nfc_tag_dialog.dart';
import 'package:who_fed_snoop/ui/features/onboarding/views/nfc_sticker_writer_sheet.dart';
import 'package:who_fed_snoop/ui/features/onboarding/widgets/pack_hq_nfc_writer_card.dart';

class _UiFakeNfcHardwareAdapter implements NfcHardwareAdapter {
  _UiFakeNfcHardwareAdapter({required this.available});

  final bool available;

  @override
  Future<bool> isNfcAvailable() async => available;

  @override
  Future<void> writeUriRecord({
    required Uri uri,
    required void Function() onReadyToScan,
  }) async {
    onReadyToScan();
    await Future<void>.delayed(Duration.zero);
  }

  @override
  Future<void> cancelSession() async {}
}

void main() {
  group('Sprint 2 NFC Dialog & Pack HQ Writer Sheet UI (Light & Dark, 360px)', () {
    testWidgets(
      'unclaimed /t scan opens ClaimNfcTagDialog in WhoFedSnoopApp and links + logs Breakfast',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fixedNow = DateTime(2026, 11, 8, 9, 10);
        final repo = InMemoryHouseholdRepository(initialClock: fixedNow);
        final vm = FeederViewModel(
          repository: repo,
          widgetSyncService: WidgetSyncService(),
          clock: () => fixedNow,
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(WhoFedSnoopApp(viewModel: vm));
        await tester.pumpAndSettle();

        await vm.handleIncomingUri(Uri.parse('https://whofedsnoop.com/t/NEWSTICKER1'));
        await tester.pumpAndSettle();

        expect(find.byKey(ClaimNfcTagDialog.dialogKey), findsOneWidget);
        expect(find.textContaining('Tag ID: NEWSTICKER1'), findsOneWidget);

        await tester.tap(find.byKey(ClaimNfcTagDialog.claimAndFeedButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(ClaimNfcTagDialog.dialogKey), findsNothing);
        expect(vm.isCurrentWindowFed, isTrue);
        expect(vm.partnerNotificationBanner, contains('Linked Snoop Tap Tag'));
        expect(
          await repo.lookupNfcTag(
            tagToken: 'NEWSTICKER1',
            requestingUid: InMemoryHouseholdRepository.keniUid,
          ),
          isA<NfcTagFound>(),
        );

        await tester.pumpWidget(const SizedBox.shrink());
        vm.dispose();
      },
    );

    testWidgets(
      'PackHqNfcWriterCard opens NfcStickerWriterSheet and programs blank sticker at 360x800 Light',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fixedNow = DateTime(2026, 11, 8, 9, 15);
        final repo = InMemoryHouseholdRepository(initialClock: fixedNow);
        final writer = NfcTagWriterService(
          repository: repo,
          hardwareAdapter: _UiFakeNfcHardwareAdapter(available: true),
          tokenGenerator: () => 'WRITER0001',
        );
        final vm = FeederViewModel(
          repository: repo,
          widgetSyncService: WidgetSyncService(),
          nfcTagWriterService: writer,
          clock: () => fixedNow,
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: PackHqNfcWriterCard(viewModel: vm),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(PackHqNfcWriterCard.cardKey), findsOneWidget);
        await tester.tap(find.byKey(PackHqNfcWriterCard.programButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(NfcStickerWriterSheet.sheetKey), findsOneWidget);
        expect(find.byKey(NfcStickerWriterSheet.startWriteButtonKey), findsOneWidget);

        await tester.tap(find.byKey(NfcStickerWriterSheet.startWriteButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(NfcStickerWriterSheet.programmedUriTextKey), findsOneWidget);
        expect(find.text('https://whofedsnoop.com/t/WRITER0001'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        vm.dispose();
      },
    );

    testWidgets(
      'ClaimNfcTagDialog & NfcStickerWriterSheet copy-fallback fit compact 360x640 Dark mode without overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fixedNow = DateTime(2026, 11, 8, 9, 20);
        final repo = InMemoryHouseholdRepository(initialClock: fixedNow);
        final writer = NfcTagWriterService(
          repository: repo,
          hardwareAdapter: _UiFakeNfcHardwareAdapter(available: false),
          tokenGenerator: () => 'COPYONLY01',
        );
        final vm = FeederViewModel(
          repository: repo,
          widgetSyncService: WidgetSyncService(),
          nfcTagWriterService: writer,
          clock: () => fixedNow,
        );
        addTearDown(repo.dispose);

        String? copiedText;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (MethodCall methodCall) async {
            if (methodCall.method == 'Clipboard.setData') {
              final args = methodCall.arguments as Map<Object?, Object?>?;
              copiedText = args?['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: Scaffold(
              body: ClaimNfcTagDialog(viewModel: vm, tagToken: 'COMPACTTAG1'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(ClaimNfcTagDialog.dialogKey), findsOneWidget);
        expect(vm.household, isNotNull);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: Scaffold(
              body: NfcStickerWriterSheet(viewModel: vm),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(NfcStickerWriterSheet.startWriteButtonKey), findsNothing);
        final fallbackBtn = find.byKey(NfcStickerWriterSheet.mintCopyFallbackButtonKey);
        expect(fallbackBtn, findsOneWidget);
        await tester.ensureVisible(fallbackBtn);
        await tester.pumpAndSettle();

        await tester.tap(fallbackBtn);
        await tester.pumpAndSettle();

        expect(copiedText, 'https://whofedsnoop.com/t/COPYONLY01');
        expect(find.text('https://whofedsnoop.com/t/COPYONLY01'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        vm.dispose();
      },
    );
  });
}
