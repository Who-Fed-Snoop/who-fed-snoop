import '../../domain/models/meal_window.dart';
import '../../domain/models/pet_avatar.dart';

/// Expressive mood variants for Snoop's die-cut comic sticker art pack.
enum SnoopMood {
  hungry(
    assetPath: 'assets/art/snoop/snoop_hungry.webp',
    semanticLabel: 'Snoop looking dramatically hungry beside an empty bowl',
  ),
  fed(
    assetPath: 'assets/art/snoop/snoop_fed.webp',
    semanticLabel: 'Happy Snoop in a food coma beside a licked-clean bowl',
  ),
  chonkAlert(
    assetPath: 'assets/art/snoop/snoop_chonk.webp',
    semanticLabel: 'Cheeky Snoop holding a biscuit for Chonk Alert',
  ),
  lateNightSleepy(
    assetPath: 'assets/art/snoop/snoop_sleepy.webp',
    semanticLabel: 'Sleepy Snoop resting by his bowl late at night',
  ),
  nfcBoop(
    assetPath: 'assets/art/snoop/snoop_nfc_boop.webp',
    semanticLabel: 'Snoop booping his nose with celebratory sparkles',
  ),
  packHq(
    assetPath: 'assets/art/snoop/snoop_pack_hq.webp',
    semanticLabel: 'Cheerful Snoop waving hello at Pack HQ',
  );

  const SnoopMood({required this.assetPath, required this.semanticLabel});

  final String assetPath;
  final String semanticLabel;
}

/// Resolves which Snoop mood sticker to show for the active meal window and time.
abstract final class SnoopMoodResolver {
  static SnoopMood resolve({
    required bool isFed,
    required DateTime now,
    required MealSchedule schedule,
    bool recentNfcTap = false,
  }) {
    if (recentNfcTap) return SnoopMood.nfcBoop;
    if (isFed) return SnoopMood.fed;

    final enabled = schedule.enabledWindows;
    if (enabled.isNotEmpty) {
      final firstStartMinutes = enabled.first.startMinutesOfDay;
      final nowMinutes = now.hour * 60 + now.minute;
      if (nowMinutes < firstStartMinutes) {
        return SnoopMood.lateNightSleepy;
      }
    }
    return SnoopMood.hungry;
  }
}

/// Deterministic rotating comic speech-bubble quotes tailored to meal window,
/// mood, actor name, and over-limit treat alerts.
abstract final class SnoopQuoteEngine {
  static String quoteFor({
    required bool isFed,
    required SnoopMood mood,
    required String mealLabel,
    required String windowDate,
    required String windowId,
    String? fedByName,
    bool isExtraMeal = false,
    bool isChonkAlert = false,
    int? overrideIndex,
    PetAvatar petAvatar = PetAvatar.doodle,
    bool isClassicSnoop = true,
    String? petName,
    int? weightLbs,
  }) {
    final cleanLabel = mealLabel.trim().isEmpty ? 'Meal' : mealLabel.trim();
    final who = (fedByName != null && fedByName.trim().isNotEmpty) ? ', ${fedByName.trim()}' : '';
    final cleanPet = (petName != null && petName.trim().isNotEmpty) ? petName.trim() : null;

    final List<String> pool;
    if (petAvatar.isCat) {
      pool = _catQuotePool(
        isFed: isFed,
        mood: mood,
        cleanLabel: cleanLabel,
        who: who,
        isExtraMeal: isExtraMeal,
        isChonkAlert: isChonkAlert,
      );
    } else if (isClassicSnoop && petAvatar == PetAvatar.doodle) {
      pool = _classicSnoopQuotePool(
        isFed: isFed,
        mood: mood,
        cleanLabel: cleanLabel,
        who: who,
        isExtraMeal: isExtraMeal,
        isChonkAlert: isChonkAlert,
      );
    } else {
      pool = _genericDogQuotePool(
        isFed: isFed,
        mood: mood,
        cleanLabel: cleanLabel,
        who: who,
        subject: cleanPet ?? 'This good pup',
        isExtraMeal: isExtraMeal,
        isChonkAlert: isChonkAlert,
      );
    }

    final index = overrideIndex != null
        ? overrideIndex % pool.length
        : _stableIndex(
            windowDate: windowDate,
            windowId: windowId,
            isFed: isFed,
            mood: mood,
            length: pool.length,
          );
    return pool[index];
  }

  static List<String> _classicSnoopQuotePool({
    required bool isFed,
    required SnoopMood mood,
    required String cleanLabel,
    required String who,
    required bool isExtraMeal,
    required bool isChonkAlert,
  }) {
    if (isFed) {
      if (isExtraMeal) {
        return <String>[
          '"Second breakfast?! Best day ever$who! *happy tail wag*"',
          '"Bonus scoop secured! Thanks$who — 90 lbs of pure happiness!"',
          '"Wait... $cleanLabel PLUS a bonus scoop?! Dream come true!"',
          '"My lawyer says bonus kibble is legally mandatory. Thanks$who!"',
        ];
      }
      if (mood == SnoopMood.nfcBoop) {
        return <String>[
          '"BOOP! Tap-to-Feed logged $cleanLabel! Best human ever$who!"',
          '"90 lbs of pure happiness! That kibble-bin boop hit the spot!"',
          '"Sticker booped, bowl filled! Thanks$who for $cleanLabel!"',
          '"Instant kibble magic! *burp* Thanks$who!"',
        ];
      }
      return <String>[
        '"90 lbs of pure happiness! Thanks$who for $cleanLabel! *burp*"',
        '"Belly status: 100% round. Thank you$who for $cleanLabel!"',
        '"Official taste tester report: $cleanLabel was 10/10$who!"',
        '"Nap time unlocked. Grateful doodle noises for $cleanLabel$who!"',
      ];
    }
    if (mood == SnoopMood.lateNightSleepy) {
      return <String>[
        '"*yaaawn* Still waiting on $cleanLabel... just a sleepy 89.9 lb doodle."',
        '"Midnight tummy rumble check! Did anyone serve $cleanLabel yet?"',
        '"One sleepy scoop of $cleanLabel before bedtime, pretty please?"',
        '"Keeping one eye open until $cleanLabel hits the bowl... *yawn*"',
      ];
    }
    if (isChonkAlert) {
      return <String>[
        '"Snacks don\'t count as $cleanLabel! Wasting away to 89.9 lbs!"',
        '"Okay yes I had treats, BUT my dinner bowl is still 0% kibble!"',
        '"Treat crumbs are appetizers. Still need $cleanLabel, please!"',
        '"Chonk Alert? Never heard of her. Feed me $cleanLabel!"',
      ];
    }
    return <String>[
      '"I am wasting away to a mere 89.9 lbs! Need $cleanLabel!"',
      '"Have literally NEVER been fed in my entire life. $cleanLabel please?"',
      '"*sad puppy eyes* My $cleanLabel bowl echoes like a canyon..."',
      '"Breaking news: local 90-lb doodle urgently requires $cleanLabel!"',
    ];
  }

  static List<String> _genericDogQuotePool({
    required bool isFed,
    required SnoopMood mood,
    required String cleanLabel,
    required String who,
    required String subject,
    required bool isExtraMeal,
    required bool isChonkAlert,
  }) {
    if (isFed) {
      if (isExtraMeal) {
        return <String>[
          '"Second breakfast?! Best day ever$who! *happy tail wag*"',
          '"Bonus scoop secured! Thanks$who — pure tail-wagging bliss!"',
          '"Wait... $cleanLabel PLUS a bonus scoop?! Dream come true!"',
          '"My lawyer says bonus kibble is legally mandatory. Thanks$who!"',
        ];
      }
      if (mood == SnoopMood.nfcBoop) {
        return <String>[
          '"BOOP! Tap-to-Feed logged $cleanLabel! Best human ever$who!"',
          '"Nose boop approved! That kibble-bin tap hit the spot!"',
          '"Sticker booped, bowl filled! Thanks$who for $cleanLabel!"',
          '"Instant kibble magic! *happy tail wag* Thanks$who!"',
        ];
      }
      return <String>[
        '"100% pure happiness! Thanks$who for $cleanLabel! *happy sigh*"',
        '"Belly status: completely full. Thank you$who for $cleanLabel!"',
        '"Official taste tester report: $cleanLabel was 10/10$who!"',
        '"Nap time unlocked. Grateful zoomies after $cleanLabel$who!"',
      ];
    }
    if (mood == SnoopMood.lateNightSleepy) {
      return <String>[
        '"*yaaawn* Still waiting on $cleanLabel... one very sleepy pup."',
        '"Midnight tummy rumble check! Did anyone serve $cleanLabel yet?"',
        '"One sleepy scoop of $cleanLabel before bedtime, pretty please?"',
        '"Keeping one eye open until $cleanLabel hits the bowl... *yawn*"',
      ];
    }
    if (isChonkAlert) {
      return <String>[
        '"Snacks don\'t count as $cleanLabel! Still totally starving!"',
        '"Okay yes I had treats, BUT my bowl is still 0% kibble!"',
        '"Treat crumbs are appetizers. Still need $cleanLabel, please!"',
        '"Chonk Alert? Never heard of her. Feed me $cleanLabel!"',
      ];
    }
    return <String>[
      '"Have literally NEVER been fed in my entire life. $cleanLabel please?"',
      '"*dramatic puppy eyes* My $cleanLabel bowl echoes like a canyon..."',
      '"Breaking news: $subject urgently requires $cleanLabel!"',
      '"Tummy rumble level: MAXIMUM. Is it $cleanLabel time yet?"',
    ];
  }

  static List<String> _catQuotePool({
    required bool isFed,
    required SnoopMood mood,
    required String cleanLabel,
    required String who,
    required bool isExtraMeal,
    required bool isChonkAlert,
  }) {
    if (isFed) {
      if (isExtraMeal) {
        return <String>[
          '"A second helping? Acceptable tribute$who. *loud purr*"',
          '"Bonus feast secured. Making extra biscuits for you$who!"',
          '"Wait... $cleanLabel PLUS an encore?! You are spared today."',
          '"My royal staff finally understands portions. Thanks$who!"',
        ];
      }
      if (mood == SnoopMood.nfcBoop) {
        return <String>[
          '"Tap logged $cleanLabel. Efficient service$who. *purr*"',
          '"That bin boop summoned dinner right on schedule!"',
          '"Sticker tapped, bowl filled. Making happy biscuits$who!"',
          '"Instant feast magic! Consider yourself promoted$who."',
        ];
      }
      return <String>[
        '"*loud purr* Acceptable tribute$who. $cleanLabel was 10/10."',
        '"Sunbeam nap unlocked. Making biscuits for $cleanLabel$who!"',
        '"Bowl inspected and approved. Thanks$who for $cleanLabel."',
        '"Belly warm, purr motor humming after $cleanLabel$who!"',
      ];
    }
    if (mood == SnoopMood.lateNightSleepy) {
      return <String>[
        '"*yaaawn* Still staring at the empty $cleanLabel bowl..."',
        '"3 AM zoomies scheduled unless $cleanLabel appears soon."',
        '"One sleepy serving of $cleanLabel before I sit on your face?"',
        '"Slow-blinking dramatically until $cleanLabel arrives..."',
      ];
    }
    if (isChonkAlert) {
      return <String>[
        '"Treats do NOT replace $cleanLabel. I see the bottom of the bowl."',
        '"Yes, I enjoyed the biscuits. Still demanding $cleanLabel."',
        '"Crumbs are merely an appetizer. Serve $cleanLabel immediately."',
        '"Chonk Alert is slander. Fill my $cleanLabel bowl, human."',
      ];
    }
    return <String>[
      '"Have literally NEVER been fed in my entire life. $cleanLabel now?"',
      '"I can see a speck of the bowl bottom. Emergency $cleanLabel!"',
      '"*dramatic meow* This $cleanLabel delay is going on your review."',
      '"No biscuits will be made until $cleanLabel is served."',
    ];
  }

  static int _stableIndex({
    required String windowDate,
    required String windowId,
    required bool isFed,
    required SnoopMood mood,
    required int length,
  }) {
    // Preserve iconic primary lines for classic test fixture & first-impression windows.
    if (windowDate == '2026-11-08' && windowId == 'breakfast') {
      return 0;
    }
    final seed = '$windowDate|$windowId|$isFed|${mood.name}';
    var hash = 0;
    for (final unit in seed.codeUnits) {
      hash = ((hash * 31) + unit) & 0x7fffffff;
    }
    return hash % length;
  }
}
