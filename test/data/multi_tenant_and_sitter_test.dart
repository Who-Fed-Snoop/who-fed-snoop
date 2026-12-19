import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:who_fed_snoop/data/repositories/firestore_household_mapper.dart';
import 'package:who_fed_snoop/data/repositories/household_repository.dart';
import 'package:who_fed_snoop/data/repositories/household_state_policy.dart';
import 'package:who_fed_snoop/domain/models/household.dart';
import 'package:who_fed_snoop/domain/models/meal_schedule.dart';
import 'package:who_fed_snoop/domain/models/pet_avatar.dart';
import 'package:who_fed_snoop/domain/models/sitter_pass.dart';
import 'package:who_fed_snoop/domain/models/treat_event.dart';

void main() {
  group('Multi-tenant joinCodes, pet profile & user pack index', () {
    test('generateJoinCode and generateSitterToken emit unambiguous Crockford Base32', () {
      final rng = Random(42);
      final joinCode = HouseholdStatePolicy.generateJoinCode('Snoop', rng);
      final sitterToken = HouseholdStatePolicy.generateSitterToken(random: rng);

      expect(joinCode, matches(RegExp(r'^[A-HJ-NP-Z2-9]{6}$')));
      expect(HouseholdStatePolicy.isValidJoinCode(joinCode), isTrue);
      expect(HouseholdStatePolicy.isValidJoinCode('SNOOP4'), isTrue);
      expect(HouseholdStatePolicy.isValidJoinCode('SHORT'), isFalse);

      expect(sitterToken, matches(RegExp(r'^[A-HJ-NP-Z2-9]{12}$')));
      expect(HouseholdStatePolicy.isValidSitterToken(sitterToken), isTrue);
      expect(HouseholdStatePolicy.isValidSitterToken('too_short'), isFalse);
      expect(HouseholdStatePolicy.isValidSitterToken('bad!chars_1234'), isFalse);
    });

    test(
        'classic Snoop household seeds Pro, sitter pass, care notes, and custom packs stay neutral',
        () async {
      final now = DateTime.now();
      final repo = InMemoryHouseholdRepository(initialClock: now);
      addTearDown(repo.dispose);

      final classic =
          (await repo.watchHousehold(InMemoryHouseholdRepository.defaultHouseholdId).first)!;
      expect(classic.isClassicSnoopHousehold, isTrue);
      expect(classic.isPro, isTrue);
      expect(classic.sitterPass?.token, equals(InMemoryHouseholdRepository.defaultSitterToken));
      expect(classic.careNotes, equals(InMemoryHouseholdRepository.defaultCareNotes));
      expect(classic.effectiveSubtitle, equals('90 lb Black Labradoodle'));
      expect(classic.effectiveCollarTag, equals('SNOOP • 90 LB'));

      final strangerSnoop = await repo.createHousehold(
        memberUid: 'uid_owner_2',
        memberName: 'Jordan',
        petName: 'Snoop',
        petAvatar: PetAvatar.corgi,
      );
      expect(strangerSnoop.isClassicSnoopHousehold, isFalse);
      expect(strangerSnoop.isPro, isFalse);
      expect(strangerSnoop.effectiveSubtitle, equals('Corgi'));
      expect(strangerSnoop.effectiveCollarTag, equals('SNOOP'));
    });

    test('createHousehold, joinByCode, joinedWithCode, pet profile update/clear, and leave/delete',
        () async {
      final repo = InMemoryHouseholdRepository();
      addTearDown(repo.dispose);

      final pack = await repo.createHousehold(
        memberUid: 'uid_alex',
        memberName: 'Alex',
        petName: 'Biscuit',
        petAvatar: PetAvatar.retriever,
        petSubtitle: 'Golden goofball',
        weightLbs: 62,
        careNotes: 'Warm water on kibble.',
      );
      expect(await repo.loadUserHouseholdIds('uid_alex'), equals(<String>[pack.id]));
      expect(pack.effectiveSubtitle, equals('Golden goofball'));
      expect(pack.effectiveCollarTag, equals('BISCUIT • 62 LB'));

      final joined = await repo.joinHouseholdByCode(
        joinCode: pack.joinCode.toLowerCase(),
        memberUid: 'uid_sam',
        memberName: 'Sam',
      );
      expect(joined.members['uid_sam']?.joinedWithCode, equals(pack.joinCode));
      expect(await repo.loadUserHouseholdIds('uid_sam'), equals(<String>[pack.id]));

      await expectLater(
        repo.joinHouseholdByCode(joinCode: 'NOPE99', memberUid: 'uid_x', memberName: 'X'),
        throwsStateError,
      );

      // Update and clear optional pet profile fields with policy bounds.
      await expectLater(
        repo.updateHouseholdSettings(
          householdId: pack.id,
          requestingUid: 'uid_alex',
          weightLbs: 251,
        ),
        throwsArgumentError,
      );
      await expectLater(
        repo.updateHouseholdSettings(
          householdId: pack.id,
          requestingUid: 'uid_alex',
          petSubtitle: 'x' * 61,
        ),
        throwsArgumentError,
      );
      await expectLater(
        repo.updateHouseholdSettings(
          householdId: pack.id,
          requestingUid: 'uid_alex',
          careNotes: 'x' * 501,
        ),
        throwsArgumentError,
      );

      final updated = await repo.updateHouseholdSettings(
        householdId: pack.id,
        requestingUid: 'uid_sam',
        petAvatar: PetAvatar.cat,
        clearPetSubtitle: true,
        clearWeightLbs: true,
        careNotes: 'Half can wet food at 6pm.',
      );
      expect(updated.petAvatar, equals(PetAvatar.cat));
      expect(updated.effectiveSubtitle, equals('Cat'));
      expect(updated.effectiveCollarTag, equals('BISCUIT'));
      expect(updated.careNotes, equals('Half can wet food at 6pm.'));

      // Multi-member leave removes only leaving member and keeps pack alive.
      await repo.leaveHousehold(householdId: pack.id, memberUid: 'uid_sam');
      expect(await repo.loadUserHouseholdIds('uid_sam'), isEmpty);
      final afterLeave = await repo.watchHousehold(pack.id).first;
      expect(afterLeave?.members.keys, equals(<String>['uid_alex']));

      // Solo-member leave deletes pack and releases its join code.
      await repo.leaveHousehold(householdId: pack.id, memberUid: 'uid_alex');
      expect(await repo.watchHousehold(pack.id).first, isNull);
      expect(await repo.loadUserHouseholdIds('uid_alex'), isEmpty);
      await expectLater(
        repo.joinHouseholdByCode(
          joinCode: pack.joinCode,
          memberUid: 'uid_new',
          memberName: 'New',
        ),
        throwsStateError,
      );
    });

    test('joinHouseholdByCode rejects a 21st pack before mutating household.members', () async {
      final repo = InMemoryHouseholdRepository();
      addTearDown(repo.dispose);

      for (var i = 0; i < 20; i += 1) {
        await repo.createHousehold(
          memberUid: 'uid_full',
          memberName: 'Owner',
          petName: 'Pet $i',
        );
      }
      final pack21 = await repo.createHousehold(
        memberUid: 'uid_other',
        memberName: 'Other',
        petName: 'Extra',
      );

      await expectLater(
        repo.joinHouseholdByCode(
          joinCode: pack21.joinCode,
          memberUid: 'uid_full',
          memberName: 'Owner',
        ),
        throwsStateError,
      );
      final afterAttempt = (await repo.watchHousehold(pack21.id).first)!;
      expect(afterAttempt.members.containsKey('uid_full'), isFalse);
      expect(await repo.loadUserHouseholdIds('uid_full'), hasLength(20));
    });

    test('deleteUserProfile clears user pack index', () async {
      final repo = InMemoryHouseholdRepository();
      addTearDown(repo.dispose);

      expect(
        await repo.loadUserHouseholdIds(InMemoryHouseholdRepository.keniUid),
        contains(InMemoryHouseholdRepository.defaultHouseholdId),
      );
      await repo.deleteUserProfile(InMemoryHouseholdRepository.keniUid);
      expect(await repo.loadUserHouseholdIds(InMemoryHouseholdRepository.keniUid), isEmpty);
    });
  });

  group('Revocable sitter passes & scoped permissions', () {
    test('sitter join, rotate, revoke, expiry, and non-member rejection', () async {
      final repo = InMemoryHouseholdRepository();
      addTearDown(repo.dispose);

      final pack = await repo.createHousehold(
        memberUid: 'uid_owner',
        memberName: 'Maya',
        petName: 'Mochi',
      );
      final pass1 = await repo.createOrRotateSitterPass(
        householdId: pack.id,
        requestingUid: 'uid_owner',
        expiresIn: const Duration(hours: 24),
      );
      expect(HouseholdStatePolicy.isValidSitterToken(pass1.token), isTrue);

      final joined = await repo.joinAsSitterByToken(
        sitterToken: pass1.token,
        sitterUid: 'uid_sitter_1',
        sitterName: 'Dog\nWalker',
      );
      expect(joined.sitters['uid_sitter_1']?.name, equals('Dog Walker'));
      expect(joined.isActiveSitter('uid_sitter_1', DateTime.now()), isTrue);
      expect(joined.canAccess('uid_sitter_1', DateTime.now()), isTrue);

      // Sitter cannot update settings, manage passes, or leave/delete pack.
      await expectLater(
        repo.updateHouseholdSettings(
          householdId: pack.id,
          requestingUid: 'uid_sitter_1',
          petName: 'Hacked',
        ),
        throwsStateError,
      );
      await expectLater(
        repo.createOrRotateSitterPass(householdId: pack.id, requestingUid: 'uid_sitter_1'),
        throwsStateError,
      );
      await expectLater(
        repo.leaveHousehold(householdId: pack.id, memberUid: 'uid_sitter_1'),
        throwsStateError,
      );

      // Rotation invalidates prior token and clears registered sitters.
      final pass2 = await repo.createOrRotateSitterPass(
        householdId: pack.id,
        requestingUid: 'uid_owner',
      );
      expect(pass2.token, isNot(equals(pass1.token)));
      final afterRotate = (await repo.watchHousehold(pack.id).first)!;
      expect(afterRotate.sitters, isEmpty);
      expect(afterRotate.canAccess('uid_sitter_1', DateTime.now()), isFalse);
      await expectLater(
        repo.joinAsSitterByToken(
          sitterToken: pass1.token,
          sitterUid: 'uid_sitter_2',
          sitterName: 'Late',
        ),
        throwsStateError,
      );

      // Revoking removes active pass completely.
      await repo.revokeSitterPass(householdId: pack.id, requestingUid: 'uid_owner');
      await expectLater(
        repo.joinAsSitterByToken(
          sitterToken: pass2.token,
          sitterUid: 'uid_sitter_2',
          sitterName: 'Revoked',
        ),
        throwsStateError,
      );

      // Expired pass cannot be redeemed.
      final expiredPass = await repo.createOrRotateSitterPass(
        householdId: pack.id,
        requestingUid: 'uid_owner',
        expiresIn: const Duration(milliseconds: -1),
      );
      await expectLater(
        repo.joinAsSitterByToken(
          sitterToken: expiredPass.token,
          sitterUid: 'uid_sitter_3',
          sitterName: 'Expired',
        ),
        throwsStateError,
      );
    });

    test('sitter can log meals/treats and undo only own logs within 10 minutes', () async {
      final now = DateTime.now();
      final repo = InMemoryHouseholdRepository(initialClock: now);
      addTearDown(repo.dispose);

      final pack = await repo.createHousehold(
        memberUid: 'uid_owner',
        memberName: 'Maya',
        petName: 'Waffles',
      );
      final pass = await repo.createOrRotateSitterPass(
        householdId: pack.id,
        requestingUid: 'uid_owner',
      );
      await repo.joinAsSitterByToken(
        sitterToken: pass.token,
        sitterUid: 'uid_sitter',
        sitterName: 'Riley',
      );

      // Owner logs an older meal and treat.
      final ownerMeal = await repo.logFeeding(
        householdId: pack.id,
        fedByUid: 'uid_owner',
        fedByName: 'Maya',
        now: now.subtract(const Duration(minutes: 2)),
        isExtraMeal: true,
      );
      final ownerTreat = await repo.logTreat(
        householdId: pack.id,
        givenByUid: 'uid_owner',
        givenByName: 'Maya',
        now: now.subtract(const Duration(minutes: 2)),
        preset: TreatPreset.trainingTreat,
      );

      // Sitter cannot delete owner's meal or treat.
      await expectLater(
        repo.undoFeeding(
          householdId: pack.id,
          feedingId: ownerMeal.id,
          requestingUid: 'uid_sitter',
        ),
        throwsStateError,
      );
      await expectLater(
        repo.deleteTreat(
          householdId: pack.id,
          treatId: ownerTreat.id,
          requestingUid: 'uid_sitter',
        ),
        throwsStateError,
      );

      // Sitter can undo own recent meal and treat.
      final recentMeal = await repo.logFeeding(
        householdId: pack.id,
        fedByUid: 'uid_sitter',
        fedByName: 'Riley',
        now: now.subtract(const Duration(minutes: 1)),
        isExtraMeal: true,
      );
      final recentTreat = await repo.logTreat(
        householdId: pack.id,
        givenByUid: 'uid_sitter',
        givenByName: 'Riley',
        now: now.subtract(const Duration(minutes: 1)),
        preset: TreatPreset.dentalChew,
      );
      await repo.undoFeeding(
        householdId: pack.id,
        feedingId: recentMeal.id,
        requestingUid: 'uid_sitter',
      );
      await repo.deleteTreat(
        householdId: pack.id,
        treatId: recentTreat.id,
        requestingUid: 'uid_sitter',
      );

      // Sitter CANNOT undo own meal or treat after 10 minutes.
      final oldMeal = await repo.logFeeding(
        householdId: pack.id,
        fedByUid: 'uid_sitter',
        fedByName: 'Riley',
        now: now.subtract(const Duration(minutes: 11)),
        isExtraMeal: true,
      );
      final oldTreat = await repo.logTreat(
        householdId: pack.id,
        givenByUid: 'uid_sitter',
        givenByName: 'Riley',
        now: now.subtract(const Duration(minutes: 11)),
        preset: TreatPreset.dentalChew,
      );
      await expectLater(
        repo.undoFeeding(
          householdId: pack.id,
          feedingId: oldMeal.id,
          requestingUid: 'uid_sitter',
        ),
        throwsStateError,
      );
      await expectLater(
        repo.deleteTreat(
          householdId: pack.id,
          treatId: oldTreat.id,
          requestingUid: 'uid_sitter',
        ),
        throwsStateError,
      );

      expect(
        HouseholdStatePolicy.canSitterUndo(
          eventTime: now.subtract(const Duration(minutes: 9, seconds: 59)),
          now: now,
        ),
        isTrue,
      );
      expect(
        HouseholdStatePolicy.canSitterUndo(
          eventTime: now.subtract(const Duration(minutes: 10)),
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('FirestoreHouseholdMapper & SitterPass serialization', () {
    test('round-trips pet profile, joinedWithCode, sitterPass, and exact 3-key sitter map', () {
      final now = DateTime(2026, 12, 19, 10, 0);
      final pass = SitterPass(
        token: 'SITTERPASS12',
        createdAt: now,
        createdByUid: 'uid_owner',
        expiresAt: now.add(const Duration(days: 2)),
      );
      final sitter = SitterMember(
        uid: 'uid_s1',
        name: 'Riley',
        token: pass.token,
        joinedAt: now,
      );
      final sitterMap = FirestoreHouseholdMapper.sitterMemberToFirestoreMap(sitter);
      expect(sitterMap.keys.toSet(), equals(<String>{'name', 'token', 'joinedAt'}));
      expect(sitterMap['joinedAt'], isA<Timestamp>());

      final memberPayload = FirestoreHouseholdMapper.memberToFirestoreMap(
        HouseholdMember(
          uid: 'uid_p2',
          name: 'Ashley',
          joinedAt: now,
          joinedWithCode: 'AB23CD',
        ),
      );
      expect(memberPayload['joinedWithCode'], equals('AB23CD'));

      final docPayload = FirestoreHouseholdMapper.newHouseholdPayload(
        joinCode: 'AB23CD',
        petName: 'Mochi',
        petAvatar: PetAvatar.frenchie,
        petSubtitle: 'Snorty gremlin',
        weightLbs: 24,
        careNotes: 'No chicken treats.',
        createdAt: now,
        schedule: const MealSchedule(),
        creator: HouseholdMember(uid: 'uid_owner', name: 'Maya', joinedAt: now),
      )
        ..['sitterPass'] = FirestoreHouseholdMapper.sitterPassToFirestoreMap(pass)
        ..['sitters'] = <String, Object?>{'uid_s1': sitterMap};

      final decoded = FirestoreHouseholdMapper.householdFromFirestore('pack_1', docPayload);
      expect(decoded.petAvatar, equals(PetAvatar.frenchie));
      expect(decoded.petSubtitle, equals('Snorty gremlin'));
      expect(decoded.weightLbs, equals(24));
      expect(decoded.careNotes, equals('No chicken treats.'));
      expect(decoded.sitterPass?.token, equals('SITTERPASS12'));
      expect(decoded.sitters['uid_s1']?.name, equals('Riley'));
      expect(decoded.isActiveSitter('uid_s1', now.add(const Duration(hours: 1))), isTrue);
      expect(decoded.isActiveSitter('uid_s1', now.add(const Duration(days: 3))), isFalse);
    });
  });
}
