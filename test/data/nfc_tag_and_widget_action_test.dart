import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_manager/ndef_record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:who_fed_snoop/data/repositories/household_repository.dart';
import 'package:who_fed_snoop/data/services/nfc_tag_writer_service.dart';
import 'package:who_fed_snoop/data/services/scoop_holder_store.dart';
import 'package:who_fed_snoop/data/services/widget_sync_service.dart';
import 'package:who_fed_snoop/domain/models/nfc_tag.dart';
import 'package:who_fed_snoop/ui/features/feeder/view_models/feeder_view_model.dart';

import '../helpers/controllable_household_repository.dart';

class _FakeNfcHardwareAdapter implements NfcHardwareAdapter {
  _FakeNfcHardwareAdapter({
    this.available = true,
    this.writeError,
    this.cancelRequested = false,
  });

  bool available;
  Object? writeError;
  bool cancelRequested;
  Uri? lastWrittenUri;
  int writeAttempts = 0;
  int cancelCalls = 0;

  @override
  Future<bool> isNfcAvailable() async => available;

  @override
  Future<void> writeUriRecord({
    required Uri uri,
    required void Function() onReadyToScan,
  }) async {
    writeAttempts++;
    onReadyToScan();
    await Future<void>.delayed(Duration.zero);
    if (cancelRequested) {
      throw const NfcWriteCancelledException();
    }
    if (writeError != null) {
      throw writeError!;
    }
    lastWrittenUri = uri;
  }

  @override
  Future<void> cancelSession() async {
    cancelCalls++;
  }
}

void main() {
  group('NFC /t/{tagToken} Registry & Explicit Widget Feed Intent', () {
    test(
      'logs claimed sticker idempotently, queues unclaimed prompt, and hides other-pack metadata',
      () async {
        final fixedNow = DateTime(2026, 11, 8, 8, 15);
        final repo = InMemoryHouseholdRepository(initialClock: fixedNow);
        final otherPack = await repo.createHousehold(
          memberUid: 'uid_stranger',
          memberName: 'Jordan',
          petName: 'Rex',
        );
        await repo.claimNfcTag(
          tagToken: 'OTHERTAG99',
          householdId: otherPack.id,
          claimedByUid: 'uid_stranger',
          label: 'Rex Bin',
        );
        repo.seedNfcTag(
          NfcTag(
            token: 'UNCLAIMED2',
            createdAt: fixedNow,
          ),
        );

        final vm = FeederViewModel(
          repository: repo,
          widgetSyncService: WidgetSyncService(),
          clock: () => fixedNow,
        );
        addTearDown(() {
          vm.dispose();
          repo.dispose();
        });
        await flushMicrotasks();

        // 1. Scanning another household's tag shows a non-leaking banner and never logs.
        await vm.handleIncomingUri(Uri.parse('https://whofedsnoop.com/t/OTHERTAG99'));
        expect(vm.pendingUnclaimedTagToken, isNull);
        expect(vm.isCurrentWindowFed, isFalse);
        expect(vm.partnerNotificationBanner, '🏷️ This Snoop Tap Tag belongs to another pack.');
        expect(vm.partnerNotificationBanner, isNot(contains('Rex')));
        expect(vm.partnerNotificationBanner, isNot(contains(otherPack.id)));

        // 2. Scanning an unclaimed/pre-minted tag prompts the user to claim or dismiss.
        await vm.handleIncomingUri(Uri.parse('https://whofedsnoop.com/t/unclaimed2'));
        expect(vm.pendingUnclaimedTagToken, 'UNCLAIMED2');
        vm.dismissPendingUnclaimedTag();
        expect(vm.pendingUnclaimedTagToken, isNull);

        await vm.handleIncomingUri(Uri.parse('https://whofedsnoop.com/t/UNCLAIMED2'));
        expect(vm.pendingUnclaimedTagToken, 'UNCLAIMED2');
        final claimedOk = await vm.claimPendingNfcTag(
          logMealAfterClaim: true,
          label: 'Pantry Bin',
        );
        expect(claimedOk, isTrue);
        expect(vm.pendingUnclaimedTagToken, isNull);
        expect(vm.isCurrentWindowFed, isTrue);
        expect(vm.partnerNotificationBanner, contains('Linked Snoop Tap Tag & logged Breakfast'));

        final lookupAfterClaim = await repo.lookupNfcTag(
          tagToken: 'UNCLAIMED2',
          requestingUid: InMemoryHouseholdRepository.ashleyUid,
        );
        expect(lookupAfterClaim, isA<NfcTagFound>());

        // 3. Re-tapping claimed default /t/snoopbin0001 is idempotent for the active window.
        await vm.handleIncomingUri(Uri.parse('https://whofedsnoop.com/t/snoopbin0001'));
        expect(vm.partnerNotificationBanner, contains('was already logged'));
      },
    );

    test(
      'handleWidgetFeedAction waits for cold-start Scoop Holder binding before logging meal',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();
        final store = SharedPreferencesScoopHolderStore(prefs);
        final fixedNow = DateTime(2026, 11, 8, 8, 45);
        final repo = InMemoryHouseholdRepository(initialClock: fixedNow);
        final vm = FeederViewModel(
          repository: repo,
          widgetSyncService: WidgetSyncService(),
          scoopHolderStore: store,
          clock: () => fixedNow,
        );
        addTearDown(() {
          vm.dispose();
          repo.dispose();
        });

        expect(vm.needsScoopHolderPrompt, isTrue);

        var completed = false;
        final feedFuture = vm
            .handleWidgetFeedAction(InMemoryHouseholdRepository.defaultHouseholdId)
            .then((_) => completed = true);
        await Future<void>.delayed(Duration.zero);
        expect(completed, isFalse);
        expect(vm.isCurrentWindowFed, isFalse);

        await vm.switchActiveMember(
          uid: InMemoryHouseholdRepository.ashleyUid,
          name: 'Ashley',
        );
        await feedFuture;
        await flushMicrotasks();

        expect(completed, isTrue);
        expect(vm.isCurrentWindowFed, isTrue);
        expect(vm.household?.lastFeeding?.fedByName, 'Ashley');
        expect(
          vm.partnerNotificationBanner,
          '🏷️ Instant Tap-to-Feed: Logged Breakfast for Snoop!',
        );
      },
    );
  });

  group('NfcTagWriterService & NDEF URI Encoding', () {
    test('buildNdefUriMessage encodes RTD-URI well-known record fitting on NTAG213', () {
      final msg = NfcTagWriterService.buildNdefUriMessage(
        Uri.parse('https://whofedsnoop.com/t/SNOOP1234567'),
      );
      expect(msg.records, hasLength(1));
      final record = msg.records.single;
      expect(record.typeNameFormat, TypeNameFormat.wellKnown);
      expect(record.type, <int>[0x55]);
      expect(record.payload.first, 0x04);
      expect(utf8.decode(record.payload.sublist(1)), 'whofedsnoop.com/t/SNOOP1234567');
      expect(msg.byteLength, lessThanOrEqualTo(137));

      final wwwMsg = NfcTagWriterService.buildNdefUriMessage(
        Uri.parse('https://www.whofedsnoop.com/t/SNOOP1234567'),
      );
      expect(wwwMsg.records.single.payload.first, 0x02);
    });

    test('programBlankSticker reserves, writes, and rolls back claim on error or cancel', () async {
      final fixedNow = DateTime(2026, 11, 8, 9, 0);
      final inner = InMemoryHouseholdRepository(initialClock: fixedNow);
      final controlled = ControllableHouseholdRepository(inner);
      addTearDown(inner.dispose);

      // 1. Unavailable NFC hardware never mints or claims a tag.
      final unavailableAdapter = _FakeNfcHardwareAdapter(available: false);
      final unavailableWriter = NfcTagWriterService(
        repository: controlled,
        hardwareAdapter: unavailableAdapter,
        tokenGenerator: () => 'NOHARDWARE1',
      );
      final phasesUnavailable = <NfcWritePhase>[];
      final resUnavailable = await unavailableWriter.programBlankSticker(
        householdId: InMemoryHouseholdRepository.defaultHouseholdId,
        memberUid: InMemoryHouseholdRepository.keniUid,
        label: 'Garage Bin',
        onPhase: phasesUnavailable.add,
      );
      expect(resUnavailable.ok, isFalse);
      expect(phasesUnavailable.last, NfcWritePhase.error);
      expect(controlled.claimNfcTagCalls, 0);

      // 2. Write failure rolls back claimed Firestore document via unlinkNfcTag.
      final failAdapter = _FakeNfcHardwareAdapter(writeError: StateError('Tag moved away'));
      final failWriter = NfcTagWriterService(
        repository: controlled,
        hardwareAdapter: failAdapter,
        tokenGenerator: () => 'FAILEDTAG01',
      );
      final resFail = await failWriter.programBlankSticker(
        householdId: InMemoryHouseholdRepository.defaultHouseholdId,
        memberUid: InMemoryHouseholdRepository.keniUid,
        onPhase: (_) {},
      );
      expect(resFail.ok, isFalse);
      expect(controlled.claimNfcTagCalls, 1);
      expect(controlled.unlinkNfcTagCalls, 1);
      expect(
        await inner.lookupNfcTag(
          tagToken: 'FAILEDTAG01',
          requestingUid: InMemoryHouseholdRepository.keniUid,
        ),
        isA<NfcTagUnclaimed>(),
      );

      // 3. Cancel exception rolls back claimed Firestore document and marks wasCancelled.
      final cancelAdapter = _FakeNfcHardwareAdapter(cancelRequested: true);
      final cancelWriter = NfcTagWriterService(
        repository: controlled,
        hardwareAdapter: cancelAdapter,
        tokenGenerator: () => 'CANCELTAG01',
      );
      final resCancel = await cancelWriter.programBlankSticker(
        householdId: InMemoryHouseholdRepository.defaultHouseholdId,
        memberUid: InMemoryHouseholdRepository.keniUid,
        onPhase: (_) {},
      );
      expect(resCancel.ok, isFalse);
      expect(resCancel.wasCancelled, isTrue);
      expect(controlled.unlinkNfcTagCalls, 2);

      // 4. Happy path completes and leaves tag claimed for household.
      final okAdapter = _FakeNfcHardwareAdapter();
      final okWriter = NfcTagWriterService(
        repository: controlled,
        hardwareAdapter: okAdapter,
        tokenGenerator: () => 'GOODTAG0001',
      );
      final phasesOk = <NfcWritePhase>[];
      final resOk = await okWriter.programBlankSticker(
        householdId: InMemoryHouseholdRepository.defaultHouseholdId,
        memberUid: InMemoryHouseholdRepository.keniUid,
        label: 'Kibble Bin',
        onPhase: phasesOk.add,
      );
      expect(resOk.ok, isTrue);
      expect(resOk.tagToken, 'GOODTAG0001');
      expect(okAdapter.lastWrittenUri.toString(), 'https://whofedsnoop.com/t/GOODTAG0001');
      expect(
        phasesOk,
        <NfcWritePhase>[
          NfcWritePhase.checkingHardware,
          NfcWritePhase.reservingTag,
          NfcWritePhase.readyToTap,
          NfcWritePhase.success,
        ],
      );
      expect(
        await inner.lookupNfcTag(
          tagToken: 'GOODTAG0001',
          requestingUid: InMemoryHouseholdRepository.ashleyUid,
        ),
        isA<NfcTagFound>(),
      );
    });
  });
}
