/// Selectable pet archetype stickers bundled with the app.
///
/// The `doodle` archetype reuses Snoop's existing mood sticker pack under
/// `assets/art/snoop/`, while the other archetypes use dedicated transparent
/// 512×512 die-cut stickers under `assets/art/pets/`.
enum PetAvatar {
  doodle(
    id: 'doodle',
    displayName: 'Doodle',
    shortSpecies: 'Doodle',
    emoji: '🐩',
    isCat: false,
    hungryAssetPath: 'assets/art/snoop/snoop_hungry.webp',
    fedAssetPath: 'assets/art/snoop/snoop_fed.webp',
  ),
  retriever(
    id: 'retriever',
    displayName: 'Retriever / Lab',
    shortSpecies: 'Retriever',
    emoji: '🦮',
    isCat: false,
    hungryAssetPath: 'assets/art/pets/retriever_hungry.webp',
    fedAssetPath: 'assets/art/pets/retriever_fed.webp',
  ),
  corgi(
    id: 'corgi',
    displayName: 'Corgi / Shiba',
    shortSpecies: 'Corgi',
    emoji: '🦊',
    isCat: false,
    hungryAssetPath: 'assets/art/pets/corgi_hungry.webp',
    fedAssetPath: 'assets/art/pets/corgi_fed.webp',
  ),
  frenchie(
    id: 'frenchie',
    displayName: 'Frenchie / Pug',
    shortSpecies: 'Frenchie',
    emoji: '🐶',
    isCat: false,
    hungryAssetPath: 'assets/art/pets/frenchie_hungry.webp',
    fedAssetPath: 'assets/art/pets/frenchie_fed.webp',
  ),
  cat(
    id: 'cat',
    displayName: 'Cat',
    shortSpecies: 'Cat',
    emoji: '🐱',
    isCat: true,
    hungryAssetPath: 'assets/art/pets/cat_hungry.webp',
    fedAssetPath: 'assets/art/pets/cat_fed.webp',
  );

  const PetAvatar({
    required this.id,
    required this.displayName,
    required this.shortSpecies,
    required this.emoji,
    required this.isCat,
    required this.hungryAssetPath,
    required this.fedAssetPath,
  });

  final String id;
  final String displayName;
  final String shortSpecies;
  final String emoji;
  final bool isCat;
  final String hungryAssetPath;
  final String fedAssetPath;

  /// Parses a persisted avatar id case-insensitively, defaulting to [doodle].
  static PetAvatar fromId(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) {
      return PetAvatar.doodle;
    }
    for (final avatar in PetAvatar.values) {
      if (avatar.id == normalized) {
        return avatar;
      }
    }
    return PetAvatar.doodle;
  }

  /// Resolves the sticker asset path for the active feeding state.
  ///
  /// When this is [doodle] and a non-empty [snoopMoodAssetPath] is supplied,
  /// that mood-specific Snoop sticker is returned so existing expressive states
  /// (sleepy, chonk alert, NFC boop) remain intact.
  String assetPathFor({required bool isFed, String? snoopMoodAssetPath}) {
    if (this == PetAvatar.doodle && snoopMoodAssetPath != null && snoopMoodAssetPath.isNotEmpty) {
      return snoopMoodAssetPath;
    }
    return isFed ? fedAssetPath : hungryAssetPath;
  }
}
