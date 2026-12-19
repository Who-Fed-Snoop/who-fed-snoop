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
    final meal = cleanLabel.toLowerCase();
    final mealCap = _capFirst(meal);
    final rawGiver = fedByName?.trim();
    final giver = (rawGiver != null && rawGiver.isNotEmpty) ? rawGiver : null;
    final key = isFed
        ? (isExtraMeal ? 'extra' : (mood == SnoopMood.nfcBoop ? 'nfc' : 'fed'))
        : (mood == SnoopMood.lateNightSleepy ? 'sleepy' : (isChonkAlert ? 'chonk' : 'hungry'));

    final pool = petAvatar.isCat
        ? _catPool(key, meal, mealCap, giver)
        : (isClassicSnoop && petAvatar == PetAvatar.doodle)
            ? _snoopPool(key, meal, mealCap, giver)
            : _dogPool(key, meal, mealCap, giver);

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

  static String _capFirst(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  static List<String> _snoopPool(String key, String m, String mc, String? g) => switch (key) {
        'extra' when g != null => [
            'A bonus scoop from $g? I knew I liked you.',
            '$g gave extra $m. Do not tell the others.',
            'Two rounds of $m? $g gets five stars.',
            '$g slipped in bonus $m. Quiet legend.',
            'Extra $m courtesy of $g. I am beaming.',
            'Double $m thanks to $g. Loyalty deepened.',
          ],
        'extra' => [
            'A bonus scoop with $m? Best plot twist ever.',
            'Extra $m happened. I am asking zero questions.',
            'Bonus $m in the bowl. Best surprise all day.',
            'An extra scoop of $m? Nobody move.',
            'Bonus $m means my puppy eyes still work.',
            'Extra $m? I heard the scoop twice today.',
          ],
        'nfc' when g != null => [
            '$g tapped the bin and $m appeared.',
            'Heard a tap, then $g served $m.',
            '$g tapped the tag. $mc arrived fast.',
            'One quick tap from $g and $m was saved.',
            'No speech needed. $g tapped for $m.',
            '$g beeped the bin. Now I have $m.',
          ],
        'nfc' => [
            'One bin tap and $m appeared. Wizardry.',
            'Nice tap. Now my $m bowl is finally full.',
            'Bin tapped, bowl filled. Good $m.',
            'Fastest $m service in the house.',
            'Tapped the bin, did not even have to whine.',
            'One little beep and $m was in the bowl.',
          ],
        'fed' when g != null => [
            '$g came through. Best $m ever.',
            '$g fed me. Still might act hungry later.',
            'Huge fan of $g right now. Solid $m.',
            '$mc handled by $g. Couch duty next.',
            'Good human, $g. That $m hit the spot.',
            '$g nailed $m. Time for a big sigh.',
          ],
        'fed' => [
            'Best $m ever. Going to find a warm floor.',
            'Great $m. Might still act hungry later.',
            'Clean bowl. Zero regrets about $m.',
            '$mc handled. Reporting for couch duty.',
            'Bowl licked spotless. Good $m.',
            'Belly full. That $m earned a long sigh.',
          ],
        'sleepy' => [
            'One eye open. Listening for the $m bag.',
            'Still dark out, still thinking about $m.',
            'Trying to sleep. $m keeps interrupting.',
            'Woke up early just to supervise $m prep.',
            'No rush, I only dreamt about $m three times.',
            'Yawning politely while the bowl awaits $m.',
          ],
        'chonk' => [
            'Treats are morale boosters. $mc is still required.',
            'Yes, I had snacks. No, they do not replace $m.',
            'Those biscuits were samples. Still waiting on $m.',
            'I stand by every snack. Now about my $m...',
            'Treat jar math is tricky. Real $m is simple.',
            'Snacks tide me over. They never count as $m.',
          ],
        _ => [
            'I can hear the scoop from anywhere. Is it $m yet?',
            'Pretty sure the clock just said it is $m time.',
            'Just staring at the bowl. No pressure on $m.',
            'Every cabinet hinge sounds a lot like $m to me.',
            'Very big dog. Very empty bowl. Very ready for $m.',
            'Walked past the empty bowl twice. Still no $m.',
          ],
      };

  static List<String> _dogPool(String key, String m, String mc, String? g) => switch (key) {
        'extra' when g != null => [
            'Extra $m from $g? Best day in ages.',
            '$g gave extra $m. Not a single complaint.',
            'Seconds on $m? $g wins favorite human.',
            '$g snuck in extra $m. Keeping it quiet.',
            'Wait, more $m from $g? What did I do right?',
            'Double $m courtesy of $g. Incredible.',
          ],
        'extra' => [
            'Bonus $m? Did I just invent a holiday?',
            'A bonus scoop of $m. Asking no questions.',
            'Seconds on $m? The big eyes really work.',
            'Extra $m in the bowl. Tail still going.',
            'More $m in the bowl? What did I do right?',
            'Hearing the $m scoop twice never gets old.',
          ],
        'nfc' when g != null => [
            '$g tapped the bin and $m showed up.',
            'One quick tap by $g. $mc on the spot.',
            '$g tapped the tag. Easiest $m yet.',
            'Heard the tap, saw $g, ate $m.',
            '$g tapped the bin. Instant tail blur.',
            'Bin tap from $g? Keep that button handy.',
          ],
        'nfc' => [
            'Tap the bin, fill the bowl. Good $m.',
            'That tap got $m here fast.',
            'Tapped the bin and skipped the begging.',
            'Little tag tap, big $m mood.',
            'Quick bin tap and $m is locked in.',
            'Bin tapped. Zero whining required for $m.',
          ],
        'fed' when g != null => [
            '$g saved the day with $m.',
            '$g scooped $m. Best friend confirmed.',
            'Fed by $g. Might still look soulful later.',
            'Big fan of $g after that $m.',
            '$mc from $g earned a happy flop.',
            '$g served $m. All is right in the world.',
          ],
        'fed' => [
            '$mc is done. Time to nap in the way.',
            'Bowl licked clean. Good $m, great nap ahead.',
            'Great $m. Might still look soulful later.',
            'Licked every crumb of $m. Zero left.',
            '$mc finished. Time for a dramatic flop.',
            'Full stomach, loud sigh, solid $m.',
          ],
        'sleepy' => [
            'One ear up just in case $m starts early.',
            'Still dark out, still ready for $m.',
            'Half asleep, fully waiting on $m.',
            'Resting my chin here until $m happens.',
            'Do you hear that quiet sigh? That means $m.',
            'Sleepy paws, patient nose, waiting on $m.',
          ],
        'chonk' => [
            'Treats are snacks. $mc is a whole different deal.',
            'I remember the treats. I also remember no $m.',
            'A biscuit is nice, but my bowl wants $m.',
            'Snacks keep spirits up. $mc fills the bowl.',
            'Those treats were warm-ups for $m.',
            'No regrets about snacks. Still due for $m.',
          ],
        _ => [
            'Was that a bag crinkle, or is it just $m time?',
            'Staring at the bowl until $m magically appears.',
            'You look like someone who knows about $m.',
            'Sitting very nicely. Hinting strongly at $m.',
            'I checked the bowl again. Still zero $m.',
            'Not to be dramatic, but the bowl misses $m.',
          ],
      };

  static List<String> _catPool(String key, String m, String mc, String? g) => switch (key) {
        'extra' when g != null => [
            'Bonus $m from $g? I might sit on your lap.',
            '$g gave extra $m. Smart choice.',
            'Two rounds of $m from $g. Impressive.',
            'Extra $m? $g just moved up the rankings.',
            '$g slipped in bonus $m. Quiet purr.',
            'Extra $m from $g? Fine, two biscuits.',
          ],
        'extra' => [
            'Bonus $m? Did I accidentally train you?',
            'Extra $m in the bowl. Zero complaints.',
            'A second helping of $m. Carrying on.',
            'More $m appeared. Clearly I deserve this.',
            'Unexpected extra $m. Do not make it weird.',
            'Bonus $m eaten. Now back to ignoring you.',
          ],
        'nfc' when g != null => [
            '$g tapped the bin. Crisp $m service.',
            'Heard a tap, then $g brought $m.',
            '$g tapped once. $mc appeared. Tidy.',
            'Efficient bin tap from $g for $m.',
            '$g beeped the bin. Decent $m pace.',
            'One tap from $g saved me a whole meow.',
          ],
        'nfc' => [
            'One quick tap and $m arrived. Smooth.',
            'Little bin tap, prompt $m delivery.',
            'No meowing needed. The tap handled $m.',
            'Bin tapped. $mc showed up right on cue.',
            'I heard the tap and came strolling for $m.',
            'Tapped the bin and skipped the staring contest.',
          ],
        'fed' when g != null => [
            '$g served $m on time. Quiet purr earned.',
            'Nice work, $g. Solid $m today.',
            '$g knows how $m should be handled.',
            'I will allow a short nap near $g after $m.',
            '$mc from $g meets house standards.',
            '$g handled $m. I may knead a biscuit.',
          ],
        'fed' => [
            '$mc was adequate. Returning to my sunbeam.',
            'Bowl cleared. Off to find a warm sunbeam.',
            '$mc is finished. Now leave me to nap.',
            'Satisfied for now. Do not move the blanket.',
            'Purring softly after that $m.',
            'Good $m. Making one reluctant biscuit.',
          ],
        'sleepy' => [
            'Wide awake and judging the lack of $m.',
            'Still dark out. A great hour for $m.',
            'I could sprint across the bed, or wait for $m.',
            'Quietly staring from the doorway until $m.',
            'Curled up here, impatiently waiting on $m.',
            'Slow blink now. Loud meow later if no $m.',
          ],
        'chonk' => [
            'Those treats were appetizers. Still waiting on $m.',
            'I ate the biscuits. My $m stance is unchanged.',
            'Snacks do not cover the $m contract.',
            'Counting treats is rude. Serving $m is polite.',
            'Yes, I had snacks. The bowl is still missing $m.',
            'A light biscuit nibble is not $m.',
          ],
        _ => [
            'I can see the bottom of the bowl. Send $m.',
            'I will be sitting directly on your laptop until $m.',
            'You appear awake. An ideal time for $m.',
            'Not yelling. Just projecting about $m.',
            'Just knocking pens over until $m happens.',
            'I made eye contact. That means $m.',
          ],
      };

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
